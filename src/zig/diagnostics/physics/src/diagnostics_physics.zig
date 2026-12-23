//! Bridges the debug sink of each domain that has one to the debug draw: the part for 2D physics asks the world to
//! draw itself every frame and adds what it draws to the debug draw, in the plane of the world.

const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_diagnostics_physics").logFn };

const abi_part = @import("abi_part");
const part = @import("part");
const hooked_systems = @import("hooked_systems");
const abi_debug_draw = @import("abi_debug_draw");
const abi_physics = @import("abi_physics");
const abi_math = @import("abi_math");
const abi_result = @import("abi_result");
const abi_schedule = @import("abi_schedule");
const abi_settings = @import("abi_settings");
const settings_schema = @import("settings_schema");
const heap = @import("heap");
const R = @import("result").Result(.{});
const log = std.log.scoped(.diagnostics_physics);

const dd = abi_debug_draw.c;
const px = abi_physics.c;
const Vec2 = abi_math.c.ke_vec2;
const Vec3 = abi_math.c.ke_vec3;
const Vec4 = abi_math.c.ke_vec4;

/// The settings of the 2D physics bridge, with this implementation's defaults.
const Settings = struct {
    enabled: bool = false,
    circle_segments: u32 = 24,

    pub const ranges = .{
        .circle_segments = .{ 3, 1024 },
    };
};

/// The state behind the owner of the 2D physics bridge. `sink.handle` points back at it, and the schedule keeps its
/// address as the user data of the system, so it must not be moved. `dropped` counts the primitives the debug draw
/// refused during one frame.
const Bridge = struct {
    systems: hooked_systems.Systems(1) = .{},
    sink: px.ke_physics_2d_debug_sink,
    physics: *px.ke_physics_2d,
    draw: *dd.ke_debug_draw,
    segments: u32,
    dropped: u32 = 0,
};

fn bridgeOf(sink: ?*px.ke_physics_2d_debug_sink) *Bridge {
    return @ptrCast(@alignCast(sink.?.handle));
}

fn styleOf(color: Vec4) dd.ke_debug_style {
    return .{ .color = color, .duration = 0, .space = dd.KE_DEBUG_SPACE_WORLD };
}

fn lift(p: Vec2) Vec3 {
    return .{ .x = p.x, .y = p.y, .z = 0 };
}

fn add(b: *Bridge, a: Vec2, c: Vec2, color: Vec4) void {
    const style = styleOf(color);
    if (b.draw.line.?(b.draw, lift(a), lift(c), &style) != R.ok) b.dropped += 1;
}

/// Slot `polygon`.
fn polygon(self: ?*px.ke_physics_2d_debug_sink, vertices: [*c]const Vec2, count: u32, color: Vec4) callconv(.c) void {
    const b = bridgeOf(self);
    for (0..count) |i| add(b, vertices[i], vertices[(i + 1) % count], color);
}

/// Slot `circle`: the outline, and the radius at @p angle so a rotation shows.
fn circle(self: ?*px.ke_physics_2d_debug_sink, center: Vec2, radius: f32, angle: f32, color: Vec4) callconv(.c) void {
    const b = bridgeOf(self);
    const step = std.math.tau / @as(f32, @floatFromInt(b.segments));
    var previous = Vec2{ .x = center.x + radius, .y = center.y };
    for (1..b.segments + 1) |i| {
        const a = step * @as(f32, @floatFromInt(i));
        const next = Vec2{ .x = center.x + radius * @cos(a), .y = center.y + radius * @sin(a) };
        add(b, previous, next, color);
        previous = next;
    }
    add(b, center, .{ .x = center.x + radius * @cos(angle), .y = center.y + radius * @sin(angle) }, color);
}

/// Slot `segment`.
fn segment(self: ?*px.ke_physics_2d_debug_sink, a: Vec2, c: Vec2, color: Vec4) callconv(.c) void {
    add(bridgeOf(self), a, c, color);
}

/// Slot `point`: a cross of the given size.
fn point(self: ?*px.ke_physics_2d_debug_sink, position: Vec2, size: f32, color: Vec4) callconv(.c) void {
    const b = bridgeOf(self);
    const h = size * 0.5;
    add(b, .{ .x = position.x - h, .y = position.y }, .{ .x = position.x + h, .y = position.y }, color);
    add(b, .{ .x = position.x, .y = position.y - h }, .{ .x = position.x, .y = position.y + h }, color);
}

/// The system: asks the world to draw itself to the sink, and warns once if the debug draw refused any of it.
fn drawSystem(_: ?*abi_schedule.c.ke_schedule_ctx, user: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    const b: *Bridge = @ptrCast(@alignCast(user.?));
    b.dropped = 0;
    const drawn = b.physics.debug_draw.?(b.physics, &b.sink);
    if (b.dropped > 0) log.warn("the debug draw refused {d} primitives of the world", .{b.dropped});
    return drawn;
}

/// The owner's `destroy`: unregisters the system and frees the state.
fn destroyBridge(ref: ?*anyopaque) callconv(.c) void {
    const b: *Bridge = @ptrCast(@alignCast(ref orelse return));
    b.systems.unregister();
    heap.gpa.destroy(b);
}

export fn ke_physics_2d_debug_bridge_create(
    physics_in: ?*px.ke_physics_2d,
    draw_in: ?*dd.ke_debug_draw,
    schedule: ?*abi_schedule.c.ke_schedule,
    set: abi_schedule.c.ke_schedule_set_id,
    settings_in: ?*abi_settings.c.ke_settings,
    out: ?*abi_part.c.ke_owner,
) callconv(.c) abi_result.c.ke_result {
    const result = out orelse return R.code(error.InvalidArgument);
    result.* = .{ .ref = null, .destroy = null };
    const physics = physics_in orelse return R.code(error.InvalidArgument);
    const draw = draw_in orelse return R.code(error.InvalidArgument);
    if (schedule == null) return R.code(error.InvalidArgument);
    const config = settings_schema.read(Settings, settings_in orelse return R.code(error.InvalidArgument)) catch |err| {
        log.warn("creating the physics bridge failed: {t}", .{err});
        return R.code(err);
    };
    const b = heap.gpa.create(Bridge) catch return R.code(error.OutOfMemory);
    b.* = .{
        .sink = .{ .handle = b, .polygon = polygon, .circle = circle, .segment = segment, .point = point },
        .physics = physics,
        .draw = draw,
        .segments = config.circle_segments,
    };
    if (config.enabled) {
        const registered = b.systems.register(.{.{ .name = "diagnostics.physics_2d", .execute = drawSystem, .user = b, .hook = 0 }}, &.{.{ .schedule = schedule, .set = set }});
        if (registered != R.ok) {
            heap.gpa.destroy(b);
            return registered;
        }
    }
    result.* = .{ .ref = b, .destroy = destroyBridge };
    return R.ok;
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_physics_2d_debug_bridge_create, .{ .name = "debug_physics_2d", .slots = &.{ "physics", "debug_draw" }, .hooks = &.{"render_prepare"}, .set_log = @ptrCast(&@import("log").Destination("ke_diagnostics_physics").setLogCallback) }),
};

/// The library's parts.
export fn ke_diagnostics_physics_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

const testing = std.testing;
const zsub = @import("zsub");

const Rig = struct {
    physics: zsub.For(px.ke_physics_2d),
    draw: zsub.For(dd.ke_debug_draw),
    schedule: zsub.For(abi_schedule.c.ke_schedule),

    fn init(self: *Rig) !void {
        try self.physics.init();
        try self.draw.init();
        _ = self.draw.when(.line).returns(R.ok);
        try self.schedule.init();
        _ = self.schedule.when(.register_system).writesFresh(2);
    }

    fn deinit(self: *Rig) void {
        self.schedule.deinit();
        self.draw.deinit();
        self.physics.deinit();
    }

    fn create(self: *Rig, pairs: []const settings_schema.Pair, out: *abi_part.c.ke_owner) abi_result.c.ke_result {
        var settings = settings_schema.Fixed.init(pairs);
        return ke_physics_2d_debug_bridge_create(self.physics.api(), self.draw.api(), self.schedule.api(), 3, &settings.api, out);
    }
};

const enabled = [_]settings_schema.Pair{.{ .key = "enabled", .value = .{ .boolean = true } }};
const red = Vec4{ .x = 1, .y = 0, .z = 0, .w = 1 };

test "a bridge that is not enabled registers no system" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var owner: abi_part.c.ke_owner = undefined;
    try R.check(rig.create(&.{}, &owner));
    defer owner.destroy.?(owner.ref);
    try rig.schedule.received(.register_system).never();
}

test "an enabled bridge registers a system in its set and destroying it unregisters the system" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var owner: abi_part.c.ke_owner = undefined;
    try R.check(rig.create(&enabled, &owner));
    try rig.schedule.received(.register_system).times(1);
    owner.destroy.?(owner.ref);
    try rig.schedule.received(.unregister_system).times(1);
}

test "a polygon becomes one line for each edge, in the world plane and for one frame" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var owner: abi_part.c.ke_owner = undefined;
    try R.check(rig.create(&.{}, &owner));
    defer owner.destroy.?(owner.ref);
    const b: *Bridge = @ptrCast(@alignCast(owner.ref));
    const square = [_]Vec2{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 }, .{ .x = 1, .y = 1 }, .{ .x = 0, .y = 1 } };
    b.sink.polygon.?(&b.sink, &square, 4, red);
    try rig.draw.received(.line).times(4);
}

test "a circle is its outline in the configured segments and a radius, a point a cross, a segment one line" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var owner: abi_part.c.ke_owner = undefined;
    try R.check(rig.create(&.{.{ .key = "circle_segments", .value = .{ .int = 8 } }}, &owner));
    defer owner.destroy.?(owner.ref);
    const b: *Bridge = @ptrCast(@alignCast(owner.ref));
    b.sink.circle.?(&b.sink, .{ .x = 0, .y = 0 }, 1, 0.5, red);
    try rig.draw.received(.line).times(9);
    b.sink.point.?(&b.sink, .{ .x = 0, .y = 0 }, 2, red);
    try rig.draw.received(.line).times(11);
    b.sink.segment.?(&b.sink, .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 1 }, red);
    try rig.draw.received(.line).times(12);
}

test "a frame asks the world to draw itself and counts what the debug draw refuses" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    _ = rig.physics.when(.debug_draw).returns(R.ok);
    _ = rig.draw.when(.line).returns(abi_result.c.KE_RESULT_OUT_OF_MEMORY);
    var owner: abi_part.c.ke_owner = undefined;
    try R.check(rig.create(&enabled, &owner));
    defer owner.destroy.?(owner.ref);
    const b: *Bridge = @ptrCast(@alignCast(owner.ref));
    try testing.expectEqual(R.ok, drawSystem(null, b, 0.016));
    try rig.physics.received(.debug_draw).times(1);
    b.sink.segment.?(&b.sink, .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 1 }, red);
    try testing.expectEqual(@as(u32, 1), b.dropped);
    try testing.expectEqual(R.ok, drawSystem(null, b, 0.016));
    try testing.expectEqual(@as(u32, 0), b.dropped);
}

test "a missing argument, an unknown setting or a circle with fewer than three segments is refused" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var owner: abi_part.c.ke_owner = undefined;
    var empty = settings_schema.Fixed.init(&.{});
    try testing.expectError(error.InvalidArgument, R.check(ke_physics_2d_debug_bridge_create(null, rig.draw.api(), rig.schedule.api(), 0, &empty.api, &owner)));
    try testing.expectError(error.InvalidArgument, R.check(ke_physics_2d_debug_bridge_create(rig.physics.api(), null, rig.schedule.api(), 0, &empty.api, &owner)));
    try testing.expectError(error.InvalidArgument, R.check(ke_physics_2d_debug_bridge_create(rig.physics.api(), rig.draw.api(), null, 0, &empty.api, &owner)));
    try testing.expectError(error.InvalidArgument, R.check(ke_physics_2d_debug_bridge_create(rig.physics.api(), rig.draw.api(), rig.schedule.api(), 0, null, &owner)));
    try testing.expectError(error.InvalidArgument, R.check(rig.create(&.{.{ .key = "layers", .value = .{ .int = 1 } }}, &owner)));
    try testing.expectError(error.InvalidArgument, R.check(rig.create(&.{.{ .key = "circle_segments", .value = .{ .int = 2 } }}, &owner)));
    try testing.expect(owner.ref == null);
}

test "a schedule that refuses the system fails the bridge and leaves the owner zeroed" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    _ = rig.schedule.when(.register_system).returns(abi_result.c.KE_RESULT_GENERAL);
    var owner: abi_part.c.ke_owner = undefined;
    try testing.expect(rig.create(&enabled, &owner) != R.ok);
    try testing.expect(owner.ref == null);
}

test "the library's part is debug_physics_2d, with the slots physics and debug_draw and the hook render_prepare" {
    var count: usize = 0;
    const p = ke_diagnostics_physics_parts(&count).?;
    try testing.expectEqual(@as(usize, 1), count);
    try testing.expectEqualStrings("debug_physics_2d", std.mem.span(p.name.?));
    try testing.expectEqual(@as(usize, 3), p.slot_count);
    try testing.expectEqual(@as(usize, 0), p.provides_count);
}

test "creating and destroying bridges leaves no block allocated" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var owner: abi_part.c.ke_owner = undefined;
    try R.check(rig.create(&enabled, &owner));
    owner.destroy.?(owner.ref);
    try heap.expectNoLeaks();
}
