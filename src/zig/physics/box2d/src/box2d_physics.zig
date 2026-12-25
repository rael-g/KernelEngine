//! The Box2D backend of the 2D physics contract: the exported factory `ke_physics_2d_box2d_create`
//! and the slots of the `ke_physics_2d` it returns, all working on one world.

const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_physics_2d_box2d").logFn };

pub const _DllMainCRTStartup = @import("dll_entry")._DllMainCRTStartup;

const abi_math = @import("abi_math");
const abi_physics = @import("abi_physics");
const abi_physics_shapes = @import("abi_physics_shapes");
const abi_shape_sets = @import("abi_shape_sets");
const abi_part = @import("abi_part");
const part = @import("part");
const abi_result = @import("abi_result");
const abi_settings = @import("abi_settings");
const settings_schema = @import("settings_schema");
const abi_completion = @import("abi_completion");
const abi_job = @import("abi_job");
const abi_factory = @import("abi_physics_2d_box2d_factory");
const b2 = @import("box2d");
const heap = @import("heap");

/// The world's settings: the contract's keys, with this implementation's defaults.
const Config = struct {
    gravity_x: f32 = 0.0,
    gravity_y: f32 = 0.0,
};

/// Error reporter bound to this file's C error types; every failure in this file is reported
/// through it.
const R = @import("result").Result(.{});

const sub_step_count: c_int = 4;

const initial_body_capacity: u32 = 64;

/// One position of the body table. Once `live` is false the Box2D body has been destroyed and
/// `body` is no longer valid. The entry stays in the table so its position is not reused.
const Entry = struct {
    body: b2.b2BodyId,
    live: bool,
    velocity: b2.b2Vec2 = .{ .x = 0.0, .y = 0.0 },
};

/// Allocated by the factory and freed by `destroy`. `bodies` is null until the first body is
/// created, and then holds `body_capacity` entries, of which the first `body_count` are used.
/// `world` is assigned before the factory returns the state's vtable. A body id handed through
/// the contract is its position in `bodies` plus one, so zero stays `KE_BODY_2D_INVALID`; a
/// destroyed body keeps its position, marked dead, so an id is never reused and a stale id fails
/// `lookup`. Fixtures are not tracked here: they belong to the Box2D body. Nothing locks, so a
/// world must be driven from one thread at a time.
const State = struct {
    api: abi_physics.c.ke_physics_2d,
    shape_sets: abi_shape_sets.c.ke_shape_sets_2d,
    jobs: *abi_job.c.ke_job_system,
    world: b2.b2WorldId,
    bodies: ?[*]Entry,
    body_count: u32,
    body_capacity: u32,
    sets: std.ArrayList(Set),
    contacts: std.ArrayList(abi_physics.c.ke_contact_event_2d),
};

/// One position of the shape set table. A set's id is its position plus one. Its name holds one
/// reference; once the last is given up the set is dead, its shapes are freed, and the position is not
/// reused.
const Set = struct {
    name: ?[:0]u8,
    shapes: []abi_physics_shapes.c.ke_shape_desc_2d,
    references: u32,
    live: bool,
};

fn stateOf(self: *abi_physics.c.ke_physics_2d) *State {
    return @ptrCast(@alignCast(self.handle));
}

fn stateOfSets(self: ?*abi_shape_sets.c.ke_shape_sets_2d) ?*State {
    const sets = self orelse return null;
    return @ptrCast(@alignCast(sets.handle orelse return null));
}

/// The part's `provided`: the instance's `ke_physics_2d`, then its `ke_shape_sets_2d`.
fn provided(instance: ?*anyopaque, index: usize) callconv(.c) ?*anyopaque {
    const api: *abi_physics.c.ke_physics_2d = @ptrCast(@alignCast(instance orelse return null));
    return if (index == 0) api else &stateOf(api).shape_sets;
}

const log = std.log.scoped(.physics_2d_box2d);

/// Every operation on an existing body resolves its id here. A null result means the operation
/// does nothing or reports that the body was not found.
fn lookup(s: *State, id: abi_physics_shapes.c.ke_body_2d) ?b2.b2BodyId {
    if (id.bits == 0) return null;
    const idx = id.bits - 1;
    if (idx >= s.body_count) return null;
    const entry = s.bodies.?[idx];
    return if (entry.live) entry.body else null;
}

/// Takes effect on the next step; a null vtable or handle is ignored.
fn setGravity(self_in: ?*abi_physics.c.ke_physics_2d, gravity: abi_math.c.ke_vec2) callconv(.c) void {
    const self = self_in orelse return;
    if (self.handle == null) return;
    b2.b2World_SetGravity(stateOf(self).world, .{ .x = gravity.x, .y = gravity.y });
}

/// Advances the world by the given seconds, split into `sub_step_count` sub-steps. It does not
/// read the body table.
fn step(self_in: ?*abi_physics.c.ke_physics_2d, dt: f32) callconv(.c) void {
    const self = self_in orelse return;
    if (self.handle == null) return;
    const s = stateOf(self);
    if (s.bodies) |bodies| for (bodies[0..s.body_count]) |*entry| {
        if (entry.live) entry.velocity = b2.b2Body_GetLinearVelocity(entry.body);
    };
    b2.b2World_Step(s.world, dt, sub_step_count);
    collectContacts(s);
}

/// Replaces the contacts of the previous step with the ones the world just produced, each shape
/// resolved to the contract id of its body; an end event whose shape died with its body is dropped.
/// A contact that cannot be recorded for lack of memory is dropped and logged.
fn collectContacts(s: *State) void {
    s.contacts.clearRetainingCapacity();
    const events = b2.b2World_GetContactEvents(s.world);
    var i: usize = 0;
    while (i < @as(usize, @intCast(events.beginCount))) : (i += 1) {
        const e = events.beginEvents[i];
        pushContact(s, abi_physics.c.KE_CONTACT_KIND_2D_BEGIN, e.shapeIdA, e.shapeIdB, e.manifold.normal, 0.0);
        pushImpact(s, e.shapeIdA, e.shapeIdB, e.manifold.normal);
    }
    i = 0;
    while (i < @as(usize, @intCast(events.endCount))) : (i += 1) {
        const e = events.endEvents[i];
        pushContact(s, abi_physics.c.KE_CONTACT_KIND_2D_END, e.shapeIdA, e.shapeIdB, .{ .x = 0.0, .y = 0.0 }, 0.0);
    }
}

fn pushContact(s: *State, kind: abi_physics.c.ke_contact_kind_2d, a: b2.b2ShapeId, b: b2.b2ShapeId, normal: b2.b2Vec2, approach_speed: f32) void {
    if (!b2.b2Shape_IsValid(a) or !b2.b2Shape_IsValid(b)) return;
    const body_a = bodyIdOf(a);
    const body_b = bodyIdOf(b);
    s.contacts.append(heap.gpa, .{ .kind = kind, .body_a = body_a, .body_b = body_b, .normal = .{ .x = normal.x, .y = normal.y }, .approach_speed = approach_speed }) catch
        log.warn("a contact was dropped: no memory to record it", .{});
}

/// Reports an impact for a contact that just began when the two bodies were closing along its normal, before the
/// step, faster than the world's hit threshold.
fn pushImpact(s: *State, a: b2.b2ShapeId, b: b2.b2ShapeId, normal: b2.b2Vec2) void {
    if (!b2.b2Shape_IsValid(a) or !b2.b2Shape_IsValid(b)) return;
    const body_a = bodyIdOf(a);
    const body_b = bodyIdOf(b);
    const va = s.bodies.?[body_a.bits - 1].velocity;
    const vb = s.bodies.?[body_b.bits - 1].velocity;
    const approach = (va.x - vb.x) * normal.x + (va.y - vb.y) * normal.y;
    if (approach <= b2.b2World_GetHitEventThreshold(s.world)) return;
    pushContact(s, abi_physics.c.KE_CONTACT_KIND_2D_IMPACT, a, b, normal, approach);
}

fn bodyIdOf(shape: b2.b2ShapeId) abi_physics_shapes.c.ke_body_2d {
    const user = b2.b2Body_GetUserData(b2.b2Shape_GetBody(shape));
    return .{ .bits = @intCast(@intFromPtr(user)) };
}

/// Slot `contacts`: the last step's contacts, as many as fit; when `capacity` is short nothing is
/// written and `out_count` holds the number needed.
fn contacts(self_in: ?*abi_physics.c.ke_physics_2d, out_events: ?[*]abi_physics.c.ke_contact_event_2d, capacity: u32, out_count: ?*u32) callconv(.c) abi_result.c.ke_result {
    const out = out_count orelse return R.code(error.InvalidArgument);
    out.* = 0;
    const self = self_in orelse return R.code(error.InvalidArgument);
    if (self.handle == null) return R.code(error.InvalidArgument);
    const s = stateOf(self);
    const needed: u32 = @intCast(s.contacts.items.len);
    out.* = needed;
    if (needed > capacity) return R.code(error.OutOfMemory);
    if (needed > 0) @memcpy(out_events.?[0..needed], s.contacts.items);
    return R.ok;
}

/// Grows the body table before the body is created, so a failed table allocation leaves nothing
/// created. If Box2D refuses the body, the grown table is kept and the count does not change. On
/// success the id written is the new count. Fails with invalid argument for a null vtable, handle
/// or out-parameter and out of memory for a failed table growth or a refused body.
fn createBody(
    self_in: ?*abi_physics.c.ke_physics_2d,
    body_type: abi_physics_shapes.c.ke_body_type_2d,
    position: abi_math.c.ke_vec2,
    out_body: ?*abi_physics_shapes.c.ke_body_2d,
) callconv(.c) abi_result.c.ke_result {
    const out = out_body orelse return R.code(error.InvalidArgument);
    out.* = abi_physics_shapes.c.ke_body_2d{ .bits = 0 };
    const self = self_in orelse return R.code(error.InvalidArgument);
    if (self.handle == null) return R.code(error.InvalidArgument);
    const s = stateOf(self);

    if (s.body_count == s.body_capacity) {
        const cap = if (s.body_capacity != 0) s.body_capacity * 2 else initial_body_capacity;
        const buf = heap.gpa.alloc(Entry, cap) catch return R.code(error.OutOfMemory);
        if (s.bodies) |old| {
            @memcpy(buf[0..s.body_count], old[0..s.body_count]);
            heap.gpa.free(old[0..s.body_capacity]);
        }
        s.bodies = buf.ptr;
        s.body_capacity = cap;
    }

    var def = b2.b2DefaultBodyDef();
    def.type = switch (body_type) {
        abi_physics_shapes.c.KE_BODY_TYPE_2D_STATIC => b2.b2_staticBody,
        abi_physics_shapes.c.KE_BODY_TYPE_2D_KINEMATIC => b2.b2_kinematicBody,
        else => b2.b2_dynamicBody,
    };
    def.position = .{ .x = position.x, .y = position.y };
    def.userData = @ptrFromInt(s.body_count + 1);

    const body = b2.b2CreateBody(s.world, &def);
    if (!b2.b2Body_IsValid(body)) {
        log.warn("Box2D refused a body", .{});
        return R.code(error.OutOfMemory);
    }

    s.bodies.?[s.body_count] = .{ .body = body, .live = true };
    s.body_count += 1;
    out.* = .{ .bits = @intCast(s.body_count) };
    return R.ok;
}

/// Destroys the Box2D body together with its fixtures and marks its entry dead; an id that does
/// not resolve does nothing.
fn destroyBody(self_in: ?*abi_physics.c.ke_physics_2d, id: abi_physics_shapes.c.ke_body_2d) callconv(.c) void {
    const self = self_in orelse return;
    if (self.handle == null) return;
    const s = stateOf(self);
    const body = lookup(s, id) orelse return;
    b2.b2DestroyBody(body);
    s.bodies.?[id.bits - 1].live = false;
}

/// The shape definition of one shape of a set: its surface and mass, the filter's layer and mask as the
/// shape's category and mask bits, and whether its contacts are reported.
fn makeShapeDef(shape: abi_physics_shapes.c.ke_shape_desc_2d, filter: abi_physics_shapes.c.ke_collision_filter_2d, contact_events: bool) b2.b2ShapeDef {
    var def = b2.b2DefaultShapeDef();
    def.density = shape.density;
    def.material.friction = shape.friction;
    def.material.restitution = shape.bounciness;
    def.filter.categoryBits = filter.layer;
    def.filter.maskBits = filter.mask;
    def.enableContactEvents = contact_events;
    return def;
}

fn setOf(s: *State, id: abi_physics_shapes.c.ke_shape_set_2d) ?*Set {
    if (id.bits == 0 or id.bits > s.sets.items.len) return null;
    const set = &s.sets.items[id.bits - 1];
    return if (set.live) set else null;
}

fn validShape(shape: abi_physics_shapes.c.ke_shape_desc_2d) bool {
    const size_ok = switch (shape.kind) {
        abi_physics_shapes.c.KE_SHAPE_KIND_2D_BOX => shape.half_extents.x > 0.0 and shape.half_extents.y > 0.0 and std.math.isFinite(shape.half_extents.x) and std.math.isFinite(shape.half_extents.y),
        abi_physics_shapes.c.KE_SHAPE_KIND_2D_CIRCLE => shape.radius > 0.0 and std.math.isFinite(shape.radius),
        else => false,
    };
    return size_ok and std.math.isFinite(shape.offset.x) and std.math.isFinite(shape.offset.y) and std.math.isFinite(shape.angle);
}

/// The position of the set holding `name`.
fn setNamed(s: *State, name: []const u8) ?usize {
    for (s.sets.items, 0..) |set, i| {
        if (std.mem.eql(u8, set.name orelse continue, name)) return i;
    }
    return null;
}

/// Slot `create` of the shape sets: copies the shapes and the name into a new set, which the name keeps alive.
fn createShapeSet(self: ?*abi_shape_sets.c.ke_shape_sets_2d, name_in: ?[*:0]const u8, shapes: ?[*]const abi_physics_shapes.c.ke_shape_desc_2d, count: u32) callconv(.c) abi_result.c.ke_result {
    const s = stateOfSets(self) orelse return R.code(error.InvalidArgument);
    const name = std.mem.span(name_in orelse return R.code(error.InvalidArgument));
    const list = shapes orelse return R.code(error.InvalidArgument);
    if (count == 0) return R.code(error.InvalidArgument);
    for (list[0..count]) |shape| if (!validShape(shape)) {
        log.warn("the shape set {s} was refused: a shape has no usable size", .{name});
        return R.code(error.InvalidArgument);
    };
    if (setNamed(s, name) != null) {
        log.warn("a shape set is already named {s}", .{name});
        return R.code(error.AlreadyExists);
    }
    addSet(s, name, list[0..count]) catch |err| return R.code(err);
    return R.ok;
}

fn addSet(s: *State, name: []const u8, shapes: []const abi_physics_shapes.c.ke_shape_desc_2d) R.Error!void {
    const owned_name = heap.gpa.dupeZ(u8, name) catch return error.OutOfMemory;
    errdefer heap.gpa.free(owned_name);
    const owned_shapes = heap.gpa.dupe(abi_physics_shapes.c.ke_shape_desc_2d, shapes) catch return error.OutOfMemory;
    errdefer heap.gpa.free(owned_shapes);
    s.sets.append(heap.gpa, .{ .name = owned_name, .shapes = owned_shapes, .references = 1, .live = true }) catch return error.OutOfMemory;
}

/// Slot `remove` of the shape sets: frees the name and gives up the reference it held.
fn removeShapeSet(self: ?*abi_shape_sets.c.ke_shape_sets_2d, name_in: ?[*:0]const u8) callconv(.c) abi_result.c.ke_result {
    const s = stateOfSets(self) orelse return R.code(error.InvalidArgument);
    const name = std.mem.span(name_in orelse return R.code(error.InvalidArgument));
    const set = &s.sets.items[
        setNamed(s, name) orelse {
            log.warn("no shape set is named {s}", .{name});
            return R.code(error.NotFound);
        }
    ];
    heap.gpa.free(set.name.?);
    set.name = null;
    giveUp(set);
    return R.ok;
}

/// Slot `find_shape_set`.
fn findShapeSet(self_in: ?*abi_physics.c.ke_physics_2d, name_in: ?[*:0]const u8, out_set: ?*abi_physics_shapes.c.ke_shape_set_2d) callconv(.c) abi_result.c.ke_result {
    const out = out_set orelse return R.code(error.InvalidArgument);
    out.* = abi_physics_shapes.c.KE_SHAPE_SET_2D_INVALID;
    const self = self_in orelse return R.code(error.InvalidArgument);
    if (self.handle == null) return R.code(error.InvalidArgument);
    const name = name_in orelse return R.code(error.InvalidArgument);
    const at = setNamed(stateOf(self), std.mem.span(name)) orelse return R.code(error.NotFound);
    out.* = .{ .bits = @intCast(at + 1) };
    return R.ok;
}

/// Slot `retain_shape_set`.
fn retainShapeSet(self_in: ?*abi_physics.c.ke_physics_2d, id: abi_physics_shapes.c.ke_shape_set_2d) callconv(.c) abi_result.c.ke_result {
    const self = self_in orelse return R.code(error.InvalidArgument);
    if (self.handle == null) return R.code(error.InvalidArgument);
    const set = setOf(stateOf(self), id) orelse return R.code(error.NotFound);
    set.references += 1;
    return R.ok;
}

/// Slot `release_shape_set`. The reference the name holds is not the caller's to give up.
fn releaseShapeSet(self_in: ?*abi_physics.c.ke_physics_2d, id: abi_physics_shapes.c.ke_shape_set_2d) callconv(.c) abi_result.c.ke_result {
    const self = self_in orelse return R.code(error.InvalidArgument);
    if (self.handle == null) return R.code(error.InvalidArgument);
    const set = setOf(stateOf(self), id) orelse return R.code(error.NotFound);
    if (set.name != null and set.references == 1) return R.code(error.NotFound);
    giveUp(set);
    return R.ok;
}

fn giveUp(set: *Set) void {
    set.references -= 1;
    if (set.references == 0) freeSet(set);
}

fn freeSet(set: *Set) void {
    if (set.name) |name| heap.gpa.free(name);
    heap.gpa.free(set.shapes);
    set.live = false;
}

/// Slot `add_shape_set`: one Box2D shape per shape of the set, at its own offset and angle.
fn addShapeSet(self_in: ?*abi_physics.c.ke_physics_2d, id: abi_physics_shapes.c.ke_body_2d, set_id: abi_physics_shapes.c.ke_shape_set_2d, filter: abi_physics_shapes.c.ke_collision_filter_2d, contact_events: bool) callconv(.c) abi_result.c.ke_result {
    const self = self_in orelse return R.code(error.InvalidArgument);
    if (self.handle == null) return R.code(error.InvalidArgument);
    const s = stateOf(self);
    const body = lookup(s, id) orelse return R.code(error.NotFound);
    const set = setOf(s, set_id) orelse return R.code(error.NotFound);

    for (set.shapes) |shape| {
        const def = makeShapeDef(shape, filter, contact_events);
        const center: b2.b2Vec2 = .{ .x = shape.offset.x, .y = shape.offset.y };
        switch (shape.kind) {
            abi_physics_shapes.c.KE_SHAPE_KIND_2D_CIRCLE => {
                const circle = b2.b2Circle{ .center = center, .radius = shape.radius };
                _ = b2.b2CreateCircleShape(body, &def, &circle);
            },
            else => {
                const box = b2.b2MakeOffsetBox(shape.half_extents.x, shape.half_extents.y, center, makeRot(shape.angle));
                _ = b2.b2CreatePolygonShape(body, &def, &box);
            },
        }
    }
    return R.ok;
}

/// Slot `set_body_damping`; an id that does not resolve does nothing.
fn setBodyDamping(self_in: ?*abi_physics.c.ke_physics_2d, id: abi_physics_shapes.c.ke_body_2d, linear: f32, angular: f32) callconv(.c) void {
    const self = self_in orelse return;
    if (self.handle == null) return;
    const body = lookup(stateOf(self), id) orelse return;
    b2.b2Body_SetLinearDamping(body, linear);
    b2.b2Body_SetAngularDamping(body, angular);
}

/// Slot `set_body_continuous`; an id that does not resolve does nothing.
fn setBodyContinuous(self_in: ?*abi_physics.c.ke_physics_2d, id: abi_physics_shapes.c.ke_body_2d, continuous: bool) callconv(.c) void {
    const self = self_in orelse return;
    if (self.handle == null) return;
    const body = lookup(stateOf(self), id) orelse return;
    b2.b2Body_SetBullet(body, continuous);
}

/// The output is zeroed first, so a body that does not resolve reads as an all-zero state.
fn getBodyState(self_in: ?*abi_physics.c.ke_physics_2d, id: abi_physics_shapes.c.ke_body_2d, out_in: ?*abi_physics.c.ke_body_state_2d) callconv(.c) void {
    const out = out_in orelse return;
    out.* = std.mem.zeroes(abi_physics.c.ke_body_state_2d);

    const self = self_in orelse return;
    if (self.handle == null) return;
    const body = lookup(stateOf(self), id) orelse return;

    const p = b2.b2Body_GetPosition(body);
    const v = b2.b2Body_GetLinearVelocity(body);
    out.x = p.x;
    out.y = p.y;
    out.angle = rotAngle(b2.b2Body_GetRotation(body));
    out.velocity_x = v.x;
    out.velocity_y = v.y;
    out.angular_velocity = b2.b2Body_GetAngularVelocity(body);
}

/// Teleports the body to the position and angle, in radians, keeping its velocity.
fn setBodyPosition(self_in: ?*abi_physics.c.ke_physics_2d, id: abi_physics_shapes.c.ke_body_2d, position: abi_math.c.ke_vec2, angle: f32) callconv(.c) void {
    const self = self_in orelse return;
    if (self.handle == null) return;
    const body = lookup(stateOf(self), id) orelse return;
    b2.b2Body_SetTransform(body, .{ .x = position.x, .y = position.y }, makeRot(angle));
}

/// Overwrites the body's linear velocity; an id that does not resolve does nothing.
fn setBodyVelocity(self_in: ?*abi_physics.c.ke_physics_2d, id: abi_physics_shapes.c.ke_body_2d, velocity: abi_math.c.ke_vec2) callconv(.c) void {
    const self = self_in orelse return;
    if (self.handle == null) return;
    const body = lookup(stateOf(self), id) orelse return;
    b2.b2Body_SetLinearVelocity(body, .{ .x = velocity.x, .y = velocity.y });
}

/// Applies the impulse to the body's centre and wakes it; an id that does not resolve does
/// nothing.
fn applyImpulse(self_in: ?*abi_physics.c.ke_physics_2d, id: abi_physics_shapes.c.ke_body_2d, impulse: abi_math.c.ke_vec2) callconv(.c) void {
    const self = self_in orelse return;
    if (self.handle == null) return;
    const body = lookup(stateOf(self), id) orelse return;
    b2.b2Body_ApplyLinearImpulseToCenter(body, .{ .x = impulse.x, .y = impulse.y }, true);
}

/// Locks or unlocks the body's rotation; an id that does not resolve does nothing.
fn setBodyFixedRotation(self_in: ?*abi_physics.c.ke_physics_2d, id: abi_physics_shapes.c.ke_body_2d, fixed: bool) callconv(.c) void {
    const self = self_in orelse return;
    if (self.handle == null) return;
    const body = lookup(stateOf(self), id) orelse return;
    b2.b2Body_SetFixedRotation(body, fixed);
}

/// Scales the gravity that acts on the body; an id that does not resolve does nothing.
fn setBodyGravityScale(self_in: ?*abi_physics.c.ke_physics_2d, id: abi_physics_shapes.c.ke_body_2d, scale: f32) callconv(.c) void {
    const self = self_in orelse return;
    if (self.handle == null) return;
    const body = lookup(stateOf(self), id) orelse return;
    b2.b2Body_SetGravityScale(body, scale);
}

const Draw = struct {
    sink: *abi_physics.c.ke_physics_2d_debug_sink,
};

fn colorOf(hex: b2.b2HexColor) abi_math.c.ke_vec4 {
    const bits: u32 = @intCast(hex);
    return .{
        .x = @as(f32, @floatFromInt((bits >> 16) & 0xff)) / 255.0,
        .y = @as(f32, @floatFromInt((bits >> 8) & 0xff)) / 255.0,
        .z = @as(f32, @floatFromInt(bits & 0xff)) / 255.0,
        .w = 1.0,
    };
}

fn vec2Of(v: b2.b2Vec2) abi_math.c.ke_vec2 {
    return .{ .x = v.x, .y = v.y };
}

fn drawOf(context: ?*anyopaque) *abi_physics.c.ke_physics_2d_debug_sink {
    const d: *Draw = @ptrCast(@alignCast(context.?));
    return d.sink;
}

fn drawPolygon(vertices: [*c]const b2.b2Vec2, count: c_int, color: b2.b2HexColor, context: ?*anyopaque) callconv(.c) void {
    const sink = drawOf(context);
    var points: [b2.B2_MAX_POLYGON_VERTICES]abi_math.c.ke_vec2 = undefined;
    const n: usize = @min(@as(usize, @intCast(count)), points.len);
    for (0..n) |i| points[i] = vec2Of(vertices[i]);
    sink.polygon.?(sink, &points, @intCast(n), colorOf(color));
}

fn drawSolidPolygon(transform: b2.b2Transform, vertices: [*c]const b2.b2Vec2, count: c_int, _: f32, color: b2.b2HexColor, context: ?*anyopaque) callconv(.c) void {
    const sink = drawOf(context);
    var points: [b2.B2_MAX_POLYGON_VERTICES]abi_math.c.ke_vec2 = undefined;
    const n: usize = @min(@as(usize, @intCast(count)), points.len);
    for (0..n) |i| points[i] = vec2Of(b2.b2TransformPoint(transform, vertices[i]));
    sink.polygon.?(sink, &points, @intCast(n), colorOf(color));
}

fn drawCircle(center: b2.b2Vec2, radius: f32, color: b2.b2HexColor, context: ?*anyopaque) callconv(.c) void {
    const sink = drawOf(context);
    sink.circle.?(sink, vec2Of(center), radius, 0.0, colorOf(color));
}

fn drawSolidCircle(transform: b2.b2Transform, radius: f32, color: b2.b2HexColor, context: ?*anyopaque) callconv(.c) void {
    const sink = drawOf(context);
    sink.circle.?(sink, vec2Of(transform.p), radius, std.math.atan2(transform.q.s, transform.q.c), colorOf(color));
}

fn drawSolidCapsule(p1: b2.b2Vec2, p2: b2.b2Vec2, radius: f32, color: b2.b2HexColor, context: ?*anyopaque) callconv(.c) void {
    const sink = drawOf(context);
    const c = colorOf(color);
    const axis = b2.b2Normalize(b2.b2Sub(p2, p1));
    const side = b2.b2Vec2{ .x = -axis.y * radius, .y = axis.x * radius };
    sink.circle.?(sink, vec2Of(p1), radius, 0.0, c);
    sink.circle.?(sink, vec2Of(p2), radius, 0.0, c);
    sink.segment.?(sink, vec2Of(b2.b2Add(p1, side)), vec2Of(b2.b2Add(p2, side)), c);
    sink.segment.?(sink, vec2Of(b2.b2Sub(p1, side)), vec2Of(b2.b2Sub(p2, side)), c);
}

fn drawSegment(p1: b2.b2Vec2, p2: b2.b2Vec2, color: b2.b2HexColor, context: ?*anyopaque) callconv(.c) void {
    const sink = drawOf(context);
    sink.segment.?(sink, vec2Of(p1), vec2Of(p2), colorOf(color));
}

fn drawPoint(p: b2.b2Vec2, size: f32, color: b2.b2HexColor, context: ?*anyopaque) callconv(.c) void {
    const sink = drawOf(context);
    sink.point.?(sink, vec2Of(p), size, colorOf(color));
}

/// Hands the shapes and the contact points of the world to the sink during the call.
fn debugDraw(self_in: ?*abi_physics.c.ke_physics_2d, sink_in: ?*abi_physics.c.ke_physics_2d_debug_sink) callconv(.c) abi_result.c.ke_result {
    const self = self_in orelse return R.code(error.InvalidArgument);
    const sink = sink_in orelse {
        log.warn("debug_draw was given no sink", .{});
        return R.code(error.InvalidArgument);
    };
    if (self.handle == null) return R.code(error.InvalidArgument);
    var draw = Draw{ .sink = sink };
    var d = b2.b2DefaultDebugDraw();
    d.DrawPolygonFcn = drawPolygon;
    d.DrawSolidPolygonFcn = drawSolidPolygon;
    d.DrawCircleFcn = drawCircle;
    d.DrawSolidCircleFcn = drawSolidCircle;
    d.DrawSolidCapsuleFcn = drawSolidCapsule;
    d.DrawSegmentFcn = drawSegment;
    d.DrawPointFcn = drawPoint;
    d.DrawTransformFcn = null;
    d.DrawStringFcn = null;
    d.drawShapes = true;
    d.drawContacts = true;
    d.context = &draw;
    b2.b2World_Draw(stateOf(self).world, &d);
    return R.ok;
}

fn makeRot(radians: f32) b2.b2Rot {
    return .{ .c = @cos(radians), .s = @sin(radians) };
}

/// The result is in the range that the standard arctangent returns, so an angle set outside that
/// range reads back as an equivalent angle inside it.
fn rotAngle(q: b2.b2Rot) f32 {
    return std.math.atan2(q.s, q.c);
}

/// Tears down the world, then the body table, then the state, in that order.
fn destroy(self_in: ?*abi_physics.c.ke_physics_2d) callconv(.c) void {
    const self = self_in orelse return;
    if (self.handle == null) return;
    const s = stateOf(self);
    b2.b2DestroyWorld(s.world);
    if (s.bodies) |b| heap.gpa.free(b[0..s.body_capacity]);
    for (s.sets.items) |*set| if (set.live) freeSet(set);
    s.sets.deinit(heap.gpa);
    s.contacts.deinit(heap.gpa);
    heap.gpa.destroy(s);
}

/// Writes the world's handle, or a zeroed one on failure, created with its settings read once,
/// its solver's tasks run on `job_system` with one Box2D worker per worker slot; a gravity that is
/// not finite fails with invalid argument. A failure after the state exists frees the state first.
/// On success the handle's destroy slot releases the world and everything the state owns.
export fn ke_physics_2d_box2d_create(
    job_system: ?*abi_job.c.ke_job_system,
    settings: ?*abi_settings.c.ke_settings,
    out_world: ?*abi_physics.c.ke_physics_2d_handle,
) callconv(.c) abi_result.c.ke_result {
    const out = out_world orelse return R.code(error.InvalidArgument);
    out.* = std.mem.zeroes(abi_physics.c.ke_physics_2d_handle);
    const jobs = job_system orelse {
        log.warn("creating the physics world failed: no job system", .{});
        return R.code(error.InvalidArgument);
    };
    const given = settings_schema.read(Config, settings orelse {
        log.warn("creating the physics world failed: no settings", .{});
        return R.code(error.InvalidArgument);
    }) catch |err| return R.code(err);
    out.* = create(jobs, &given) catch |err| {
        log.warn("creating the physics world failed: {t}", .{err});
        return R.code(err);
    };
    log.info("world initialized", .{});
    return R.ok;
}

/// One Box2D task handed to the job system: Box2D's callback and context, and the completion of the
/// ranges, waited on and freed by `finishTask`.
const Task = struct {
    callback: *const b2.b2TaskCallback,
    context: ?*anyopaque,
    done: ?*abi_completion.c.ke_completion = null,
};

fn runRange(data: ?*anyopaque, start: u32, end: u32, worker: u32) callconv(.c) abi_result.c.ke_result {
    const task: *Task = @ptrCast(@alignCast(data.?));
    task.callback(@intCast(start), @intCast(end), worker, task.context);
    return R.ok;
}

/// Box2D's `enqueueTask`: runs the task's ranges as a parallel_for of the job system, or inline when
/// it cannot be started, in which case Box2D gets no task to finish.
fn enqueueTask(callback: ?*const b2.b2TaskCallback, item_count: c_int, min_range: c_int, task_context: ?*anyopaque, user_context: ?*anyopaque) callconv(.c) ?*anyopaque {
    const s: *State = @ptrCast(@alignCast(user_context.?));
    const task = heap.gpa.create(Task) catch {
        callback.?(0, item_count, 0, task_context);
        return null;
    };
    task.* = .{ .callback = callback.?, .context = task_context };
    R.check(s.jobs.parallel_for.?(s.jobs, "box2d", &runRange, null, task, @intCast(item_count), @intCast(min_range), null, 0, &task.done)) catch {
        heap.gpa.destroy(task);
        callback.?(0, item_count, 0, task_context);
        return null;
    };
    return task;
}

/// Box2D's `finishTask`: waits on the task's ranges and frees it.
fn finishTask(user_task: ?*anyopaque, _: ?*anyopaque) callconv(.c) void {
    const task: *Task = @ptrCast(@alignCast(user_task orelse return));
    const done = task.done.?;
    _ = done.wait.?(done);
    done.release.?(done);
    heap.gpa.destroy(task);
}

fn create(jobs: *abi_job.c.ke_job_system, params: *const Config) R.Error!abi_physics.c.ke_physics_2d_handle {
    if (!std.math.isFinite(params.gravity_x) or !std.math.isFinite(params.gravity_y)) return error.InvalidArgument;
    const s = heap.gpa.create(State) catch return error.OutOfMemory;
    errdefer heap.gpa.destroy(s);
    s.* = .{
        .api = std.mem.zeroes(abi_physics.c.ke_physics_2d),
        .shape_sets = .{ .create = createShapeSet, .remove = removeShapeSet },
        .jobs = jobs,
        .world = undefined,
        .bodies = null,
        .body_count = 0,
        .body_capacity = 0,
        .sets = .empty,
        .contacts = .empty,
    };

    var world_def = b2.b2DefaultWorldDef();
    world_def.gravity = .{ .x = params.gravity_x, .y = params.gravity_y };
    world_def.workerCount = @intCast(jobs.worker_slots.?(jobs));
    world_def.enqueueTask = &enqueueTask;
    world_def.finishTask = &finishTask;
    world_def.userTaskContext = s;
    s.world = b2.b2CreateWorld(&world_def);
    if (!b2.b2World_IsValid(s.world)) return error.General;

    s.api.handle = s;
    s.shape_sets.handle = s;
    s.api.set_gravity = setGravity;
    s.api.step = step;
    s.api.create_body = createBody;
    s.api.destroy_body = destroyBody;
    s.api.find_shape_set = findShapeSet;
    s.api.retain_shape_set = retainShapeSet;
    s.api.release_shape_set = releaseShapeSet;
    s.api.add_shape_set = addShapeSet;
    s.api.set_body_damping = setBodyDamping;
    s.api.set_body_continuous = setBodyContinuous;
    s.api.contacts = contacts;
    s.api.get_body_state = getBodyState;
    s.api.set_body_position = setBodyPosition;
    s.api.set_body_velocity = setBodyVelocity;
    s.api.apply_impulse = applyImpulse;
    s.api.set_body_fixed_rotation = setBodyFixedRotation;
    s.api.set_body_gravity_scale = setBodyGravityScale;
    s.api.debug_draw = debugDraw;

    return .{ .ref = &s.api, .destroy = destroy };
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_physics_2d_box2d_create, .{ .name = "physics_2d_box2d", .slots = &.{"job_system"}, .also = &.{"ke_shape_sets_2d"}, .provided = provided, .set_log = @ptrCast(&@import("log").Destination("ke_physics_2d_box2d").setLogCallback) }),
};

/// The library's parts.
export fn ke_physics_2d_box2d_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

const testing = std.testing;
const zsub = @import("zsub");

const Done = struct {
    api: abi_completion.c.ke_completion,

    fn poll(_: ?*abi_completion.c.ke_completion, out: ?*abi_result.c.ke_result) callconv(.c) bool {
        if (out) |o| o.* = R.ok;
        return true;
    }

    fn wait(_: ?*abi_completion.c.ke_completion) callconv(.c) abi_result.c.ke_result {
        return R.ok;
    }

    fn release(c_in: ?*abi_completion.c.ke_completion) callconv(.c) void {
        heap.gpa.destroy(@as(*Done, @ptrCast(@alignCast(c_in.?.handle))));
    }
};

fn inlineRanges(args: zsub.For(abi_job.c.ke_job_system).Args(.parallel_for)) abi_result.c.ke_result {
    const half = args[5] / 2;
    _ = args[2].?(args[4], 0, half, 0);
    _ = args[2].?(args[4], half, args[5], 1);
    const done = heap.gpa.create(Done) catch return R.code(error.OutOfMemory);
    done.* = .{ .api = .{ .handle = done, .poll = &Done.poll, .wait = &Done.wait, .release = &Done.release } };
    args[9].?.* = &done.api;
    return R.ok;
}

var test_jobs: zsub.For(abi_job.c.ke_job_system) = undefined;
var test_jobs_ready = false;

fn jobsForTests() !*abi_job.c.ke_job_system {
    if (!test_jobs_ready) {
        try test_jobs.init();
        _ = test_jobs.when(.parallel_for).does(&inlineRanges);
        _ = test_jobs.when(.worker_slots).returns(2);
        test_jobs_ready = true;
    }
    return test_jobs.api();
}

fn makeWorld(gravity_x: f32, gravity_y: f32) abi_physics.c.ke_physics_2d_handle {
    var h: abi_physics.c.ke_physics_2d_handle = undefined;
    const jobs = jobsForTests() catch return std.mem.zeroes(abi_physics.c.ke_physics_2d_handle);
    var settings = settings_schema.Fixed.init(&.{ .{ .key = "gravity_x", .value = .{ .double = gravity_x } }, .{ .key = "gravity_y", .value = .{ .double = gravity_y } } });
    R.check(ke_physics_2d_box2d_create(jobs, &settings.api, &h)) catch return std.mem.zeroes(abi_physics.c.ke_physics_2d_handle);
    return h;
}

test "null settings or a null job system are refused" {
    var no_settings = settings_schema.Fixed.init(&.{});
    var h: abi_physics.c.ke_physics_2d_handle = undefined;
    try testing.expectEqual(R.code(error.InvalidArgument), ke_physics_2d_box2d_create(try jobsForTests(), null, &h));
    try testing.expectEqual(R.code(error.InvalidArgument), ke_physics_2d_box2d_create(null, &no_settings.api, &h));
}

const everything = abi_physics_shapes.c.ke_collision_filter_2d{ .layer = 1, .mask = 0xFFFFFFFF };

var set_counter: u32 = 0;

fn boxShape(h: abi_physics.c.ke_physics_2d_handle, body: abi_physics_shapes.c.ke_body_2d, half_x: f32, half_y: f32, density: f32, friction: f32, bounciness: f32, filter: ?*const abi_physics_shapes.c.ke_collision_filter_2d) !void {
    const shape = abi_physics_shapes.c.ke_shape_desc_2d{ .kind = abi_physics_shapes.c.KE_SHAPE_KIND_2D_BOX, .half_extents = .{ .x = half_x, .y = half_y }, .radius = 0.0, .offset = .{ .x = 0.0, .y = 0.0 }, .angle = 0.0, .friction = friction, .bounciness = bounciness, .density = density };
    try attach(h, body, shape, filter, false);
}

fn circleShape(h: abi_physics.c.ke_physics_2d_handle, body: abi_physics_shapes.c.ke_body_2d, radius: f32, density: f32, friction: f32, bounciness: f32) !void {
    const shape = abi_physics_shapes.c.ke_shape_desc_2d{ .kind = abi_physics_shapes.c.KE_SHAPE_KIND_2D_CIRCLE, .half_extents = .{ .x = 0.0, .y = 0.0 }, .radius = radius, .offset = .{ .x = 0.0, .y = 0.0 }, .angle = 0.0, .friction = friction, .bounciness = bounciness, .density = density };
    try attach(h, body, shape, null, false);
}

fn setsOf(h: abi_physics.c.ke_physics_2d_handle) *abi_shape_sets.c.ke_shape_sets_2d {
    return @ptrCast(@alignCast(provided(h.ref, 1).?));
}

fn createSet(h: abi_physics.c.ke_physics_2d_handle, name: ?[*:0]const u8, shape: *const abi_physics_shapes.c.ke_shape_desc_2d, count: u32) abi_result.c.ke_result {
    const sets = setsOf(h);
    return sets.create.?(sets, name, @ptrCast(shape), count);
}

fn removeSet(h: abi_physics.c.ke_physics_2d_handle, name: [*:0]const u8) abi_result.c.ke_result {
    const sets = setsOf(h);
    return sets.remove.?(sets, name);
}

fn attach(h: abi_physics.c.ke_physics_2d_handle, body: abi_physics_shapes.c.ke_body_2d, shape: abi_physics_shapes.c.ke_shape_desc_2d, filter: ?*const abi_physics_shapes.c.ke_collision_filter_2d, contact_events: bool) !void {
    var name_buffer: [32]u8 = undefined;
    set_counter += 1;
    const name = try std.fmt.bufPrintZ(&name_buffer, "shape_{d}", .{set_counter});
    var set: abi_physics_shapes.c.ke_shape_set_2d = undefined;
    try R.check(createSet(h, name.ptr, &shape, 1));
    try R.check(h.ref.?.find_shape_set.?(h.ref, name.ptr, &set));
    try R.check(h.ref.?.add_shape_set.?(h.ref, body, set, if (filter) |f| f.* else everything, contact_events));
    try R.check(removeSet(h, name.ptr));
}

fn newBody(h: abi_physics.c.ke_physics_2d_handle, body_type: abi_physics_shapes.c.ke_body_type_2d, x: f32, y: f32) !abi_physics_shapes.c.ke_body_2d {
    var body: abi_physics_shapes.c.ke_body_2d = undefined;
    try R.check(h.ref.?.create_body.?(h.ref, body_type, .{ .x = x, .y = y }, &body));
    return body;
}

test "creating a world yields a usable vtable" {
    const h = makeWorld(0.0, -9.81);
    defer h.destroy.?(h.ref);

    try testing.expect(h.ref != null);
    try testing.expect(h.destroy != null);
}

test "setting gravity on a fresh world is accepted" {
    const h = makeWorld(0.0, -9.81);
    defer h.destroy.?(h.ref);

    h.ref.?.set_gravity.?(h.ref, .{ .x = 0.0, .y = -10.0 });
}

test "stepping an empty world is accepted" {
    const h = makeWorld(0.0, -9.81);
    defer h.destroy.?(h.ref);

    h.ref.?.step.?(h.ref, 0.016);
}

test "creating a body returns a handle that is not the invalid sentinel" {
    const h = makeWorld(0.0, -9.81);
    defer h.destroy.?(h.ref);

    const body = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    try testing.expect(body.bits != 0);
}

test "a box fixture attaches to an existing body" {
    const h = makeWorld(0.0, -9.81);
    defer h.destroy.?(h.ref);

    const body = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    try boxShape(h, body, 1.0, 1.0, 1.0, 0.3, 0.1, null);
}

test "a circle fixture attaches to an existing body" {
    const h = makeWorld(0.0, -9.81);
    defer h.destroy.?(h.ref);

    const body = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    try circleShape(h, body, 1.0, 1.0, 0.3, 0.1);
}

test "a body reports the position it was created at" {
    const h = makeWorld(0.0, -9.81);
    defer h.destroy.?(h.ref);

    const body = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 10.0, 20.0);

    var state = std.mem.zeroes(abi_physics.c.ke_body_state_2d);
    h.ref.?.get_body_state.?(h.ref, body, &state);

    try testing.expectApproxEqAbs(@as(f32, 10.0), state.x, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 20.0), state.y, 1e-5);
}

test "setting a body position moves it and sets its angle" {
    const h = makeWorld(0.0, -9.81);
    defer h.destroy.?(h.ref);

    const body = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    h.ref.?.set_body_position.?(h.ref, body, .{ .x = 5.0, .y = 5.0 }, 0.78);

    var state = std.mem.zeroes(abi_physics.c.ke_body_state_2d);
    h.ref.?.get_body_state.?(h.ref, body, &state);

    try testing.expectApproxEqAbs(@as(f32, 5.0), state.x, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 5.0), state.y, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.78), state.angle, 1e-5);
}

test "setting a body velocity is readable back before any step" {
    const h = makeWorld(0.0, -9.81);
    defer h.destroy.?(h.ref);

    const body = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    h.ref.?.set_body_velocity.?(h.ref, body, .{ .x = 1.0, .y = 2.0 });

    var state = std.mem.zeroes(abi_physics.c.ke_body_state_2d);
    h.ref.?.get_body_state.?(h.ref, body, &state);

    try testing.expectApproxEqAbs(@as(f32, 1.0), state.velocity_x, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 2.0), state.velocity_y, 1e-5);
}

test "an impulse pushes a body along both axes it was applied on" {
    const h = makeWorld(0.0, -9.81);
    defer h.destroy.?(h.ref);

    const body = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    try boxShape(h, body, 1.0, 1.0, 1.0, 0.3, 0.1, null);
    h.ref.?.apply_impulse.?(h.ref, body, .{ .x = 10.0, .y = 10.0 });

    h.ref.?.step.?(h.ref, 0.016);

    var state = std.mem.zeroes(abi_physics.c.ke_body_state_2d);
    h.ref.?.get_body_state.?(h.ref, body, &state);

    try testing.expect(state.velocity_x > 0.0);
    try testing.expect(state.velocity_y > 0.0);
}

test "destroying a body retires its handle" {
    const h = makeWorld(0.0, -9.81);
    defer h.destroy.?(h.ref);

    const body = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    h.ref.?.destroy_body.?(h.ref, body);

    var state = abi_physics.c.ke_body_state_2d{
        .x = 42.0,
        .y = 42.0,
        .angle = 42.0,
        .velocity_x = 42.0,
        .velocity_y = 42.0,
        .angular_velocity = 42.0,
    };
    h.ref.?.get_body_state.?(h.ref, body, &state);

    try testing.expectApproxEqAbs(@as(f32, 0.0), state.x, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.0), state.y, 1e-5);
}

test "a rotation locked box never picks up spin when it bounces off a wall" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);

    const wall = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_STATIC, 2.0, 0.0);
    try testing.expect(wall.bits != 0);
    try boxShape(h, wall, 0.25, 4.0, 1.0, 0.0, 1.0, null);

    const ball = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    try testing.expect(ball.bits != 0);
    try boxShape(h, ball, 0.18, 0.18, 1.0, 0.0, 1.0, null);
    h.ref.?.set_body_fixed_rotation.?(h.ref, ball, true);
    h.ref.?.set_body_velocity.?(h.ref, ball, .{ .x = 6.0, .y = 0.0 });

    var state = std.mem.zeroes(abi_physics.c.ke_body_state_2d);
    var i: usize = 0;
    while (i < 120) : (i += 1) {
        h.ref.?.step.?(h.ref, 1.0 / 60.0);
        h.ref.?.get_body_state.?(h.ref, ball, &state);
        try testing.expectApproxEqAbs(@as(f32, 0.0), state.angular_velocity, 1e-5);
    }

    try testing.expectApproxEqAbs(@as(f32, 0.0), state.angle, 1e-5);
    try testing.expect(state.velocity_x < 0.0);
}

test "a frictionless circle hitting a wall head on does not start spinning" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);

    const wall = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_STATIC, 2.0, 0.0);
    try boxShape(h, wall, 0.25, 4.0, 1.0, 0.0, 1.0, null);

    const ball = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    try circleShape(h, ball, 0.18, 1.0, 0.0, 1.0);
    h.ref.?.set_body_velocity.?(h.ref, ball, .{ .x = 6.0, .y = 0.0 });

    var state = std.mem.zeroes(abi_physics.c.ke_body_state_2d);
    var i: usize = 0;
    while (i < 120) : (i += 1) {
        h.ref.?.step.?(h.ref, 1.0 / 60.0);
        h.ref.?.get_body_state.?(h.ref, ball, &state);
        try testing.expectApproxEqAbs(@as(f32, 0.0), state.angular_velocity, 1e-3);
    }
}

fn wallAndBall(h: abi_physics.c.ke_physics_2d_handle, wall_filter: ?*const abi_physics_shapes.c.ke_collision_filter_2d, ball_filter: ?*const abi_physics_shapes.c.ke_collision_filter_2d) !abi_physics_shapes.c.ke_body_2d {
    const wall = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_STATIC, 2.0, 0.0);
    try boxShape(h, wall, 0.25, 4.0, 1.0, 0.0, 1.0, wall_filter);

    const ball = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    try boxShape(h, ball, 0.18, 0.18, 1.0, 0.0, 1.0, ball_filter);
    h.ref.?.set_body_velocity.?(h.ref, ball, .{ .x = 6.0, .y = 0.0 });
    return ball;
}

fn runPast(h: abi_physics.c.ke_physics_2d_handle, ball: abi_physics_shapes.c.ke_body_2d) abi_physics.c.ke_body_state_2d {
    var state = std.mem.zeroes(abi_physics.c.ke_body_state_2d);
    var i: usize = 0;
    while (i < 120) : (i += 1) {
        h.ref.?.step.?(h.ref, 1.0 / 60.0);
    }
    h.ref.?.get_body_state.?(h.ref, ball, &state);
    return state;
}

test "a shape whose mask excludes the other's layer passes straight through it" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);

    const wall_filter = abi_physics_shapes.c.ke_collision_filter_2d{ .layer = 0b10, .mask = 0b10 };
    const ball_filter = abi_physics_shapes.c.ke_collision_filter_2d{ .layer = 0b01, .mask = 0b01 };
    const ball = try wallAndBall(h, &wall_filter, &ball_filter);

    const state = runPast(h, ball);
    try testing.expect(state.velocity_x > 0.0);
    try testing.expect(state.x > 2.0);
}

test "the same pair collides once each mask names the other's layer" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);

    const wall_filter = abi_physics_shapes.c.ke_collision_filter_2d{ .layer = 0b10, .mask = 0b11 };
    const ball_filter = abi_physics_shapes.c.ke_collision_filter_2d{ .layer = 0b01, .mask = 0b11 };
    const ball = try wallAndBall(h, &wall_filter, &ball_filter);

    const state = runPast(h, ball);
    try testing.expect(state.velocity_x < 0.0);
}

test "clearing one side of the pair is enough to silence the contact" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);

    const wall_filter = abi_physics_shapes.c.ke_collision_filter_2d{ .layer = 0b10, .mask = 0b11 };
    const ball_filter = abi_physics_shapes.c.ke_collision_filter_2d{ .layer = 0b01, .mask = 0b01 };
    const ball = try wallAndBall(h, &wall_filter, &ball_filter);

    const state = runPast(h, ball);
    try testing.expect(state.x > 2.0);
}

test "a null filter leaves the fixture colliding with everything" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);

    const ball = try wallAndBall(h, null, null);
    const state = runPast(h, ball);
    try testing.expect(state.velocity_x < 0.0);
}

test "a zero gravity is applied as given and leaves a dynamic body where it was" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);
    try testing.expect(h.ref != null);

    const body = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 2.0);
    try boxShape(h, body, 0.5, 0.5, 1.0, 0.3, 0.1, null);
    for (0..60) |_| h.ref.?.step.?(h.ref, 1.0 / 60.0);

    var state = std.mem.zeroes(abi_physics.c.ke_body_state_2d);
    h.ref.?.get_body_state.?(h.ref, body, &state);
    try testing.expectApproxEqAbs(@as(f32, 2.0), state.y, 1e-5);
}

test "a gravity that is not finite is refused and leaves the handle zeroed" {
    var nan_gravity = settings_schema.Fixed.init(&.{.{ .key = "gravity_y", .value = .{ .double = std.math.nan(f64) } }});
    var inf_gravity = settings_schema.Fixed.init(&.{.{ .key = "gravity_x", .value = .{ .double = std.math.inf(f64) } }});
    var h: abi_physics.c.ke_physics_2d_handle = undefined;
    try testing.expectEqual(R.code(error.InvalidArgument), ke_physics_2d_box2d_create(try jobsForTests(), &nan_gravity.api, &h));
    try testing.expect(h.ref == null);
    try testing.expectEqual(R.code(error.InvalidArgument), ke_physics_2d_box2d_create(try jobsForTests(), &inf_gravity.api, &h));
    try testing.expect(h.ref == null);
}

test "the library's part is physics_2d_box2d, built from its factory" {
    var count: usize = 0;
    const p = ke_physics_2d_box2d_parts(&count).?;
    try std.testing.expectEqual(@as(usize, 1), count);
    try std.testing.expectEqualStrings("physics_2d_box2d", std.mem.span(p.name.?));
    try std.testing.expectEqual(@as(usize, 2), p.provides_count);
    try std.testing.expectEqualStrings("ke_shape_sets_2d", std.mem.span(@as([*]const ?[*:0]const u8, @ptrCast(p.provides.?))[1].?));
    try std.testing.expectEqual(@as(usize, 1), p.slot_count);
}

fn sampleShape(half: f32) abi_physics_shapes.c.ke_shape_desc_2d {
    return .{ .kind = abi_physics_shapes.c.KE_SHAPE_KIND_2D_BOX, .half_extents = .{ .x = half, .y = half }, .radius = 0.0, .offset = .{ .x = 0.0, .y = 0.0 }, .angle = 0.0, .friction = 0.0, .bounciness = 1.0, .density = 1.0 };
}

test "a shape set is found by its name until it is removed, and lives while a reference is held" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);
    const shape = sampleShape(0.5);

    try R.check(createSet(h, "brick", &shape, 1));
    var set: abi_physics_shapes.c.ke_shape_set_2d = undefined;
    try R.check(h.ref.?.find_shape_set.?(h.ref, "brick", &set));
    try testing.expect(set.bits != 0);
    try testing.expectEqual(R.code(error.NotFound), h.ref.?.release_shape_set.?(h.ref, set));

    try R.check(h.ref.?.retain_shape_set.?(h.ref, set));
    try R.check(removeSet(h, "brick"));
    try testing.expectEqual(R.code(error.NotFound), removeSet(h, "brick"));
    var found: abi_physics_shapes.c.ke_shape_set_2d = undefined;
    try testing.expectEqual(R.code(error.NotFound), h.ref.?.find_shape_set.?(h.ref, "brick", &found));
    try testing.expectEqual(@as(u32, 0), found.bits);
    const body = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_STATIC, 0.0, 0.0);
    try R.check(h.ref.?.add_shape_set.?(h.ref, body, set, everything, false));
    try R.check(h.ref.?.release_shape_set.?(h.ref, set));
    try testing.expectEqual(R.code(error.NotFound), h.ref.?.release_shape_set.?(h.ref, set));
}

test "a shape set named twice is refused, and its name is free once removed, a body still holding the first" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);
    const shape = sampleShape(0.5);

    try R.check(createSet(h, "wall", &shape, 1));
    var first: abi_physics_shapes.c.ke_shape_set_2d = undefined;
    try R.check(h.ref.?.find_shape_set.?(h.ref, "wall", &first));
    try R.check(h.ref.?.retain_shape_set.?(h.ref, first));
    try testing.expectEqual(R.code(error.AlreadyExists), createSet(h, "wall", &shape, 1));
    try R.check(removeSet(h, "wall"));
    try R.check(createSet(h, "wall", &shape, 1));
    var second: abi_physics_shapes.c.ke_shape_set_2d = undefined;
    try R.check(h.ref.?.find_shape_set.?(h.ref, "wall", &second));
    try testing.expect(first.bits != second.bits);
}

test "a shape set with no shape, a null name or a shape without a size is refused" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);
    var shape = sampleShape(0.5);

    try testing.expectEqual(R.code(error.InvalidArgument), createSet(h, "none", &shape, 0));
    try testing.expectEqual(R.code(error.InvalidArgument), createSet(h, null, &shape, 1));
    shape.half_extents = .{ .x = 0.0, .y = 0.5 };
    try testing.expectEqual(R.code(error.InvalidArgument), createSet(h, "flat", &shape, 1));
    try testing.expectEqual(R.code(error.NotFound), h.ref.?.add_shape_set.?(h.ref, .{ .bits = 0 }, .{ .bits = 0 }, everything, false));
}

fn contactWorld(ball_events: bool, wall_events: bool) !struct { h: abi_physics.c.ke_physics_2d_handle, ball: abi_physics_shapes.c.ke_body_2d, wall: abi_physics_shapes.c.ke_body_2d } {
    const h = makeWorld(0.0, 0.0);
    const wall = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_STATIC, 2.0, 0.0);
    const wall_shape = abi_physics_shapes.c.ke_shape_desc_2d{ .kind = abi_physics_shapes.c.KE_SHAPE_KIND_2D_BOX, .half_extents = .{ .x = 0.25, .y = 4.0 }, .radius = 0.0, .offset = .{ .x = 0.0, .y = 0.0 }, .angle = 0.0, .friction = 0.0, .bounciness = 1.0, .density = 1.0 };
    try attach(h, wall, wall_shape, null, wall_events);
    const ball = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    const ball_shape = abi_physics_shapes.c.ke_shape_desc_2d{ .kind = abi_physics_shapes.c.KE_SHAPE_KIND_2D_BOX, .half_extents = .{ .x = 0.18, .y = 0.18 }, .radius = 0.0, .offset = .{ .x = 0.0, .y = 0.0 }, .angle = 0.0, .friction = 0.0, .bounciness = 1.0, .density = 1.0 };
    try attach(h, ball, ball_shape, null, ball_events);
    h.ref.?.set_body_velocity.?(h.ref, ball, .{ .x = 6.0, .y = 0.0 });
    return .{ .h = h, .ball = ball, .wall = wall };
}

fn stepUntilContact(h: abi_physics.c.ke_physics_2d_handle, kind: abi_physics.c.ke_contact_kind_2d) !abi_physics.c.ke_contact_event_2d {
    var events: [8]abi_physics.c.ke_contact_event_2d = undefined;
    var step_index: usize = 0;
    while (step_index < 120) : (step_index += 1) {
        h.ref.?.step.?(h.ref, 1.0 / 60.0);
        var count: u32 = 0;
        try R.check(h.ref.?.contacts.?(h.ref, &events, events.len, &count));
        for (events[0..count]) |e| if (e.kind == kind) return e;
    }
    return error.NoContact;
}

test "a ball that opted in reports the begin of its contact with a wall, the normal from the first body to the second" {
    const w = try contactWorld(true, false);
    defer w.h.destroy.?(w.h.ref);

    const e = try stepUntilContact(w.h, abi_physics.c.KE_CONTACT_KIND_2D_BEGIN);
    const bodies = [_]u32{ w.ball.bits, w.wall.bits };
    try testing.expect(std.mem.indexOfScalar(u32, &bodies, e.body_a.bits) != null);
    try testing.expect(std.mem.indexOfScalar(u32, &bodies, e.body_b.bits) != null);
    try testing.expect(e.body_a.bits != e.body_b.bits);
    const toward_wall: f32 = if (e.body_a.bits == w.ball.bits) 1.0 else -1.0;
    try testing.expectApproxEqAbs(toward_wall, e.normal.x, 1e-3);
}

test "a wall that opted in alone is enough to report the contact" {
    const w = try contactWorld(false, true);
    defer w.h.destroy.?(w.h.ref);

    _ = try stepUntilContact(w.h, abi_physics.c.KE_CONTACT_KIND_2D_BEGIN);
}

test "a contact where neither side opted in is never reported" {
    const w = try contactWorld(false, false);
    defer w.h.destroy.?(w.h.ref);

    try testing.expectError(error.NoContact, stepUntilContact(w.h, abi_physics.c.KE_CONTACT_KIND_2D_BEGIN));
}

test "a body dropped on the floor reports an impact with the speed it approached at" {
    const h = makeWorld(0.0, -10.0);
    defer h.destroy.?(h.ref);
    const floor = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_STATIC, 0.0, 0.0);
    const floor_shape = abi_physics_shapes.c.ke_shape_desc_2d{ .kind = abi_physics_shapes.c.KE_SHAPE_KIND_2D_BOX, .half_extents = .{ .x = 4.0, .y = 0.25 }, .radius = 0.0, .offset = .{ .x = 0.0, .y = 0.0 }, .angle = 0.0, .friction = 0.0, .bounciness = 0.0, .density = 1.0 };
    try attach(h, floor, floor_shape, null, false);
    const ball = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 3.0);
    const ball_shape = abi_physics_shapes.c.ke_shape_desc_2d{ .kind = abi_physics_shapes.c.KE_SHAPE_KIND_2D_CIRCLE, .half_extents = .{ .x = 0.0, .y = 0.0 }, .radius = 0.2, .offset = .{ .x = 0.0, .y = 0.0 }, .angle = 0.0, .friction = 0.0, .bounciness = 0.0, .density = 1.0 };
    try attach(h, ball, ball_shape, null, true);

    const e = try stepUntilContact(h, abi_physics.c.KE_CONTACT_KIND_2D_IMPACT);
    try testing.expect(e.approach_speed > 5.0);
}

test "the contacts of a step stay readable until the next step and a short capacity answers the size needed" {
    const w = try contactWorld(true, false);
    defer w.h.destroy.?(w.h.ref);
    _ = try stepUntilContact(w.h, abi_physics.c.KE_CONTACT_KIND_2D_BEGIN);

    var events: [8]abi_physics.c.ke_contact_event_2d = undefined;
    var first: u32 = 0;
    var second: u32 = 0;
    try R.check(w.h.ref.?.contacts.?(w.h.ref, &events, events.len, &first));
    try R.check(w.h.ref.?.contacts.?(w.h.ref, &events, events.len, &second));
    try testing.expect(first > 0);
    try testing.expectEqual(first, second);

    var needed: u32 = 0;
    try testing.expectEqual(R.code(error.OutOfMemory), w.h.ref.?.contacts.?(w.h.ref, null, 0, &needed));
    try testing.expectEqual(first, needed);
    try testing.expectEqual(R.code(error.InvalidArgument), w.h.ref.?.contacts.?(w.h.ref, &events, events.len, null));
}

test "a ball that stops touching the wall reports the end of the contact" {
    const w = try contactWorld(true, false);
    defer w.h.destroy.?(w.h.ref);

    _ = try stepUntilContact(w.h, abi_physics.c.KE_CONTACT_KIND_2D_END);
}

test "a damped body slows down on its own while an undamped one keeps its speed" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);
    const free = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    const damped = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 5.0);
    try boxShape(h, free, 0.2, 0.2, 1.0, 0.0, 0.0, null);
    try boxShape(h, damped, 0.2, 0.2, 1.0, 0.0, 0.0, null);
    h.ref.?.set_body_damping.?(h.ref, damped, 2.0, 0.0);
    h.ref.?.set_body_velocity.?(h.ref, free, .{ .x = 4.0, .y = 0.0 });
    h.ref.?.set_body_velocity.?(h.ref, damped, .{ .x = 4.0, .y = 0.0 });

    for (0..60) |_| h.ref.?.step.?(h.ref, 1.0 / 60.0);
    var a = std.mem.zeroes(abi_physics.c.ke_body_state_2d);
    var b = std.mem.zeroes(abi_physics.c.ke_body_state_2d);
    h.ref.?.get_body_state.?(h.ref, free, &a);
    h.ref.?.get_body_state.?(h.ref, damped, &b);
    try testing.expectApproxEqAbs(@as(f32, 4.0), a.velocity_x, 1e-4);
    try testing.expect(b.velocity_x < 2.0);
}

test "a continuous body does not tunnel through a thin wall at speed" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);
    const wall = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_STATIC, 5.0, 0.0);
    try boxShape(h, wall, 0.01, 4.0, 1.0, 0.0, 1.0, null);
    const ball = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 0.0, 0.0);
    try boxShape(h, ball, 0.05, 0.05, 1.0, 0.0, 1.0, null);
    h.ref.?.set_body_continuous.?(h.ref, ball, true);
    h.ref.?.set_body_velocity.?(h.ref, ball, .{ .x = 600.0, .y = 0.0 });

    const state = runPast(h, ball);
    try testing.expect(state.x < 5.0);
}

const RecordedSink = struct {
    api: abi_physics.c.ke_physics_2d_debug_sink,
    polygons: u32 = 0,
    circles: u32 = 0,
    segments: u32 = 0,
    points: u32 = 0,
    last_vertices: u32 = 0,

    fn polygon(self: ?*abi_physics.c.ke_physics_2d_debug_sink, _: [*c]const abi_math.c.ke_vec2, count: u32, _: abi_math.c.ke_vec4) callconv(.c) void {
        const r: *RecordedSink = @ptrCast(@alignCast(self.?.handle));
        r.polygons += 1;
        r.last_vertices = count;
    }
    fn circle(self: ?*abi_physics.c.ke_physics_2d_debug_sink, _: abi_math.c.ke_vec2, _: f32, _: f32, _: abi_math.c.ke_vec4) callconv(.c) void {
        const r: *RecordedSink = @ptrCast(@alignCast(self.?.handle));
        r.circles += 1;
    }
    fn segment(self: ?*abi_physics.c.ke_physics_2d_debug_sink, _: abi_math.c.ke_vec2, _: abi_math.c.ke_vec2, _: abi_math.c.ke_vec4) callconv(.c) void {
        const r: *RecordedSink = @ptrCast(@alignCast(self.?.handle));
        r.segments += 1;
    }
    fn point(self: ?*abi_physics.c.ke_physics_2d_debug_sink, _: abi_math.c.ke_vec2, _: f32, _: abi_math.c.ke_vec4) callconv(.c) void {
        const r: *RecordedSink = @ptrCast(@alignCast(self.?.handle));
        r.points += 1;
    }

    fn init(self: *RecordedSink) void {
        self.* = .{ .api = .{ .handle = self, .polygon = polygon, .circle = circle, .segment = segment, .point = point } };
    }
};

test "a world draws the shapes of its bodies to the sink it is given" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);
    const wall = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_STATIC, 0.0, 0.0);
    try boxShape(h, wall, 1.0, 1.0, 1.0, 0.0, 0.0, null);
    const ball = try newBody(h, abi_physics_shapes.c.KE_BODY_TYPE_2D_DYNAMIC, 5.0, 0.0);
    try circleShape(h, ball, 0.5, 1.0, 0.0, 0.0);
    var sink: RecordedSink = undefined;
    sink.init();
    try R.check(h.ref.?.debug_draw.?(h.ref, &sink.api));
    try testing.expect(sink.polygons >= 1);
    try testing.expectEqual(@as(u32, 4), sink.last_vertices);
    try testing.expect(sink.circles >= 1);
}

test "drawing a world with no sink is refused" {
    const h = makeWorld(0.0, 0.0);
    defer h.destroy.?(h.ref);
    try testing.expectError(error.InvalidArgument, R.check(h.ref.?.debug_draw.?(h.ref, null)));
}

test "creating and destroying a physics world leaves no block allocated" {
    const h = makeWorld(0.0, -9.81);
    try testing.expect(h.ref != null);
    h.destroy.?(h.ref);
    try heap.expectNoLeaks();
}

test "destroying a world frees the shape sets still alive and the contacts it recorded" {
    const w = try contactWorld(true, false);
    _ = try stepUntilContact(w.h, abi_physics.c.KE_CONTACT_KIND_2D_BEGIN);
    const shape = sampleShape(0.5);
    try R.check(createSet(w.h, "kept", &shape, 1));
    w.h.destroy.?(w.h.ref);
    try heap.expectNoLeaks();
}
