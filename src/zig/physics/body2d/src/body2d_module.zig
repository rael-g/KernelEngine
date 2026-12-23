//! Keeps the entity components of 2D bodies in agreement with a `ke_physics_2d` world, through one
//! fixed-post-update-phase system, and raises the collisions of a step to the nodes that list them.

const abi_physics_contract = @import("abi_physics_contract");
const abi_spatial_contract = @import("abi_spatial_contract");
const abi_physics_components = @import("abi_physics_components");
const abi_node_types = @import("abi_node_types");
const abi_nodes = @import("abi_nodes");
const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_physics_body2d").logFn };

const abi_ecs = @import("abi_ecs");
const abi_ecs_components = @import("abi_ecs_components");
const abi_math = @import("abi_math");
const abi_physics = @import("abi_physics");
const abi_physics_shapes = @import("abi_physics_shapes");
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
    body: abi_physics_shapes.c.ke_body_2d,
    seen: u64,
    set: abi_physics_shapes.c.ke_shape_set_2d = .{ .bits = 0 },
    warned: bool = false,
};

/// The state behind the owner `ke_physics_body2d_create` returns. The query declarations point into
/// this struct's own term arrays, so its address must stay fixed while the system is registered. `physics` is borrowed from the factory; `scheduler` is the schedule of the hook the
/// systems are registered in. `tracked` holds every body the module created, by entity, and
/// `update` counts the body system's runs, so a body whose entity no longer holds it is found.
const Module = struct {
    physics: *abi_physics.c.ke_physics_2d,
    types: *abi_node_types.c.ke_node_types,
    nodes: *abi_nodes.c.ke_nodes,
    enter_event: abi_node_types.c.ke_event_id = abi_ecs_components.c.KE_COMPONENT_INVALID,
    exit_event: abi_node_types.c.ke_event_id = abi_ecs_components.c.KE_COMPONENT_INVALID,
    by_body: std.AutoHashMapUnmanaged(u32, abi_ecs.c.ke_entity) = .empty,
    contact_buffer: []abi_physics.c.ke_contact_event_2d = &.{},
    scheduler: *abi_schedule.c.ke_schedule,
    body_system: abi_schedule.c.ke_schedule_system_id = 0,
    set: [1]abi_schedule.c.ke_schedule_set_id = .{0},
    tracked: std.AutoHashMapUnmanaged(abi_ecs.c.ke_entity, Tracked) = .empty,
    update: u64 = 0,
    body_queries_terms: [9]abi_ecs.c.ke_ecs_query_term = undefined,
    body_queries: [3]abi_ecs.c.ke_ecs_query_desc = undefined,
};

fn moduleOf(user: ?*anyopaque) *Module {
    return @ptrCast(@alignCast(user.?));
}

const log = std.log.scoped(.physics_body2d);
const R = @import("result").Result(.{});

/// The fixed-post-update-phase system that reconciles every body with its node, in this order: a node
/// with no body gets one at its transform, with its properties and, once its shape set name resolves,
/// its shapes; a transform, a velocity or an impulse that differs from the world's is pushed in;
/// a recorded body whose entity no longer holds it is destroyed; the world steps by `dt`; every
/// dynamic and kinematic body's velocities are written back into its component and its position and
/// angle into its transform; the contacts of the step are raised to the nodes that list them. A body
/// created here is therefore simulated in the same update. The body type, gravity scale, damping,
/// fixed rotation and collision detection are read only when the body is created. A failed creation,
/// or a body the module cannot record, leaves the node without a body, to be retried on the next
/// update; nothing is written to the error output and the system still returns true.
fn bodySystem(ctx: ?*abi_schedule.c.ke_schedule_ctx, user: ?*anyopaque, dt: f32) callconv(.c) abi_result.c.ke_result {
    const m = moduleOf(user);
    m.update += 1;
    prepare(.static, m, ctx);
    prepare(.rigid, m, ctx);
    prepare(.kinematic, m, ctx);
    destroyUnseen(m);
    m.physics.step.?(m.physics, dt);
    publish(.rigid, m, ctx);
    publish(.kinematic, m, ctx);
    raiseContacts(m, ctx);
    return R.ok;
}

const BodyKind = enum { static, rigid, kinematic };

fn Authored(comptime kind: BodyKind) type {
    return switch (kind) {
        .static => abi_physics_components.c.ke_static_body2d,
        .rigid => abi_physics_components.c.ke_rigidbody2d,
        .kinematic => abi_physics_components.c.ke_kinematic_body2d,
    };
}

fn queryOf(comptime kind: BodyKind) u32 {
    return switch (kind) {
        .static => 0,
        .rigid => 1,
        .kinematic => 2,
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
        const poses: [*c]abi_spatial.c.ke_node2d = @ptrCast(@alignCast(segs.?[s].columns.?[2]));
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
fn spawnBody(comptime kind: BodyKind, m: *Module, entity: abi_ecs.c.ke_entity, body: *Authored(kind), runtime: *abi_physics_components.c.ke_body2d_runtime_component, pose: abi_spatial.c.ke_node2d) bool {
    const p = m.physics;
    const world_type = switch (kind) {
        .static => abi_physics_shapes.c.KE_BODY_TYPE_2D_STATIC,
        .rigid => abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC,
        .kinematic => abi_physics_shapes.c.KE_BODY_TYPE_2D_KINEMATIC,
    };
    var created: abi_physics_shapes.c.ke_body_2d = undefined;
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

/// Registers the two collision events, each addressed to the body it concerns, and keeps the ids.
fn registerEvents(m: *Module) R.Error!void {
    const data = abi_physics_components.c.ke_collision2d;
    const enter: abi_node_types.c.ke_event_desc = .{ .name = abi_physics_components.c.KE_PHYSICS_EVENT_COLLISION_ENTER, .size = @sizeOf(data), .alignment = @alignOf(data), .form = abi_node_types.c.KE_EVENT_ADDRESSED };
    const exit: abi_node_types.c.ke_event_desc = .{ .name = abi_physics_components.c.KE_PHYSICS_EVENT_COLLISION_EXIT, .size = @sizeOf(data), .alignment = @alignOf(data), .form = abi_node_types.c.KE_EVENT_ADDRESSED };
    try R.check(m.types.register_event.?(m.types, &enter, &m.enter_event));
    try R.check(m.types.register_event.?(m.types, &exit, &m.exit_event));
}

/// Whether the node's type lists either collision event, which is what turns its contacts on.
fn listensToContacts(m: *Module, entity: abi_ecs.c.ke_entity) bool {
    return (m.enter_event != abi_ecs_components.c.KE_COMPONENT_INVALID and m.nodes.handles.?(m.nodes, entity, m.enter_event)) or
        (m.exit_event != abi_ecs_components.c.KE_COMPONENT_INVALID and m.nodes.handles.?(m.nodes, entity, m.exit_event));
}

/// After the step, reads the contacts of the step and raises, to each of the two bodies of a begin or
/// an end whose node's type lists the event, a collision naming the other node.
fn raiseContacts(m: *Module, ctx: ?*abi_schedule.c.ke_schedule_ctx) void {
    const p = m.physics;
    if (m.enter_event == abi_ecs_components.c.KE_COMPONENT_INVALID and m.exit_event == abi_ecs_components.c.KE_COMPONENT_INVALID) return;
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
        if (event == abi_ecs_components.c.KE_COMPONENT_INVALID) continue;
        const a = m.by_body.get(contact.body_a.bits) orelse continue;
        const b = m.by_body.get(contact.body_b.bits) orelse continue;
        tell(m, commands, event, a, b, contact.body_a, contact.body_b, -1.0, contact.normal);
        tell(m, commands, event, b, a, contact.body_b, contact.body_a, 1.0, contact.normal);
    }
}

fn tell(m: *Module, commands: ?*abi_ecs.c.ke_ecs_commands, event: abi_node_types.c.ke_event_id, node: abi_ecs.c.ke_entity, other: abi_ecs.c.ke_entity, node_body: abi_physics_shapes.c.ke_body_2d, other_body: abi_physics_shapes.c.ke_body_2d, side: f32, normal: abi_math.c.ke_vec2) void {
    if (!m.nodes.handles.?(m.nodes, node, event)) return;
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
    const rc = m.nodes.raise.?(m.nodes, commands, event, node, &collision, @sizeOf(abi_physics_components.c.ke_collision2d));
    if (rc != R.ok) log.warn("a collision on entity {d} could not be raised", .{node});
}

/// Gives the body the shape set its node names. A node naming none has nothing to attach; a name no
/// set holds yet is logged once and tried again on the next update.
fn attachShapes(m: *Module, entity: abi_ecs.c.ke_entity, body: anytype, runtime: *abi_physics_components.c.ke_body2d_runtime_component) void {
    const p = m.physics;
    const name: [*:0]const u8 = body.shapes orelse "";
    if (name[0] == 0) {
        runtime.attached = true;
        return;
    }
    var set: abi_physics_shapes.c.ke_shape_set_2d = undefined;
    const tracked = m.tracked.getPtr(entity) orelse return;
    if (p.find_shape_set.?(p, name, &set) != R.ok) {
        if (!tracked.warned) log.warn("body on entity {d}: no shape set named '{s}'; it has no shape until one is created", .{ entity, std.mem.span(name) });
        tracked.warned = true;
        return;
    }
    if (p.retain_shape_set.?(p, set) != R.ok) return;
    const filter = abi_physics_shapes.c.ke_collision_filter_2d{ .layer = body.collision_layer, .mask = body.collision_mask };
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
        const poses: [*c]abi_spatial.c.ke_node2d = @ptrCast(@alignCast(segs.?[s].columns.?[2]));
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

fn releaseSet(m: *Module, set: abi_physics_shapes.c.ke_shape_set_2d) void {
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
        it = m.tracked.iterator();
    }
}

/// Registers the body system in `m.set` of `m.scheduler`.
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
}

/// The owner's `destroy`: unregisters the system, then destroys the bodies the module created, so the
/// physics world it was given must still be alive.
fn destroyHandle(ref: ?*anyopaque) callconv(.c) void {
    const m: *Module = @ptrCast(@alignCast(ref orelse return));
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

/// Registers the component ids with the ECS, prepares the queries of the system and registers it in
/// `fixed_post_update_set` of `fixed_post_update`. Fails with invalid argument for a missing
/// argument, out of memory for a failed allocation, and the ecs's or the schedule's code when either
/// refuses. On success, the owner's `destroy` frees the module.
export fn ke_physics_body2d_create(
    ecs: ?*abi_ecs.c.ke_ecs,
    physics: ?*abi_physics.c.ke_physics_2d,
    types: ?*abi_node_types.c.ke_node_types,
    nodes: ?*abi_nodes.c.ke_nodes,
    fixed_post_update: ?*abi_schedule.c.ke_schedule,
    fixed_post_update_set: abi_schedule.c.ke_schedule_set_id,
    out_module: ?*abi_part.c.ke_owner,
) callconv(.c) abi_result.c.ke_result {
    const out = out_module orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    out.* = create(ecs, physics, types, nodes, fixed_post_update, fixed_post_update_set) catch |err| {
        log.warn("creating the body2d module failed: {t}", .{err});
        return R.code(err);
    };
    return R.ok;
}

fn create(ecs_in: ?*abi_ecs.c.ke_ecs, physics_in: ?*abi_physics.c.ke_physics_2d, types_in: ?*abi_node_types.c.ke_node_types, nodes_in: ?*abi_nodes.c.ke_nodes, schedule_in: ?*abi_schedule.c.ke_schedule, set: abi_schedule.c.ke_schedule_set_id) R.Error!abi_part.c.ke_owner {
    const ecs = ecs_in orelse return error.InvalidArgument;
    const physics = physics_in orelse return error.InvalidArgument;
    const types = types_in orelse return error.InvalidArgument;
    const nodes = nodes_in orelse return error.InvalidArgument;
    const schedule = schedule_in orelse return error.InvalidArgument;

    const m = gpa.create(Module) catch return error.OutOfMemory;
    errdefer gpa.destroy(m);
    m.* = .{ .physics = physics, .types = types, .nodes = nodes, .scheduler = schedule, .set = .{set} };
    try registerEvents(m);
    var transform_cid: abi_ecs.c.ke_component_id = abi_ecs_components.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_spatial_contract.c.ke_node2d_desc, &transform_cid));

    var static_cid: abi_ecs.c.ke_component_id = abi_ecs_components.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_physics_contract.c.ke_static_body2d_desc, &static_cid));
    var rigid_cid: abi_ecs.c.ke_component_id = abi_ecs_components.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_physics_contract.c.ke_rigidbody2d_desc, &rigid_cid));
    var kinematic_cid: abi_ecs.c.ke_component_id = abi_ecs_components.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_physics_contract.c.ke_kinematic_body2d_desc, &kinematic_cid));
    var runtime_cid: abi_ecs.c.ke_component_id = abi_ecs_components.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_physics_contract.c.ke_body2d_runtime_component_desc, &runtime_cid));

    const wr = abi_ecs.c.KE_ECS_ACCESS_WRITE;
    m.body_queries_terms = .{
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
        .{ .terms = m.body_queries_terms[0..].ptr, .term_count = 3 },
        .{ .terms = m.body_queries_terms[3..].ptr, .term_count = 3 },
        .{ .terms = m.body_queries_terms[6..].ptr, .term_count = 3 },
    };
    try register(m);
    return .{ .ref = m, .destroy = destroyHandle };
}

comptime {
    _ = @import("physics_nodes.zig");
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_physics_body2d_create, .{ .name = "physics_body2d", .slots = &.{ "ecs", "physics", "types", "nodes" }, .hooks = &.{"fixed_post_update"}, .set_log = @ptrCast(&@import("log").Destination("ke_physics_body2d").setLogCallback) }),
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
    types: ?*abi_node_types.c.ke_node_types = null,
    nodes: ?*abi_nodes.c.ke_nodes = null,
};

fn made(deps: *const Deps) !abi_part.c.ke_owner {
    var h: abi_part.c.ke_owner = undefined;
    try R.check(ke_physics_body2d_create(deps.ecs, deps.physics, deps.types, deps.nodes, deps.scheduler, 0, &h));
    return h;
}

const zsub = @import("zsub");

const EcsSub = zsub.For(abi_ecs.c.ke_ecs);
const TypesSub = zsub.For(abi_node_types.c.ke_node_types);
const NodesSub = zsub.For(abi_nodes.c.ke_nodes);

var shared_types: TypesSub = undefined;
var shared_types_ready = false;

fn typesForTests() !*abi_node_types.c.ke_node_types {
    if (!shared_types_ready) {
        try shared_types.init();
        _ = shared_types.when(.register_event).writesFresh(2);
        shared_types_ready = true;
    }
    return shared_types.api();
}

var shared_nodes: NodesSub = undefined;
var shared_nodes_ready = false;

fn nodesForTests() !*abi_nodes.c.ke_nodes {
    if (!shared_nodes_ready) {
        try shared_nodes.init();
        _ = shared_nodes.when(.handles).returns(false);
        shared_nodes_ready = true;
    }
    return shared_nodes.api();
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
    params.types = try typesForTests();
    params.nodes = try nodesForTests();

    const h = try made(&params);
    try rt.received(.register_system).times(1);
    h.destroy.?(h.ref);
    try rt.received(.unregister_system).sameAs(rt.received(.register_system));
    try heap.expectNoLeaks();
}

test "a body2d module missing its ecs, physics, node types or schedule is refused" {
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
    try testing.expect(std.meta.isError(made(&params)));
    params.types = try typesForTests();
    params.nodes = try nodesForTests();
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
        params.types = try typesForTests();
        params.nodes = try nodesForTests();

        try testing.expect(std.meta.isError(made(&params)));
        try rt.received(.unregister_system).times(@intCast(answers.len - 1));
        try heap.expectNoLeaks();
    }
}

const FakeWorld = struct {
    var next_body: abi_physics_shapes.c.ke_body_2d = .{ .bits = 1 };
    var destroyed: [4]abi_physics_shapes.c.ke_body_2d = undefined;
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
    var last_filter: abi_physics_shapes.c.ke_collision_filter_2d = undefined;
    var last_type: abi_physics_shapes.c.ke_body_type_2d = 0;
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

    fn findShapeSet(_: [*c]abi_physics.c.ke_physics_2d, name: [*c]const u8, out: [*c]abi_physics_shapes.c.ke_shape_set_2d) callconv(.c) abi_result.c.ke_result {
        finds += 1;
        if (!sets_available or !std.mem.eql(u8, std.mem.span(name), std.mem.span(known_set))) return R.code(error.NotFound);
        out.* = .{ .bits = 5 };
        return R.ok;
    }

    fn retainShapeSet(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics_shapes.c.ke_shape_set_2d) callconv(.c) abi_result.c.ke_result {
        retains += 1;
        return R.ok;
    }

    fn releaseShapeSet(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics_shapes.c.ke_shape_set_2d) callconv(.c) abi_result.c.ke_result {
        releases += 1;
        return R.ok;
    }

    fn addShapeSet(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics_shapes.c.ke_body_2d, _: abi_physics_shapes.c.ke_shape_set_2d, filter: abi_physics_shapes.c.ke_collision_filter_2d, contact_events: bool) callconv(.c) abi_result.c.ke_result {
        last_contact_events = contact_events;
        added += 1;
        last_filter = filter;
        return R.ok;
    }

    fn setBodyContinuous(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics_shapes.c.ke_body_2d, on: bool) callconv(.c) void {
        continuous = on;
    }

    fn setBodyDamping(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics_shapes.c.ke_body_2d, _: f32, _: f32) callconv(.c) void {}

    fn recordImpulse(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics_shapes.c.ke_body_2d, impulse: abi_math.c.ke_vec2) callconv(.c) void {
        impulses += 1;
        last_impulse = impulse;
    }

    fn createBody(_: [*c]abi_physics.c.ke_physics_2d, body_type: abi_physics_shapes.c.ke_body_type_2d, _: abi_math.c.ke_vec2, out_body: [*c]abi_physics_shapes.c.ke_body_2d) callconv(.c) abi_result.c.ke_result {
        last_type = body_type;
        next_body.bits += 1;
        out_body.* = .{ .bits = next_body.bits - 1 };
        return R.ok;
    }

    fn destroyBody(_: [*c]abi_physics.c.ke_physics_2d, body: abi_physics_shapes.c.ke_body_2d) callconv(.c) void {
        destroyed[destroyed_count] = body;
        destroyed_count += 1;
    }

    fn getBodyState(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics_shapes.c.ke_body_2d, out: [*c]abi_physics.c.ke_body_state_2d) callconv(.c) void {
        out.* = state;
    }

    fn setBodyPosition(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics_shapes.c.ke_body_2d, _: abi_math.c.ke_vec2, _: f32) callconv(.c) void {}
    fn setBodyVelocity(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics_shapes.c.ke_body_2d, _: abi_math.c.ke_vec2) callconv(.c) void {
        velocities_set += 1;
    }
    fn setBodyFixedRotation(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics_shapes.c.ke_body_2d, _: bool) callconv(.c) void {}
    fn setBodyGravityScale(_: [*c]abi_physics.c.ke_physics_2d, _: abi_physics_shapes.c.ke_body_2d, _: f32) callconv(.c) void {}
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

const NodeView = struct {
    var statics: [1]abi_physics_components.c.ke_static_body2d = undefined;
    var rigids: [1]abi_physics_components.c.ke_rigidbody2d = undefined;
    var kinematics: [1]abi_physics_components.c.ke_kinematic_body2d = undefined;
    var runtimes: [3]abi_physics_components.c.ke_body2d_runtime_component = undefined;
    var transforms: [3]abi_spatial.c.ke_node2d = undefined;
    var entities: [1]abi_ecs.c.ke_entity = .{11};
    var columns: [3][3]?*anyopaque = undefined;
    var segments: [3]abi_ecs.c.ke_ecs_segment = undefined;
    var live: [3]usize = .{ 0, 0, 0 };

    fn reset() void {
        statics[0] = std.mem.zeroes(abi_physics_components.c.ke_static_body2d);
        rigids[0] = std.mem.zeroes(abi_physics_components.c.ke_rigidbody2d);
        kinematics[0] = std.mem.zeroes(abi_physics_components.c.ke_kinematic_body2d);
        runtimes = .{ std.mem.zeroes(abi_physics_components.c.ke_body2d_runtime_component), std.mem.zeroes(abi_physics_components.c.ke_body2d_runtime_component), std.mem.zeroes(abi_physics_components.c.ke_body2d_runtime_component) };
        transforms = .{ std.mem.zeroes(abi_spatial.c.ke_node2d), std.mem.zeroes(abi_spatial.c.ke_node2d), std.mem.zeroes(abi_spatial.c.ke_node2d) };
        live = .{ 0, 0, 0 };
    }

    fn view(_: [*c]abi_schedule.c.ke_schedule_ctx, index: u32, out_count: [*c]usize) callconv(.c) [*c]const abi_ecs.c.ke_ecs_segment {
        const segment = &segments[index];
        segment.* = std.mem.zeroes(abi_ecs.c.ke_ecs_segment);
        out_count.* = 0;
        if (index > 2) return segment;
        segment.count = live[index];
        segment.entities = &entities;
        columns[index][0] = switch (index) {
            0 => &statics,
            1 => &rigids,
            else => &kinematics,
        };
        columns[index][1] = &runtimes[index];
        columns[index][2] = &transforms[index];
        segment.columns = columns[index][0..].ptr;
        segment.column_count = 3;
        out_count.* = 1;
        return segment;
    }
};

fn nodeModule(physics: *abi_physics.c.ke_physics_2d, rt: *RuntimeSub) !*Module {
    const m = try gpa.create(Module);
    m.* = .{ .physics = physics, .types = try typesForTests(), .nodes = try nodesForTests(), .scheduler = rt.api() };
    return m;
}

fn setName(destination: *?[*:0]const u8, name: [*:0]const u8) void {
    destination.* = name;
}

test "a static body takes the shape set its name resolves to, on the layers it names, and gives it back with its entity" {
    FakeWorld.reset();
    NodeView.reset();
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    const m = try nodeModule(&physics, &rt);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;

    setName(&NodeView.statics[0].shapes, "brick");
    NodeView.statics[0].collision_layer = 0b0010;
    NodeView.statics[0].collision_mask = 0b0101;
    NodeView.live[0] = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(NodeView.runtimes[0].body.bits != 0);
    try testing.expect(NodeView.runtimes[0].attached);
    try testing.expectEqual(@as(u32, 5), NodeView.runtimes[0].set.bits);
    try testing.expectEqual(abi_physics_shapes.c.KE_BODY_TYPE_2D_STATIC, FakeWorld.last_type);
    try testing.expectEqual(@as(usize, 1), FakeWorld.added);
    try testing.expectEqual(@as(u32, 0b0010), FakeWorld.last_filter.layer);
    try testing.expectEqual(@as(u32, 0b0101), FakeWorld.last_filter.mask);
    try testing.expectEqual(@as(usize, 1), FakeWorld.retains);

    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(@as(usize, 1), FakeWorld.added);
    try testing.expectEqual(@as(usize, 0), FakeWorld.destroyed_count);

    NodeView.live[0] = 0;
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
    const m = try nodeModule(&physics, &rt);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;

    setName(&NodeView.statics[0].shapes, "brick");
    NodeView.live[0] = 1;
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
    const m = try nodeModule(&physics, &rt);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;

    NodeView.live[1] = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(NodeView.runtimes[1].attached);
    try testing.expectEqual(abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, FakeWorld.last_type);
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
    const m = try nodeModule(&physics, &rt);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;

    NodeView.rigids[0].collision_detection = abi_physics_components.c.KE_COLLISION_DETECTION_2D_CONTINUOUS;
    NodeView.live[1] = 1;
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
    const m = try nodeModule(&physics, &rt);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;

    NodeView.live[2] = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(abi_physics_shapes.c.KE_BODY_TYPE_2D_KINEMATIC, FakeWorld.last_type);
    const before = FakeWorld.velocities_set;
    NodeView.kinematics[0].linear_velocity = .{ .x = 0.0, .y = 7.0 };
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(before + 1, FakeWorld.velocities_set);

    destroyHandle(m);
    try heap.expectNoLeaks();
}

test "a pending impulse is applied once before the step and cleared" {
    FakeWorld.reset();
    NodeView.reset();
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    const m = try nodeModule(&physics, &rt);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;

    NodeView.live[1] = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(@as(usize, 0), FakeWorld.impulses);

    NodeView.rigids[0].impulse = .{ .x = 1, .y = 0 };
    NodeView.rigids[0].impulse.x += 2;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);
    try testing.expectEqual(@as(usize, 1), FakeWorld.impulses);
    try testing.expectEqual(@as(f32, 3), FakeWorld.last_impulse.x);
    try testing.expectEqual(@as(f32, 0), NodeView.rigids[0].impulse.x);

    destroyHandle(m);
    try heap.expectNoLeaks();
}

const Raised = struct {
    var count: usize = 0;
    var targets: [4]abi_ecs.c.ke_entity = undefined;
    var events: [4]abi_node_types.c.ke_event_id = undefined;
    var collisions: [4]abi_physics_components.c.ke_collision2d = undefined;

    fn raise(args: zsub.For(abi_nodes.c.ke_nodes).Args(.raise)) abi_result.c.ke_result {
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
    var nodes: NodesSub = undefined;
    try nodes.init();
    defer nodes.deinit();
    _ = nodes.when(.handles).returns(true);
    _ = nodes.when(.raise).does(&Raised.raise);
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    const m = try gpa.create(Module);
    m.* = .{ .physics = &physics, .types = try typesForTests(), .nodes = nodes.api(), .scheduler = rt.api(), .enter_event = 71, .exit_event = 72 };
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;
    ctx.commands = Raised.commandsOf;

    setName(&NodeView.statics[0].shapes, "brick");
    NodeView.live[0] = 1;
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
    try testing.expectEqual(@as(abi_node_types.c.ke_event_id, 71), Raised.events[0]);

    destroyHandle(m);
    try heap.expectNoLeaks();
}

test "a contact whose bodies' types list no collision event raises nothing" {
    FakeWorld.reset();
    NodeView.reset();
    Raised.count = 0;
    var nodes: NodesSub = undefined;
    try nodes.init();
    defer nodes.deinit();
    _ = nodes.when(.handles).returns(false);
    _ = nodes.when(.raise).does(&Raised.raise);
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    const m = try gpa.create(Module);
    m.* = .{ .physics = &physics, .types = try typesForTests(), .nodes = nodes.api(), .scheduler = rt.api(), .enter_event = 71, .exit_event = 72 };
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;
    ctx.commands = Raised.commandsOf;

    setName(&NodeView.statics[0].shapes, "brick");
    NodeView.live[0] = 1;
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
    NodeView.reset();
    var physics = FakeWorld.api();
    var rt: RuntimeSub = undefined;
    try substituteRuntime(&rt);
    defer rt.deinit();
    const m = try nodeModule(&physics, &rt);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.view = NodeView.view;

    NodeView.live[0] = 1;
    try testing.expect(bodySystem(&ctx, m, 0.0) == R.ok);

    destroyHandle(m);
    try testing.expectEqual(@as(usize, 1), FakeWorld.destroyed_count);
    try heap.expectNoLeaks();
}
