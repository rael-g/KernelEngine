//! Keeps the entity components of 2D bodies and colliders in agreement with a `ke_physics_2d`
//! world, through two fixed-post-update-phase systems.

const abi_framework_components = @import("abi_framework_components");
const abi_physics_contract = @import("abi_physics_contract");
const abi_spatial_contract = @import("abi_spatial_contract");
const abi_physics_components = @import("abi_physics_components");
const abi_scene_tree = @import("abi_scene_tree");
const abi_framework = @import("abi_framework");
const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_physics_body2d").logFn };

const abi_ecs = @import("abi_ecs");
const abi_math = @import("abi_math");
const abi_physics = @import("abi_physics");
const abi_physics_body2d_factory = @import("abi_physics_body2d_factory");
const abi_result = @import("abi_result");
const abi_part = @import("abi_part");
const part = @import("part");
const abi_schedule = @import("abi_schedule");
const abi_spatial = @import("abi_spatial");

const heap = @import("heap");
var gpa = heap.gpa;

/// A body the module created, and the update in which its entity was last seen holding it.
const Tracked = struct {
    body: abi_physics.c.ke_body_2d,
    seen: u64,
    set: abi_physics.c.ke_shape_set_2d = .{ .bits = 0 },
    warned: bool = false,
};

/// The state behind the owner `ke_physics_body2d_create` returns. The query declarations point into
/// this struct's own term arrays, so its address must stay fixed while the two systems are
/// registered. `physics` is borrowed from the factory; `scheduler` is the schedule of the hook the
/// systems are registered in. `tracked` holds every body the module created, by entity, and
/// `update` counts the body system's runs, so a body whose entity no longer holds it is found.
const Module = struct {
    physics: *abi_physics.c.ke_physics_2d,
    types: *abi_framework.c.ke_node_types,
    enter_event: abi_ecs.c.ke_component_id = abi_ecs.c.KE_COMPONENT_INVALID,
    exit_event: abi_ecs.c.ke_component_id = abi_ecs.c.KE_COMPONENT_INVALID,
    by_body: std.AutoHashMapUnmanaged(u32, abi_ecs.c.ke_entity) = .empty,
    contact_buffer: []abi_physics.c.ke_contact_event_2d = &.{},
    scheduler: *abi_schedule.c.ke_schedule,
    tree: *abi_scene_tree.c.ke_scene_tree,
    body_generation: u64 = 0,
    attempt: ?Attempt = null,
    body_system: abi_schedule.c.ke_schedule_system_id = 0,
    collider_system: abi_schedule.c.ke_schedule_system_id = 0,
    set: [1]abi_schedule.c.ke_schedule_set_id = .{0},
    tracked: std.AutoHashMapUnmanaged(abi_ecs.c.ke_entity, Tracked) = .empty,
    update: u64 = 0,
    body_queries_terms: [11]abi_ecs.c.ke_ecs_query_term = undefined,
    body_queries: [4]abi_ecs.c.ke_ecs_query_desc = undefined,
    collider_queries_terms: [4]abi_ecs.c.ke_ecs_query_term = undefined,
    collider_queries: [3]abi_ecs.c.ke_ecs_query_desc = undefined,
};

/// What the collider system last tried to attach against: the tree's hierarchy generation, the
/// module's body generation and the number of colliders. An unattached collider is retried only
/// once one of them differs.
const Attempt = struct { hierarchy: u64, bodies: u64, colliders: usize };

fn moduleOf(user: ?*anyopaque) *Module {
    return @ptrCast(@alignCast(user.?));
}

const log = std.log.scoped(.physics_body2d);
const R = @import("result").Result(.{});

/// The fixed-post-update-phase system that reconciles every body with its component and transform,
/// in this order: a component with no body gets one at its transform's position and rotation; a
/// transform or a velocity that differs from the world's pushes it in, and a pending impulse is
/// applied and cleared; the world steps by `dt`;
/// every body's state is then written back, its velocities into its component and its position and
/// angle into its transform. A body created here is therefore simulated in the same update. The
/// body type, gravity scale and fixed rotation are read only when the body is created. A failed
/// creation, or a body the module cannot record, leaves the component without a body, to be retried
/// on the next update; nothing is written to the error output and the system still returns true.
/// Before the step, a recorded body whose entity no longer holds it, destroyed or stripped of the
/// component, is destroyed.
fn bodySystem(ctx: ?*abi_schedule.c.ke_schedule_ctx, user: ?*anyopaque, dt: f32) callconv(.c) abi_result.c.ke_result {
    const m = moduleOf(user);
    const p = m.physics;
    m.update += 1;

    var segc: usize = 0;
    const segs = ctx.?.view.?(ctx, 0, &segc);

    var s: usize = 0;
    while (s < segc) : (s += 1) {
        const bodies: [*c]abi_physics_components.c.ke_body2d_component = @ptrCast(@alignCast(segs.?[s].columns.?[0]));
        const tcs0: [*c]abi_spatial.c.ke_transform2d_component = @ptrCast(@alignCast(segs.?[s].columns.?[1]));
        var i: usize = 0;
        while (i < segs.?[s].count) : (i += 1) {
            const b = &bodies[i];
            const pose = tcs0[i];
            if (b.body.bits == 0) {
                if (p.create_body.?(p, b.type, .{ .x = pose.position.x, .y = pose.position.y }, &b.body) != R.ok) continue;
                m.tracked.put(gpa, segs.?[s].entities.?[i], .{ .body = b.body, .seen = m.update }) catch {
                    p.destroy_body.?(p, b.body);
                    b.body = abi_physics.c.ke_body_2d{ .bits = 0 };
                    continue;
                };
                m.body_generation +%= 1;
                p.set_body_position.?(p, b.body, .{ .x = pose.position.x, .y = pose.position.y }, pose.rotation);
                p.set_body_velocity.?(p, b.body, .{ .x = b.velocity.x, .y = b.velocity.y });
                p.set_body_fixed_rotation.?(p, b.body, b.fixed_rotation);
                p.set_body_gravity_scale.?(p, b.body, b.gravity_scale);
                applyImpulse(p, b);
                log.info("body on entity {d}: type={d} pos=({d:.3},{d:.3}) angle={d:.4} scale=({d:.3},{d:.3})", .{ segs.?[s].entities.?[i], b.type, pose.position.x, pose.position.y, pose.rotation, pose.scale.x, pose.scale.y });
                continue;
            }

            if (m.tracked.getPtr(segs.?[s].entities.?[i])) |t| t.seen = m.update;

            var st: abi_physics.c.ke_body_state_2d = undefined;
            p.get_body_state.?(p, b.body, &st);
            if (pose.position.x != st.x or pose.position.y != st.y or pose.rotation != st.angle)
                p.set_body_position.?(p, b.body, .{ .x = pose.position.x, .y = pose.position.y }, pose.rotation);
            if (b.velocity.x != st.velocity_x or b.velocity.y != st.velocity_y)
                p.set_body_velocity.?(p, b.body, .{ .x = b.velocity.x, .y = b.velocity.y });
            applyImpulse(p, b);
        }
    }

    prepare(.static, m, ctx);
    prepare(.rigid, m, ctx);
    prepare(.kinematic, m, ctx);
    destroyUnseen(m);
    p.step.?(p, dt);
    publish(.rigid, m, ctx);
    publish(.kinematic, m, ctx);
    raiseContacts(m, ctx);

    s = 0;
    while (s < segc) : (s += 1) {
        const bodies: [*c]abi_physics_components.c.ke_body2d_component = @ptrCast(@alignCast(segs.?[s].columns.?[0]));
        const tcs: [*c]abi_spatial.c.ke_transform2d_component = @ptrCast(@alignCast(segs.?[s].columns.?[1]));
        var i: usize = 0;
        while (i < segs.?[s].count) : (i += 1) {
            const b = &bodies[i];
            if (b.body.bits == 0) continue;

            var st: abi_physics.c.ke_body_state_2d = undefined;
            p.get_body_state.?(p, b.body, &st);

            b.velocity = .{ .x = st.velocity_x, .y = st.velocity_y };
            b.angular_velocity = st.angular_velocity;

            tcs[i].position = .{ .x = st.x, .y = st.y };
            tcs[i].rotation = st.angle;
        }
    }
    return R.ok;
}

const BodyKind = enum { static, rigid, kinematic };

fn Authored(comptime kind: BodyKind) type {
    return switch (kind) {
        .static => abi_physics_components.c.ke_static_body2d_component,
        .rigid => abi_physics_components.c.ke_rigidbody2d_component,
        .kinematic => abi_physics_components.c.ke_kinematic_body2d_component,
    };
}

fn queryOf(comptime kind: BodyKind) u32 {
    return switch (kind) {
        .static => 1,
        .rigid => 2,
        .kinematic => 3,
    };
}

/// Before the step, for the nodes of one kind of body: a node with no body gets one at its
/// transform, with its properties and, once its shape set name resolves, its shapes; a node that has
/// one pushes in the transform, the velocity and the impulse that differ from the world's.
fn prepare(comptime kind: BodyKind, m: *Module, ctx: ?*abi_schedule.c.ke_schedule_ctx) void {
    const p = m.physics;
    var segc: usize = 0;
    const segs = ctx.?.view.?(ctx, queryOf(kind), &segc);
    var s: usize = 0;
    while (s < segc) : (s += 1) {
        const authored: [*c]Authored(kind) = @ptrCast(@alignCast(segs.?[s].columns.?[0]));
        const runtimes: [*c]abi_physics_components.c.ke_body2d_runtime_component = @ptrCast(@alignCast(segs.?[s].columns.?[1]));
        const poses: [*c]abi_spatial.c.ke_transform2d_component = @ptrCast(@alignCast(segs.?[s].columns.?[2]));
        var i: usize = 0;
        while (i < segs.?[s].count) : (i += 1) {
            const entity = segs.?[s].entities.?[i];
            const body: *Authored(kind) = @ptrCast(&authored[i]);
            const runtime: *abi_physics_components.c.ke_body2d_runtime_component = @ptrCast(&runtimes[i]);
            const pose = poses[i];
            if (runtime.body.bits == 0) {
                if (!spawnBody(kind, m, entity, body, runtime, pose)) continue;
            } else {
                if (m.tracked.getPtr(entity)) |t| t.seen = m.update;
                var st: abi_physics.c.ke_body_state_2d = undefined;
                p.get_body_state.?(p, runtime.body, &st);
                if (pose.position.x != st.x or pose.position.y != st.y or pose.rotation != st.angle)
                    p.set_body_position.?(p, runtime.body, .{ .x = pose.position.x, .y = pose.position.y }, pose.rotation);
                if (kind != .static and (body.linear_velocity.x != st.velocity_x or body.linear_velocity.y != st.velocity_y))
                    p.set_body_velocity.?(p, runtime.body, .{ .x = body.linear_velocity.x, .y = body.linear_velocity.y });
                if (kind == .rigid and (body.impulse.x != 0 or body.impulse.y != 0)) {
                    p.apply_impulse.?(p, runtime.body, .{ .x = body.impulse.x, .y = body.impulse.y });
                    body.impulse = .{ .x = 0, .y = 0 };
                }
            }
            if (!runtime.attached) attachShapes(m, entity, body, runtime);
        }
    }
}

/// Creates the world's body for one node and records it; false, leaving the node without a body to be
/// retried on the next update, when the world refuses it or the module cannot record it.
fn spawnBody(comptime kind: BodyKind, m: *Module, entity: abi_ecs.c.ke_entity, body: *Authored(kind), runtime: *abi_physics_components.c.ke_body2d_runtime_component, pose: abi_spatial.c.ke_transform2d_component) bool {
    const p = m.physics;
    const world_type = switch (kind) {
        .static => abi_physics.c.KE_BODY_TYPE_2D_STATIC,
        .rigid => abi_physics.c.KE_BODY_TYPE_2D_DYNAMIC,
        .kinematic => abi_physics.c.KE_BODY_TYPE_2D_KINEMATIC,
    };
    var created: abi_physics.c.ke_body_2d = undefined;
    if (p.create_body.?(p, world_type, .{ .x = pose.position.x, .y = pose.position.y }, &created) != R.ok) return false;
    m.tracked.put(gpa, entity, .{ .body = created, .seen = m.update }) catch {
        p.destroy_body.?(p, created);
        return false;
    };
    m.by_body.put(gpa, created.bits, entity) catch {
        _ = m.tracked.remove(entity);
        p.destroy_body.?(p, created);
        return false;
    };
    m.body_generation +%= 1;
    runtime.body = created;
    p.set_body_position.?(p, created, .{ .x = pose.position.x, .y = pose.position.y }, pose.rotation);
    if (kind != .static) p.set_body_velocity.?(p, created, .{ .x = body.linear_velocity.x, .y = body.linear_velocity.y });
    if (kind == .rigid) {
        p.set_body_fixed_rotation.?(p, created, body.freeze_rotation);
        p.set_body_gravity_scale.?(p, created, body.gravity_scale);
        p.set_body_damping.?(p, created, body.linear_damping, body.angular_damping);
        p.set_body_continuous.?(p, created, body.collision_detection == abi_physics_components.c.KE_COLLISION_DETECTION_2D_CONTINUOUS);
        if (body.impulse.x != 0 or body.impulse.y != 0) {
            p.apply_impulse.?(p, created, .{ .x = body.impulse.x, .y = body.impulse.y });
            body.impulse = .{ .x = 0, .y = 0 };
        }
    }
    log.info("{t} body on entity {d}: pos=({d:.3},{d:.3}) angle={d:.4}", .{ kind, entity, pose.position.x, pose.position.y, pose.rotation });
    return true;
}

/// Looks up the two collision events once the node types hold them.
fn ensureEvents(m: *Module) void {
    if (m.enter_event == abi_ecs.c.KE_COMPONENT_INVALID) _ = m.types.find_component.?(m.types, abi_physics_components.c.KE_PHYSICS_EVENT_COLLISION_ENTER, &m.enter_event);
    if (m.exit_event == abi_ecs.c.KE_COMPONENT_INVALID) _ = m.types.find_component.?(m.types, abi_physics_components.c.KE_PHYSICS_EVENT_COLLISION_EXIT, &m.exit_event);
}

/// Whether the node's type lists either collision event, which is what turns its contacts on.
fn listensToContacts(m: *Module, entity: abi_ecs.c.ke_entity) bool {
    ensureEvents(m);
    return (m.enter_event != abi_ecs.c.KE_COMPONENT_INVALID and m.types.handles.?(m.types, entity, m.enter_event)) or
        (m.exit_event != abi_ecs.c.KE_COMPONENT_INVALID and m.types.handles.?(m.types, entity, m.exit_event));
}

/// After the step, reads the contacts of the step and raises, to each of the two bodies of a begin or
/// an end whose node's type lists the event, a collision naming the other node.
fn raiseContacts(m: *Module, ctx: ?*abi_schedule.c.ke_schedule_ctx) void {
    const p = m.physics;
    ensureEvents(m);
    if (m.enter_event == abi_ecs.c.KE_COMPONENT_INVALID and m.exit_event == abi_ecs.c.KE_COMPONENT_INVALID) return;
    var count: u32 = 0;
    var rc = p.contacts.?(p, m.contact_buffer.ptr, @intCast(m.contact_buffer.len), &count);
    if (rc != R.ok) {
        const grown = gpa.realloc(m.contact_buffer, count) catch {
            log.warn("the contacts of the step were dropped: no memory for {d} of them", .{count});
            return;
        };
        m.contact_buffer = grown;
        rc = p.contacts.?(p, m.contact_buffer.ptr, @intCast(m.contact_buffer.len), &count);
        if (rc != R.ok) return;
    }
    const commands = ctx.?.commands.?(ctx);
    for (m.contact_buffer[0..count]) |contact| {
        const event = switch (contact.kind) {
            abi_physics.c.KE_CONTACT_KIND_2D_BEGIN => m.enter_event,
            abi_physics.c.KE_CONTACT_KIND_2D_END => m.exit_event,
            else => continue,
        };
        if (event == abi_ecs.c.KE_COMPONENT_INVALID) continue;
        const a = m.by_body.get(contact.body_a.bits) orelse continue;
        const b = m.by_body.get(contact.body_b.bits) orelse continue;
        tell(m, commands, event, a, b, contact.body_a, contact.body_b, -1.0, contact.normal);
        tell(m, commands, event, b, a, contact.body_b, contact.body_a, 1.0, contact.normal);
    }
}

fn tell(m: *Module, commands: ?*abi_ecs.c.ke_ecs_commands, event: abi_ecs.c.ke_component_id, node: abi_ecs.c.ke_entity, other: abi_ecs.c.ke_entity, node_body: abi_physics.c.ke_body_2d, other_body: abi_physics.c.ke_body_2d, side: f32, normal: abi_math.c.ke_vec2) void {
    if (!m.types.handles.?(m.types, node, event)) return;
    const p = m.physics;
    var mine: abi_physics.c.ke_body_state_2d = undefined;
    var theirs: abi_physics.c.ke_body_state_2d = undefined;
    p.get_body_state.?(p, node_body, &mine);
    p.get_body_state.?(p, other_body, &theirs);
    const collision: abi_physics_components.c.ke_collision2d = .{
        .other = other,
        .normal = .{ .x = normal.x * side, .y = normal.y * side },
        .relative_velocity = .{ .x = mine.velocity_x - theirs.velocity_x, .y = mine.velocity_y - theirs.velocity_y },
    };
    const rc = m.types.raise.?(m.types, commands, event, node, &collision, @sizeOf(abi_physics_components.c.ke_collision2d));
    if (rc != R.ok) log.warn("a collision on entity {d} could not be raised", .{node});
}

/// Gives the body the shape set its node names. A node naming none has nothing to attach; a name no
/// set holds yet is logged once and tried again on the next update.
fn attachShapes(m: *Module, entity: abi_ecs.c.ke_entity, body: anytype, runtime: *abi_physics_components.c.ke_body2d_runtime_component) void {
    const p = m.physics;
    const name: [*:0]const u8 = @ptrCast(&body.shapes);
    if (name[0] == 0) {
        runtime.attached = true;
        return;
    }
    var set: abi_physics.c.ke_shape_set_2d = undefined;
    const tracked = m.tracked.getPtr(entity) orelse return;
    if (p.find_shape_set.?(p, name, &set) != R.ok) {
        if (!tracked.warned) log.warn("body on entity {d}: no shape set named '{s}'; it has no shape until one is created", .{ entity, std.mem.span(name) });
        tracked.warned = true;
        return;
    }
    if (p.retain_shape_set.?(p, set) != R.ok) return;
    const filter = abi_physics.c.ke_collision_filter_2d{ .layer = body.collision_layer, .mask = body.collision_mask };
    if (p.add_shape_set.?(p, runtime.body, set, filter, listensToContacts(m, entity)) != R.ok) {
        log.warn("body on entity {d}: the world refused the shape set '{s}'", .{ entity, std.mem.span(name) });
        _ = p.release_shape_set.?(p, set);
        return;
    }
    tracked.set = set;
    runtime.set = set;
    runtime.attached = true;
}

/// After the step, writes the simulation's velocities into the authored component and the pose into the transform.
fn publish(comptime kind: BodyKind, m: *Module, ctx: ?*abi_schedule.c.ke_schedule_ctx) void {
    const p = m.physics;
    var segc: usize = 0;
    const segs = ctx.?.view.?(ctx, queryOf(kind), &segc);
    var s: usize = 0;
    while (s < segc) : (s += 1) {
        const authored: [*c]Authored(kind) = @ptrCast(@alignCast(segs.?[s].columns.?[0]));
        const runtimes: [*c]abi_physics_components.c.ke_body2d_runtime_component = @ptrCast(@alignCast(segs.?[s].columns.?[1]));
        const poses: [*c]abi_spatial.c.ke_transform2d_component = @ptrCast(@alignCast(segs.?[s].columns.?[2]));
        var i: usize = 0;
        while (i < segs.?[s].count) : (i += 1) {
            if (runtimes[i].body.bits == 0) continue;
            var st: abi_physics.c.ke_body_state_2d = undefined;
            p.get_body_state.?(p, runtimes[i].body, &st);
            authored[i].linear_velocity = .{ .x = st.velocity_x, .y = st.velocity_y };
            authored[i].angular_velocity = st.angular_velocity;
            poses[i].position = .{ .x = st.x, .y = st.y };
            poses[i].rotation = st.angle;
        }
    }
}

fn applyImpulse(p: *abi_physics.c.ke_physics_2d, b: [*c]abi_physics_components.c.ke_body2d_component) void {
    if (b.*.impulse.x == 0 and b.*.impulse.y == 0) return;
    p.apply_impulse.?(p, b.*.body, .{ .x = b.*.impulse.x, .y = b.*.impulse.y });
    b.*.impulse = .{ .x = 0, .y = 0 };
}

fn releaseSet(m: *Module, set: abi_physics.c.ke_shape_set_2d) void {
    if (set.bits != 0) _ = m.physics.release_shape_set.?(m.physics, set);
}

/// Destroys every recorded body whose entity was not seen holding it in the current update, and
/// forgets it.
fn destroyUnseen(m: *Module) void {
    var it = m.tracked.iterator();
    while (it.next()) |entry| {
        if (entry.value_ptr.seen == m.update) continue;
        m.physics.destroy_body.?(m.physics, entry.value_ptr.body);
        releaseSet(m, entry.value_ptr.set);
        _ = m.by_body.remove(entry.value_ptr.body.bits);
        m.tracked.removeByPtr(entry.key_ptr);
        m.body_generation +%= 1;
        it = m.tracked.iterator();
    }
}

/// Counts the colliders and those still unattached, so `colliderSystem` can return before it
/// builds any index.
fn countColliders(ctx: ?*abi_schedule.c.ke_schedule_ctx) struct { total: usize, unattached: usize } {
    var segc: usize = 0;
    const segs = ctx.?.view.?(ctx, 0, &segc);
    var total: usize = 0;
    var unattached: usize = 0;
    var s: usize = 0;
    while (s < segc) : (s += 1) {
        const cols: [*c]abi_physics_components.c.ke_collider2d_component = @ptrCast(@alignCast(segs.?[s].columns.?[0]));
        total += segs.?[s].count;
        var i: usize = 0;
        while (i < segs.?[s].count) : (i += 1) {
            if (!cols[i].attached) unattached += 1;
        }
    }
    return .{ .total = total, .unattached = unattached };
}

/// The fixed-post-update-phase system that attaches fixtures to colliders. It returns at once when
/// every collider is attached, or when neither the tree's hierarchy generation, the module's body
/// generation nor the number of colliders moved since its last attempt, so a collider that resolved
/// to no body is retried, and its warning logged again, only once its ancestors or the bodies may
/// have changed. Otherwise each unattached collider is resolved to a body through `findBody` and
/// gets a fixture whose offset is its own transform's position. Its entity indexes are complete
/// before the first fixture is added, so an out-of-memory failure, reported through the error
/// output, leaves every collider unattached. A shape that resolves to no body, or whose fixture the
/// world refuses, is logged and stays unattached; neither is reported through the error output.
fn colliderSystem(ctx: ?*abi_schedule.c.ke_schedule_ctx, user: ?*anyopaque, dt: f32) callconv(.c) abi_result.c.ke_result {
    _ = dt;
    const m = moduleOf(user);
    const p = m.physics;

    const counted = countColliders(ctx);
    if (counted.unattached == 0) return R.ok;
    const attempt: Attempt = .{ .hierarchy = m.tree.hierarchy_generation.?(m.tree), .bodies = m.body_generation, .colliders = counted.total };
    if (m.attempt) |last| if (std.meta.eql(last, attempt)) return R.ok;

    var parents = std.AutoHashMap(abi_ecs.c.ke_entity, abi_ecs.c.ke_entity).init(gpa);
    defer parents.deinit();
    var bodies = std.AutoHashMap(abi_ecs.c.ke_entity, abi_physics.c.ke_body_2d).init(gpa);
    defer bodies.deinit();

    var segc: usize = 0;
    var segs = ctx.?.view.?(ctx, 2, &segc);
    var s: usize = 0;
    while (s < segc) : (s += 1) {
        const hs: [*c]abi_framework_components.c.ke_hierarchy_component = @ptrCast(@alignCast(segs.?[s].columns.?[0]));
        var i: usize = 0;
        while (i < segs.?[s].count) : (i += 1) {
            parents.put(segs.?[s].entities.?[i], hs[i].parent) catch {
                log.warn("collider pass: parent index allocation failed", .{});
                return R.code(error.OutOfMemory);
            };
        }
    }

    segs = ctx.?.view.?(ctx, 1, &segc);
    s = 0;
    while (s < segc) : (s += 1) {
        const bs: [*c]abi_physics_components.c.ke_body2d_component = @ptrCast(@alignCast(segs.?[s].columns.?[0]));
        var i: usize = 0;
        while (i < segs.?[s].count) : (i += 1) {
            if (bs[i].body.bits == 0) continue;
            bodies.put(segs.?[s].entities.?[i], bs[i].body) catch {
                log.warn("collider pass: body index allocation failed", .{});
                return R.code(error.OutOfMemory);
            };
        }
    }

    segs = ctx.?.view.?(ctx, 0, &segc);
    s = 0;
    while (s < segc) : (s += 1) {
        const cols: [*c]abi_physics_components.c.ke_collider2d_component = @ptrCast(@alignCast(segs.?[s].columns.?[0]));
        const tcs: [*c]abi_spatial.c.ke_transform2d_component = @ptrCast(@alignCast(segs.?[s].columns.?[1]));
        var i: usize = 0;
        while (i < segs.?[s].count) : (i += 1) {
            const col = &cols[i];
            if (col.attached) continue;

            const body = findBody(&parents, &bodies, segs.?[s].entities.?[i]) orelse {
                log.warn("shape on entity {d} resolves to no body; it will never collide", .{segs.?[s].entities.?[i]});
                continue;
            };

            const off = tcs[i].position;
            const angle = tcs[i].rotation;
            const filter = abi_physics.c.ke_collision_filter_2d{ .layer = col.layer, .mask = col.mask };
            const shape = abi_physics.c.ke_shape_desc_2d{
                .kind = col.kind,
                .half_extents = .{ .x = col.half_extents.x, .y = col.half_extents.y },
                .radius = col.radius,
                .offset = .{ .x = off.x, .y = off.y },
                .angle = angle,
                .friction = col.friction,
                .bounciness = col.restitution,
                .density = col.density,
            };
            const ok = attachShape(p, body, segs.?[s].entities.?[i], shape, filter);
            col.attached = ok;
            const shape_fmt = "shape on entity {d}: kind={d} half=({d:.3},{d:.3}) r={d:.3} off=({d:.3},{d:.3}) angle={d:.4} density={d:.3} friction={d:.3} restitution={d:.3} attached={}";
            const shape_args = .{ segs.?[s].entities.?[i], col.kind, col.half_extents.x, col.half_extents.y, col.radius, off.x, off.y, angle, col.density, col.friction, col.restitution, ok };
            if (ok) log.info(shape_fmt, shape_args) else log.err(shape_fmt, shape_args);
        }
    }
    m.attempt = attempt;
    return R.ok;
}

/// Gives the body a set of the one shape, named after the entity, and drops the module's reference
/// to it: the fixtures stay with the body.
fn attachShape(p: *abi_physics.c.ke_physics_2d, body: abi_physics.c.ke_body_2d, entity: abi_ecs.c.ke_entity, shape: abi_physics.c.ke_shape_desc_2d, filter: abi_physics.c.ke_collision_filter_2d) bool {
    var name: [32]u8 = undefined;
    const text = std.fmt.bufPrintZ(&name, "collider.{d}", .{entity}) catch return false;
    var set: abi_physics.c.ke_shape_set_2d = undefined;
    if (p.create_shape_set.?(p, text.ptr, @ptrCast(&shape), 1, &set) != R.ok) return false;
    defer _ = p.release_shape_set.?(p, set);
    return p.add_shape_set.?(p, body, set, filter, false) == R.ok;
}

/// Walks the parent links above `start`, the shape's own entity, and returns the first body found
/// on that chain, or null when the chain ends first. The shape's own entity is not checked, only
/// its ancestors. The steps are bounded by the size of the parent index, so a cycle ends the walk.
fn findBody(
    parents: *std.AutoHashMap(abi_ecs.c.ke_entity, abi_ecs.c.ke_entity),
    bodies: *std.AutoHashMap(abi_ecs.c.ke_entity, abi_physics.c.ke_body_2d),
    start: abi_ecs.c.ke_entity,
) ?abi_physics.c.ke_body_2d {
    var e = parents.get(start) orelse return null;
    var steps: usize = 0;
    while (e != 0 and steps <= parents.count()) : (steps += 1) {
        if (bodies.get(e)) |b| return b;
        e = parents.get(e) orelse return null;
    }
    return null;
}

/// Registers the body system and the collider system in `m.set` of `m.scheduler`; a failure leaves
/// neither registered.
fn register(m: *Module) R.Error!void {
    const rt = m.scheduler;
    const sp: abi_schedule.c.ke_schedule_system_desc = .{
        .name = "physics.body2d",
        .user_data = m,
        .execute = bodySystem,
        .queries = &m.body_queries,
        .query_count = m.body_queries.len,
        .sets = &m.set,
        .set_count = 1,
    };
    try R.check(rt.register_system.?(rt, &sp, &m.body_system));
    errdefer _ = rt.unregister_system.?(rt, m.body_system);
    const cp: abi_schedule.c.ke_schedule_system_desc = .{
        .name = "physics.collider2d",
        .user_data = m,
        .execute = colliderSystem,
        .queries = &m.collider_queries,
        .query_count = m.collider_queries.len,
        .sets = &m.set,
        .set_count = 1,
    };
    try R.check(rt.register_system.?(rt, &cp, &m.collider_system));
}

/// The owner's `destroy`: unregisters the two systems, then destroys the bodies the module created,
/// so the physics world it was given must still be alive.
fn destroyHandle(ref: ?*anyopaque) callconv(.c) void {
    const m: *Module = @ptrCast(@alignCast(ref orelse return));
    _ = m.scheduler.unregister_system.?(m.scheduler, m.collider_system);
    _ = m.scheduler.unregister_system.?(m.scheduler, m.body_system);
    var it = m.tracked.valueIterator();
    while (it.next()) |t| {
        m.physics.destroy_body.?(m.physics, t.body);
        releaseSet(m, t.set);
    }
    m.tracked.deinit(gpa);
    m.by_body.deinit(gpa);
    gpa.free(m.contact_buffer);
    gpa.destroy(m);
}

/// Registers the component ids with the ECS, prepares the queries of the two systems and registers
/// them in `fixed_post_update_set` of `fixed_post_update`. Fails with invalid argument for a missing
/// argument, out of memory for a failed allocation, and the ecs's or the schedule's code when either
/// refuses. On success, the owner's `destroy` frees the module.
export fn ke_physics_body2d_create(
    ecs: ?*abi_ecs.c.ke_ecs,
    physics: ?*abi_physics.c.ke_physics_2d,
    scene_tree: ?*abi_scene_tree.c.ke_scene_tree,
    types: ?*abi_framework.c.ke_node_types,
    fixed_post_update: ?*abi_schedule.c.ke_schedule,
    fixed_post_update_set: abi_schedule.c.ke_schedule_set_id,
    out_module: ?*abi_part.c.ke_owner,
) callconv(.c) abi_result.c.ke_result {
    const out = out_module orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    out.* = create(ecs, physics, scene_tree, types, fixed_post_update, fixed_post_update_set) catch |err| {
        log.warn("creating the body2d module failed: {t}", .{err});
        return R.code(err);
    };
    return R.ok;
}

fn create(ecs_in: ?*abi_ecs.c.ke_ecs, physics_in: ?*abi_physics.c.ke_physics_2d, scene_tree: ?*abi_scene_tree.c.ke_scene_tree, types_in: ?*abi_framework.c.ke_node_types, schedule_in: ?*abi_schedule.c.ke_schedule, set: abi_schedule.c.ke_schedule_set_id) R.Error!abi_part.c.ke_owner {
    const ecs = ecs_in orelse return error.InvalidArgument;
    const physics = physics_in orelse return error.InvalidArgument;
    const tree = scene_tree orelse return error.InvalidArgument;
    const types = types_in orelse return error.InvalidArgument;
    const schedule = schedule_in orelse return error.InvalidArgument;

    const m = gpa.create(Module) catch return error.OutOfMemory;
    errdefer gpa.destroy(m);
    m.* = .{ .physics = physics, .types = types, .scheduler = schedule, .tree = tree, .set = .{set} };
    var body_cid: abi_ecs.c.ke_component_id = abi_ecs.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_physics_contract.c.ke_body2d_component_desc, &body_cid));
    var transform_cid: abi_ecs.c.ke_component_id = abi_ecs.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_spatial_contract.c.ke_transform2d_component_desc, &transform_cid));
    var collider_cid: abi_ecs.c.ke_component_id = abi_ecs.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_physics_contract.c.ke_collider2d_component_desc, &collider_cid));
    var hierarchy_cid: abi_ecs.c.ke_component_id = abi_ecs.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_framework_components.c.ke_hierarchy_component_desc, &hierarchy_cid));

    var static_cid: abi_ecs.c.ke_component_id = abi_ecs.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_physics_contract.c.ke_static_body2d_component_desc, &static_cid));
    var rigid_cid: abi_ecs.c.ke_component_id = abi_ecs.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_physics_contract.c.ke_rigidbody2d_component_desc, &rigid_cid));
    var kinematic_cid: abi_ecs.c.ke_component_id = abi_ecs.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_physics_contract.c.ke_kinematic_body2d_component_desc, &kinematic_cid));
    var runtime_cid: abi_ecs.c.ke_component_id = abi_ecs.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_physics_contract.c.ke_body2d_runtime_component_desc, &runtime_cid));

    const rd = abi_ecs.c.KE_ECS_ACCESS_READ;
    const wr = abi_ecs.c.KE_ECS_ACCESS_WRITE;
    m.body_queries_terms = .{
        .{ .component = body_cid, .access = wr },
        .{ .component = transform_cid, .access = wr },
        .{ .component = static_cid, .access = wr },
        .{ .component = runtime_cid, .access = wr },
        .{ .component = transform_cid, .access = wr },
        .{ .component = rigid_cid, .access = wr },
        .{ .component = runtime_cid, .access = wr },
        .{ .component = transform_cid, .access = wr },
        .{ .component = kinematic_cid, .access = wr },
        .{ .component = runtime_cid, .access = wr },
        .{ .component = transform_cid, .access = wr },
    };
    m.body_queries = .{
        .{ .terms = m.body_queries_terms[0..].ptr, .term_count = 2 },
        .{ .terms = m.body_queries_terms[2..].ptr, .term_count = 3 },
        .{ .terms = m.body_queries_terms[5..].ptr, .term_count = 3 },
        .{ .terms = m.body_queries_terms[8..].ptr, .term_count = 3 },
    };

    m.collider_queries_terms = .{ .{ .component = collider_cid, .access = wr }, .{ .component = transform_cid, .access = rd }, .{ .component = body_cid, .access = rd }, .{ .component = hierarchy_cid, .access = rd } };
    m.collider_queries = .{ .{ .terms = m.collider_queries_terms[0..].ptr, .term_count = 2 }, .{ .terms = m.collider_queries_terms[2..].ptr, .term_count = 1 }, .{ .terms = m.collider_queries_terms[3..].ptr, .term_count = 1 } };
    try register(m);
    return .{ .ref = m, .destroy = destroyHandle };
}

comptime {
    _ = @import("physics_nodes.zig");
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_physics_body2d_create, .{ .name = "physics_body2d", .slots = &.{ "ecs", "physics", "scene_tree", "types" }, .hooks = &.{"fixed_post_update"}, .set_log = @ptrCast(&@import("log").Destination("ke_physics_body2d").setLogCallback) }),
    part.of(@import("physics_nodes.zig").ke_physics_nodes_create, .{ .name = "physics_nodes", .slots = &.{"types"}, .set_log = @ptrCast(&@import("log").Destination("ke_physics_body2d").setLogCallback) }),
};

/// The library's parts.
export fn ke_physics_body2d_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

const testing = std.testing;

const Deps = struct {
    scheduler: ?*abi_schedule.c.ke_schedule = null,
    ecs: ?*abi_ecs.c.ke_ecs = null,
    physics: ?*abi_physics.c.ke_physics_2d = null,
    scene_tree: ?*abi_scene_tree.c.ke_scene_tree = null,
    types: ?*abi_framework.c.ke_node_types = null,
};

fn made(deps: *const Deps) !abi_part.c.ke_owner {
    var h: abi_part.c.ke_owner = undefined;
    try R.check(ke_physics_body2d_create(deps.ecs, deps.physics, deps.scene_tree, deps.types, deps.scheduler, 0, &h));
    return h;
}

const zsub = @import("zsub");

const EcsSub = zsub.For(abi_ecs.c.ke_ecs);
const TypesSub = zsub.For(abi_framework.c.ke_node_types);

var shared_types: TypesSub = undefined;
var shared_types_ready = false;

fn typesForTests() !*abi_framework.c.ke_node_types {
    if (!shared_types_ready) {
        try shared_types.init();
        _ = shared_types.when(.find_component).returns(R.code(error.NotFound));
        _ = shared_types.when(.handles).returns(false);
        shared_types_ready = true;
    }
    return shared_types.api();
}
const RuntimeSub = zsub.For(abi_schedule.c.ke_schedule);

fn substituteEcs(ecs: *EcsSub) !void {
    try ecs.init();
    _ = ecs.when(.component_register).writesFresh(2);
}

fn substituteRuntime(rt: *RuntimeSub) !void {
    try rt.init();
    _ = rt.when(.register_system).writesFresh(2);
}

const refusals = [_][]const abi_result.c.ke_result{
    &.{abi_result.c.KE_RESULT_OUT_OF_MEMORY},
    &.{ abi_result.c.KE_OK, abi_result.c.KE_RESULT_OUT_OF_MEMORY },
};

/// Fake scene tree. Answers `generation` as its hierarchy generation, which a test moves by
/// hand.
const Tree = struct {
    vtable: abi_scene_tree.c.ke_scene_tree,
    generation: u64,

    pub fn init(self: *Tree) void {
        self.* = .{ .vtable = std.mem.zeroes(abi_scene_tree.c.ke_scene_tree), .generation = 0 };
        self.vtable.handle = self;
        self.vtable.hierarchy_generation = &hierarchyGeneration;
    }

    pub fn api(self: *Tree) *abi_scene_tree.c.ke_scene_tree {
        return &self.vtable;
    }

    fn hierarchyGeneration(self: ?*abi_scene_tree.c.ke_scene_tree) callconv(.c) u64 {
        const t: *Tree = @ptrCast(@alignCast(self.?.handle));
        return t.generation;
    }
};

test "creating and destroying the body2d module leaves no block allocated and no system registered" {
    var ecs: EcsSub = undefined;
    try substituteEcs(&ecs);
    defer ecs.deinit();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    var physics = std.mem.zeroes(abi_physics.c.ke_physics_2d);

    var params: Deps = .{};
    params.scheduler = rt.api();
    params.ecs = ecs.api();
    params.physics = &physics;
    var tree: Tree = undefined;
    tree.init();
    params.scene_tree = tree.api();
    params.types = try typesForTests();

    const h = try made(&params);
    try rt.received(.register_system).times(2);
    h.destroy.?(h.ref);
    try rt.received(.unregister_system).sameAs(rt.received(.register_system));
    try heap.expectNoLeaks();
}

test "a body2d module missing its ecs, physics, scene tree, node types or schedule is refused" {
    var ecs: EcsSub = undefined;
    try substituteEcs(&ecs);
    defer ecs.deinit();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    var physics = std.mem.zeroes(abi_physics.c.ke_physics_2d);

    var params: Deps = .{};
    try testing.expect(std.meta.isError(made(&params)));
    params.ecs = ecs.api();
    try testing.expect(std.meta.isError(made(&params)));
    params.physics = &physics;
    try testing.expect(std.meta.isError(made(&params)));
    var tree: Tree = undefined;
    tree.init();
    params.scene_tree = tree.api();
    try testing.expect(std.meta.isError(made(&params)));
    params.types = try typesForTests();
    try testing.expect(std.meta.isError(made(&params)));
    params.scheduler = rt.api();
    const h = try made(&params);
    h.destroy.?(h.ref);
    try heap.expectNoLeaks();
}

test "a body2d module the schedule refuses a system of fails to create and leaves no system registered" {
    var ecs: EcsSub = undefined;
    try substituteEcs(&ecs);
    defer ecs.deinit();
    var physics = std.mem.zeroes(abi_physics.c.ke_physics_2d);

    for (refusals) |answers| {
        var rt: RuntimeSub = undefined;
        try substituteRuntime(&rt);
        defer rt.deinit();
        _ = rt.when(.register_system).returnsSeq(answers);
        var params: Deps = .{};
        params.scheduler = rt.api();
        params.ecs = ecs.api();
        params.physics = &physics;
        var tree: Tree = undefined;
        tree.init();
        params.scene_tree = tree.api();
        params.types = try typesForTests();

        try testing.expect(std.meta.isError(made(&params)));
        try rt.received(.unregister_system).times(@intCast(answers.len - 1));
        try heap.expectNoLeaks();
    }
}

const FakeWorld = struct {
    var next_body: abi_physics.c.ke_body_2d = .{ .bits = 1 };
    var destroyed: [4]abi_physics.c.ke_body_2d = undefined;
    var destroyed_count: usize = 0;
    var impulses: usize = 0;
    var last_impulse: abi_math.c.ke_vec2 = undefined;
    var state: abi_physics.c.ke_body_state_2d = std.mem.zeroes(abi_physics.c.ke_body_state_2d);
    var known_set: [*:0]const u8 = "brick";
    var sets_available: bool = true;
    var finds: usize = 0;
    var retains: usize = 0;
    var releases: usize = 0;
    var added: usize = 0;
    var last_filter: abi_physics.c.ke_collision_filter_2d = undefined;
    var last_type: abi_physics.c.ke_body_type_2d = 0;
    var continuous: bool = false;
    var velocities_set: usize = 0;
    var canned: [2]abi_physics.c.ke_contact_event_2d = undefined;
    var canned_count: u32 = 0;
    var last_contact_events: bool = false;

    fn reset() void {
        next_body = .{ .bits = 1 };
        destroyed_count = 0;
        impulses = 0;
        state = std.mem.zeroes(abi_physics.c.ke_body_state_2d);
        sets_available = true;
        finds = 0;
        retains = 0;
        releases = 0;
        added = 0;
        continuous = false;
        velocities_set = 0;
        canned_count = 0;
    }

    fn contacts(_: [*c]abi_physics.c.ke_physics_2d, out: [*c]abi_physics.c.ke_contact_event_2d, capacity: u32, count: [*c]u32) callconv(.c) abi_result.c.ke_result {
        count.* = canned_count;
        if (canned_count > capacity) return R.code(error.OutOfMemory);
        for (canned[0..canned_count], 0..) |c, i| out[i] = c;
        return R.ok;
    }

    fn findShapeSet(_: [*c]abi_physics.c.ke_physics_2d, name: [*c]const u8, out: [*c]abi_physics.c.ke_shape_set_2d) callconv(.c) abi_result.c.ke_result {
        finds += 1;
        if (!sets_available or !std.mem.eql(u8, std.mem.span(name), std.mem.span(known_set))) return R.code(error.NotFound);
        out.* = .{ .bits = 5 };
        return R.ok;
    }

    fn retainShapeSet(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics.c.ke_shape_set_2d) callconv(.c) abi_result.c.ke_result {
        retains += 1;
        return R.ok;
    }

    fn releaseShapeSet(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics.c.ke_shape_set_2d) callconv(.c) abi_result.c.ke_result {
        releases += 1;
        return R.ok;
    }

    fn addShapeSet(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics.c.ke_body_2d, _: abi_physics.c.ke_shape_set_2d, filter: abi_physics.c.ke_collision_filter_2d, contact_events: bool) callconv(.c) abi_result.c.ke_result {
        last_contact_events = contact_events;
        added += 1;
        last_filter = filter;
        return R.ok;
    }

    fn setBodyContinuous(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics.c.ke_body_2d, on: bool) callconv(.c) void {
        continuous = on;
    }

    fn setBodyDamping(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics.c.ke_body_2d, _: f32, _: f32) callconv(.c) void {}

    fn recordImpulse(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics.c.ke_body_2d, impulse: abi_math.c.ke_vec2) callconv(.c) void {
        impulses += 1;
        last_impulse = impulse;
    }

    fn createBody(_: [*c]abi_physics.c.ke_physics_2d, body_type: abi_physics.c.ke_body_type_2d, _: abi_math.c.ke_vec2, out_body: [*c]abi_physics.c.ke_body_2d) callconv(.c) abi_result.c.ke_result {
        last_type = body_type;
        next_body.bits += 1;
        out_body.* = .{ .bits = next_body.bits - 1 };
        return R.ok;
    }

    fn destroyBody(_: [*c]abi_physics.c.ke_physics_2d, body: abi_physics.c.ke_body_2d) callconv(.c) void {
        destroyed[destroyed_count] = body;
        destroyed_count += 1;
    }

    fn getBodyState(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics.c.ke_body_2d, out: [*c]abi_physics.c.ke_body_state_2d) callconv(.c) void {
        out.* = state;
    }

    fn setBodyPosition(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics.c.ke_body_2d, _: abi_math.c.ke_vec2, _: f32) callconv(.c) void {}
    fn setBodyVelocity(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics.c.ke_body_2d, _: abi_math.c.ke_vec2) callconv(.c) void {
        velocities_set += 1;
    }
    fn setBodyFixedRotation(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics.c.ke_body_2d, _: bool) callconv(.c) void {}
    fn setBodyGravityScale(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics.c.ke_body_2d, _: f32) callconv(.c) void {}
    fn step(_: [*c]abi_physics.c.ke_physics_2d, _: f32) callconv(.c) void {}

    fn api() abi_physics.c.ke_physics_2d {
        var p = std.mem.zeroes(abi_physics.c.ke_physics_2d);
        p.create_body = createBody;
        p.destroy_body = destroyBody;
        p.get_body_state = getBodyState;
        p.set_body_position = setBodyPosition;
        p.set_body_velocity = setBodyVelocity;
        p.set_body_fixed_rotation = setBodyFixedRotation;
        p.set_body_gravity_scale = setBodyGravityScale;
        p.apply_impulse = recordImpulse;
        p.step = step;
        p.find_shape_set = findShapeSet;
        p.retain_shape_set = retainShapeSet;
        p.release_shape_set = releaseShapeSet;
        p.add_shape_set = addShapeSet;
        p.set_body_continuous = setBodyContinuous;
        p.set_body_damping = setBodyDamping;
        p.contacts = contacts;
        return p;
    }
};

const BodyView = struct {
    var bodies: [1]abi_physics_components.c.ke_body2d_component = undefined;
    var transforms: [1]abi_spatial.c.ke_transform2d_component = undefined;
    var entities: [1]abi_ecs.c.ke_entity = .{7};
    var columns: [2]?*anyopaque = undefined;
    var segments: [4]abi_ecs.c.ke_ecs_segment = undefined;
    var live: usize = 1;

    fn view(_: [*c]abi_schedule.c.ke_schedule_ctx, index: u32, out_count: [*c]usize) callconv(.c) [*c]const abi_ecs.c.ke_ecs_segment {
        const segment = &segments[index];
        segment.* = std.mem.zeroes(abi_ecs.c.ke_ecs_segment);
        out_count.* = 0;
        if (index != 0) return segment;
        segment.count = live;
        segment.entities = &entities;
        columns = .{ &bodies, &transforms };
        segment.columns = columns[0..].ptr;
        segment.column_count = 2;
        out_count.* = 1;
        return segment;
    }
};

test "a body whose entity no longer holds it is destroyed on the next update" {
    FakeWorld.reset();
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    const m = try gpa.create(Module);
    var tree: Tree = undefined;
    tree.init();
    m.* = .{ .physics = &physics, .types = try typesForTests(), .scheduler = rt.api(), .tree = tree.api() };
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = BodyView.view;

    BodyView.bodies[0] = std.mem.zeroes(abi_physics_components.c.ke_body2d_component);
    BodyView.transforms[0] = std.mem.zeroes(abi_spatial.c.ke_transform2d_component);
    BodyView.live = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    const body = BodyView.bodies[0].body;
    try testing.expect(body.bits != 0);
    try testing.expectEqual(@as(usize, 0), FakeWorld.destroyed_count);

    BodyView.live = 0;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(@as(usize, 1), FakeWorld.destroyed_count);
    try testing.expectEqual(body, FakeWorld.destroyed[0]);

    destroyHandle(m);
    try testing.expectEqual(@as(usize, 1), FakeWorld.destroyed_count);
    try heap.expectNoLeaks();
}

test "a pending impulse is applied once before the step and cleared" {
    FakeWorld.reset();
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    const m = try gpa.create(Module);
    var tree: Tree = undefined;
    tree.init();
    m.* = .{ .physics = &physics, .types = try typesForTests(), .scheduler = rt.api(), .tree = tree.api() };
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = BodyView.view;

    BodyView.bodies[0] = std.mem.zeroes(abi_physics_components.c.ke_body2d_component);
    BodyView.transforms[0] = std.mem.zeroes(abi_spatial.c.ke_transform2d_component);
    BodyView.live = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(@as(usize, 0), FakeWorld.impulses);

    BodyView.bodies[0].impulse = .{ .x = 1, .y = 0 };
    BodyView.bodies[0].impulse.x += 2;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(@as(usize, 1), FakeWorld.impulses);
    try testing.expectEqual(@as(f32, 3), FakeWorld.last_impulse.x);
    try testing.expectEqual(@as(f32, 0), BodyView.bodies[0].impulse.x);

    destroyHandle(m);
}

const NodeView = struct {
    var statics: [1]abi_physics_components.c.ke_static_body2d_component = undefined;
    var rigids: [1]abi_physics_components.c.ke_rigidbody2d_component = undefined;
    var kinematics: [1]abi_physics_components.c.ke_kinematic_body2d_component = undefined;
    var runtimes: [3]abi_physics_components.c.ke_body2d_runtime_component = undefined;
    var transforms: [3]abi_spatial.c.ke_transform2d_component = undefined;
    var entities: [1]abi_ecs.c.ke_entity = .{11};
    var columns: [4][3]?*anyopaque = undefined;
    var segments: [4]abi_ecs.c.ke_ecs_segment = undefined;
    var live: [4]usize = .{ 0, 0, 0, 0 };

    fn reset() void {
        statics[0] = std.mem.zeroes(abi_physics_components.c.ke_static_body2d_component);
        rigids[0] = std.mem.zeroes(abi_physics_components.c.ke_rigidbody2d_component);
        kinematics[0] = std.mem.zeroes(abi_physics_components.c.ke_kinematic_body2d_component);
        runtimes = .{ std.mem.zeroes(abi_physics_components.c.ke_body2d_runtime_component), std.mem.zeroes(abi_physics_components.c.ke_body2d_runtime_component), std.mem.zeroes(abi_physics_components.c.ke_body2d_runtime_component) };
        transforms = .{ std.mem.zeroes(abi_spatial.c.ke_transform2d_component), std.mem.zeroes(abi_spatial.c.ke_transform2d_component), std.mem.zeroes(abi_spatial.c.ke_transform2d_component) };
        live = .{ 0, 0, 0, 0 };
    }

    fn view(_: [*c]abi_schedule.c.ke_schedule_ctx, index: u32, out_count: [*c]usize) callconv(.c) [*c]const abi_ecs.c.ke_ecs_segment {
        const segment = &segments[index];
        segment.* = std.mem.zeroes(abi_ecs.c.ke_ecs_segment);
        out_count.* = 0;
        if (index == 0 or index > 3) return segment;
        segment.count = live[index];
        segment.entities = &entities;
        columns[index][0] = switch (index) {
            1 => &statics,
            2 => &rigids,
            else => &kinematics,
        };
        columns[index][1] = &runtimes[index - 1];
        columns[index][2] = &transforms[index - 1];
        segment.columns = columns[index][0..].ptr;
        segment.column_count = 3;
        out_count.* = 1;
        return segment;
    }
};

fn nodeModule(physics: *abi_physics.c.ke_physics_2d, rt: *RuntimeSub, tree: *Tree) !*Module {
    const m = try gpa.create(Module);
    m.* = .{ .physics = physics, .types = try typesForTests(), .scheduler = rt.api(), .tree = tree.api() };
    return m;
}

fn setName(destination: []u8, name: []const u8) void {
    @memset(destination, 0);
    @memcpy(destination[0..name.len], name);
}

test "a static body takes the shape set its name resolves to, on the layers it names, and gives it back with its entity" {
    FakeWorld.reset();
    NodeView.reset();
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    var tree: Tree = undefined;
    tree.init();
    const m = try nodeModule(&physics, &rt, &tree);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;

    setName(&NodeView.statics[0].shapes, "brick");
    NodeView.statics[0].collision_layer = 0b0010;
    NodeView.statics[0].collision_mask = 0b0101;
    NodeView.live[1] = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(NodeView.runtimes[0].body.bits != 0);
    try testing.expect(NodeView.runtimes[0].attached);
    try testing.expectEqual(@as(u32, 5), NodeView.runtimes[0].set.bits);
    try testing.expectEqual(abi_physics.c.KE_BODY_TYPE_2D_STATIC, FakeWorld.last_type);
    try testing.expectEqual(@as(usize, 1), FakeWorld.added);
    try testing.expectEqual(@as(u32, 0b0010), FakeWorld.last_filter.layer);
    try testing.expectEqual(@as(u32, 0b0101), FakeWorld.last_filter.mask);
    try testing.expectEqual(@as(usize, 1), FakeWorld.retains);

    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(@as(usize, 1), FakeWorld.added);
    try testing.expectEqual(@as(usize, 0), FakeWorld.destroyed_count);

    NodeView.live[1] = 0;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(@as(usize, 1), FakeWorld.destroyed_count);
    try testing.expectEqual(@as(usize, 1), FakeWorld.releases);

    destroyHandle(m);
    try heap.expectNoLeaks();
}

test "a body whose shape set name nothing holds yet is retried until the set exists" {
    FakeWorld.reset();
    NodeView.reset();
    FakeWorld.sets_available = false;
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    var tree: Tree = undefined;
    tree.init();
    const m = try nodeModule(&physics, &rt, &tree);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;

    setName(&NodeView.statics[0].shapes, "brick");
    NodeView.live[1] = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(NodeView.runtimes[0].body.bits != 0);
    try testing.expect(!NodeView.runtimes[0].attached);
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(!NodeView.runtimes[0].attached);
    try testing.expectEqual(@as(usize, 0), FakeWorld.added);

    FakeWorld.sets_available = true;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(NodeView.runtimes[0].attached);
    try testing.expectEqual(@as(usize, 1), FakeWorld.added);

    destroyHandle(m);
    try heap.expectNoLeaks();
}

test "a body naming no shape set is attached with nothing to attach" {
    FakeWorld.reset();
    NodeView.reset();
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    var tree: Tree = undefined;
    tree.init();
    const m = try nodeModule(&physics, &rt, &tree);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;

    NodeView.live[2] = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(NodeView.runtimes[1].attached);
    try testing.expectEqual(abi_physics.c.KE_BODY_TYPE_2D_DYNAMIC, FakeWorld.last_type);
    try testing.expectEqual(@as(usize, 0), FakeWorld.finds);

    destroyHandle(m);
    try heap.expectNoLeaks();
}

test "a rigidbody is dynamic, continuous when it asks, and takes the velocity and pose the world gives back" {
    FakeWorld.reset();
    NodeView.reset();
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    var tree: Tree = undefined;
    tree.init();
    const m = try nodeModule(&physics, &rt, &tree);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;

    NodeView.rigids[0].collision_detection = abi_physics_components.c.KE_COLLISION_DETECTION_2D_CONTINUOUS;
    NodeView.live[2] = 1;
    FakeWorld.state = .{ .x = 3.0, .y = 4.0, .angle = 0.5, .velocity_x = 6.0, .velocity_y = -2.0, .angular_velocity = 0.25 };
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(FakeWorld.continuous);
    try testing.expectEqual(@as(f32, 6.0), NodeView.rigids[0].linear_velocity.x);
    try testing.expectEqual(@as(f32, -2.0), NodeView.rigids[0].linear_velocity.y);
    try testing.expectEqual(@as(f32, 0.25), NodeView.rigids[0].angular_velocity);
    try testing.expectEqual(@as(f32, 3.0), NodeView.transforms[1].position.x);
    try testing.expectEqual(@as(f32, 0.5), NodeView.transforms[1].rotation);

    destroyHandle(m);
    try heap.expectNoLeaks();
}

test "a kinematic body is moved by the velocity its node holds" {
    FakeWorld.reset();
    NodeView.reset();
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    var tree: Tree = undefined;
    tree.init();
    const m = try nodeModule(&physics, &rt, &tree);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;

    NodeView.live[3] = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(abi_physics.c.KE_BODY_TYPE_2D_KINEMATIC, FakeWorld.last_type);
    const before = FakeWorld.velocities_set;
    NodeView.kinematics[0].linear_velocity = .{ .x = 0.0, .y = 7.0 };
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(before + 1, FakeWorld.velocities_set);

    destroyHandle(m);
    try heap.expectNoLeaks();
}

const Raised = struct {
    var count: usize = 0;
    var targets: [4]abi_ecs.c.ke_entity = undefined;
    var events: [4]abi_ecs.c.ke_component_id = undefined;
    var collisions: [4]abi_physics_components.c.ke_collision2d = undefined;

    fn find(args: zsub.For(abi_framework.c.ke_node_types).Args(.find_component)) abi_result.c.ke_result {
        const name = std.mem.span(args[1].?);
        args[2].?.* = if (std.mem.eql(u8, name, abi_physics_components.c.KE_PHYSICS_EVENT_COLLISION_ENTER)) 71 else 72;
        return R.ok;
    }

    fn raise(args: zsub.For(abi_framework.c.ke_node_types).Args(.raise)) abi_result.c.ke_result {
        targets[count] = args[3];
        events[count] = args[2];
        collisions[count] = @as(*const abi_physics_components.c.ke_collision2d, @ptrCast(@alignCast(args[4].?))).*;
        count += 1;
        return R.ok;
    }

    fn commandsOf(_: ?*abi_schedule.c.ke_schedule_ctx) callconv(.c) ?*abi_ecs.c.ke_ecs_commands {
        return null;
    }
};

test "a contact that begins is raised to both bodies whose type lists the event, naming the other node" {
    FakeWorld.reset();
    NodeView.reset();
    Raised.count = 0;
    var types: TypesSub = undefined;
    try types.init();
    defer types.deinit();
    _ = types.when(.find_component).does(&Raised.find);
    _ = types.when(.handles).returns(true);
    _ = types.when(.raise).does(&Raised.raise);
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    var tree: Tree = undefined;
    tree.init();
    const m = try gpa.create(Module);
    m.* = .{ .physics = &physics, .types = types.api(), .scheduler = rt.api(), .tree = tree.api() };
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;
    ctx.commands = Raised.commandsOf;

    setName(&NodeView.statics[0].shapes, "brick");
    NodeView.live[1] = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(FakeWorld.last_contact_events);
    try m.by_body.put(gpa, 90, 12);
    const own = NodeView.runtimes[0].body;
    FakeWorld.canned[0] = .{ .kind = abi_physics.c.KE_CONTACT_KIND_2D_BEGIN, .body_a = own, .body_b = .{ .bits = 90 }, .normal = .{ .x = 1.0, .y = 0.0 }, .approach_speed = 0.0 };
    FakeWorld.canned_count = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);

    try testing.expectEqual(@as(usize, 2), Raised.count);
    try testing.expectEqual(@as(abi_ecs.c.ke_entity, 11), Raised.targets[0]);
    try testing.expectEqual(@as(abi_ecs.c.ke_entity, 12), Raised.collisions[0].other);
    try testing.expectEqual(@as(f32, -1.0), Raised.collisions[0].normal.x);
    try testing.expectEqual(@as(abi_ecs.c.ke_entity, 12), Raised.targets[1]);
    try testing.expectEqual(@as(abi_ecs.c.ke_entity, 11), Raised.collisions[1].other);
    try testing.expectEqual(@as(f32, 1.0), Raised.collisions[1].normal.x);
    try testing.expectEqual(@as(abi_ecs.c.ke_component_id, 71), Raised.events[0]);

    destroyHandle(m);
    try heap.expectNoLeaks();
}

test "a contact whose bodies' types list no collision event raises nothing" {
    FakeWorld.reset();
    NodeView.reset();
    Raised.count = 0;
    var types: TypesSub = undefined;
    try types.init();
    defer types.deinit();
    _ = types.when(.find_component).does(&Raised.find);
    _ = types.when(.handles).returns(false);
    _ = types.when(.raise).does(&Raised.raise);
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    var tree: Tree = undefined;
    tree.init();
    const m = try gpa.create(Module);
    m.* = .{ .physics = &physics, .types = types.api(), .scheduler = rt.api(), .tree = tree.api() };
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;
    ctx.commands = Raised.commandsOf;

    setName(&NodeView.statics[0].shapes, "brick");
    NodeView.live[1] = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(!FakeWorld.last_contact_events);
    try m.by_body.put(gpa, 90, 12);
    FakeWorld.canned[0] = .{ .kind = abi_physics.c.KE_CONTACT_KIND_2D_BEGIN, .body_a = NodeView.runtimes[0].body, .body_b = .{ .bits = 90 }, .normal = .{ .x = 1.0, .y = 0.0 }, .approach_speed = 0.0 };
    FakeWorld.canned_count = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(@as(usize, 0), Raised.count);

    destroyHandle(m);
    try heap.expectNoLeaks();
}

const OrphanView = struct {
    var colliders: [1]abi_physics_components.c.ke_collider2d_component = undefined;
    var transforms: [1]abi_spatial.c.ke_transform2d_component = undefined;
    var hierarchies: [1]abi_framework_components.c.ke_hierarchy_component = undefined;
    var entities: [1]abi_ecs.c.ke_entity = .{9};
    var columns: [2]?*anyopaque = undefined;
    var segment: abi_ecs.c.ke_ecs_segment = undefined;
    var hierarchy_reads: usize = 0;

    fn view(_: [*c]abi_schedule.c.ke_schedule_ctx, index: u32, out_count: [*c]usize) callconv(.c) [*c]const abi_ecs.c.ke_ecs_segment {
        segment = std.mem.zeroes(abi_ecs.c.ke_ecs_segment);
        segment.entities = &entities;
        segment.count = 1;
        switch (index) {
            0 => columns = .{ &colliders, &transforms },
            2 => {
                hierarchy_reads += 1;
                columns = .{ &hierarchies, null };
            },
            else => segment.count = 0,
        }
        segment.columns = columns[0..].ptr;
        out_count.* = 1;
        return &segment;
    }
};

test "a collider with no body above it is retried only once the hierarchy has moved" {
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    var tree: Tree = undefined;
    tree.init();
    const m = try gpa.create(Module);
    m.* = .{ .physics = &physics, .types = try typesForTests(), .scheduler = rt.api(), .tree = tree.api() };
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = OrphanView.view;

    OrphanView.colliders[0] = std.mem.zeroes(abi_physics_components.c.ke_collider2d_component);
    OrphanView.hierarchies[0] = std.mem.zeroes(abi_framework_components.c.ke_hierarchy_component);
    OrphanView.hierarchy_reads = 0;

    try testing.expect(colliderSystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(colliderSystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(@as(usize, 1), OrphanView.hierarchy_reads);

    tree.generation += 1;
    try testing.expect(colliderSystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(@as(usize, 2), OrphanView.hierarchy_reads);
    try testing.expect(!OrphanView.colliders[0].attached);

    destroyHandle(m);
    try heap.expectNoLeaks();
}

test "the library's part is physics_body2d, built from its factory" {
    var count: usize = 0;
    const p = ke_physics_body2d_parts(&count).?;
    try std.testing.expectEqual(@as(usize, 2), count);
    try std.testing.expectEqualStrings("physics_body2d", std.mem.span(p.name.?));
    try std.testing.expectEqual(@as(usize, 0), p.provides_count);
    try std.testing.expectEqual(@as(usize, 5), p.slot_count);
    const hook = @as([*]const abi_part.c.ke_part_slot, @ptrCast(p.slots.?))[4];
    try std.testing.expectEqualStrings("fixed_post_update", std.mem.span(hook.name.?));
    try std.testing.expectEqualStrings("ke_schedule_set", std.mem.span(hook.contract.?));
}

test "destroying the module destroys the bodies it created" {
    FakeWorld.reset();
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    const m = try gpa.create(Module);
    var tree: Tree = undefined;
    tree.init();
    m.* = .{ .physics = &physics, .types = try typesForTests(), .scheduler = rt.api(), .tree = tree.api() };
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = BodyView.view;

    BodyView.bodies[0] = std.mem.zeroes(abi_physics_components.c.ke_body2d_component);
    BodyView.live = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);

    destroyHandle(m);
    try testing.expectEqual(@as(usize, 1), FakeWorld.destroyed_count);
    try heap.expectNoLeaks();
}
