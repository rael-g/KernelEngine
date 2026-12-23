//! The diagnostics contracts with nothing behind them, for a build that ships without diagnostics: each
//! call is accepted, checked as the contract says, and costs no more than the call.

const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_diagnostics_none").logFn };

const abi_part = @import("abi_part");
const part = @import("part");
const abi_debug_draw = @import("abi_debug_draw");
const abi_math = @import("abi_math");
const abi_profiler = @import("abi_profiler");
const abi_result = @import("abi_result");
const abi_settings = @import("abi_settings");
const settings_schema = @import("settings_schema");
const heap = @import("heap");
const R = @import("result").Result(.{});
const log = std.log.scoped(.diagnostics_none);

const dd = abi_debug_draw.c;
const pf = abi_profiler.c;
const Vec3 = abi_math.c.ke_vec3;
const Quat = abi_math.c.ke_quat;
const Result = abi_result.c.ke_result;

/// The state behind a debug draw handle, whose `api.handle` points back at it.
const DebugDrawState = struct {
    api: dd.ke_debug_draw,
};

fn debugDrawOf(self: ?*dd.ke_debug_draw) ?*DebugDrawState {
    const api = self orelse return null;
    return @ptrCast(@alignCast(api.handle));
}

fn accepted(self: ?*dd.ke_debug_draw, style: ?*const dd.ke_debug_style) Result {
    if (debugDrawOf(self) == null or style == null) return R.code(error.InvalidArgument);
    return R.ok;
}

/// Slot `line`.
fn line(self: ?*dd.ke_debug_draw, _: Vec3, _: Vec3, style: ?*const dd.ke_debug_style) callconv(.c) Result {
    return accepted(self, style);
}

/// Slot `box`.
fn box(self: ?*dd.ke_debug_draw, _: Vec3, _: Vec3, _: Quat, style: ?*const dd.ke_debug_style) callconv(.c) Result {
    return accepted(self, style);
}

/// Slot `sphere`.
fn sphere(self: ?*dd.ke_debug_draw, _: Vec3, _: f32, style: ?*const dd.ke_debug_style) callconv(.c) Result {
    return accepted(self, style);
}

/// Slot `capsule`.
fn capsule(self: ?*dd.ke_debug_draw, _: Vec3, _: Vec3, _: f32, style: ?*const dd.ke_debug_style) callconv(.c) Result {
    return accepted(self, style);
}

/// Slot `arrow`.
fn arrow(self: ?*dd.ke_debug_draw, _: Vec3, _: Vec3, _: f32, style: ?*const dd.ke_debug_style) callconv(.c) Result {
    return accepted(self, style);
}

/// Slot `text`.
fn text(self: ?*dd.ke_debug_draw, _: Vec3, _: f32, message: ?[*:0]const u8, style: ?*const dd.ke_debug_style) callconv(.c) Result {
    if (message == null) return R.code(error.InvalidArgument);
    return accepted(self, style);
}

/// The handle's `destroy`.
fn destroyDebugDraw(self: ?*dd.ke_debug_draw) callconv(.c) void {
    heap.gpa.destroy(debugDrawOf(self) orelse return);
}

/// The settings of every part of the library: none.
const Settings = struct {};

export fn ke_debug_draw_none_create(settings: ?*abi_settings.c.ke_settings, out_debug_draw: ?*dd.ke_debug_draw_handle) callconv(.c) Result {
    const out = out_debug_draw orelse return R.code(error.InvalidArgument);
    out.* = std.mem.zeroes(dd.ke_debug_draw_handle);
    _ = settings_schema.read(Settings, settings orelse return R.code(error.InvalidArgument)) catch |err| {
        log.warn("creating the debug draw failed: {t}", .{err});
        return R.code(err);
    };
    const state = heap.gpa.create(DebugDrawState) catch return R.code(error.OutOfMemory);
    state.* = .{ .api = .{ .handle = state, .line = line, .box = box, .sphere = sphere, .capsule = capsule, .arrow = arrow, .text = text } };
    out.* = .{ .ref = &state.api, .destroy = destroyDebugDraw };
    return R.ok;
}

/// The state behind a profiler handle, whose `api.handle` points back at it.
const ProfilerState = struct {
    api: pf.ke_profiler,
};

fn profilerOf(self: ?*pf.ke_profiler) ?*ProfilerState {
    const api = self orelse return null;
    return @ptrCast(@alignCast(api.handle));
}

fn profiling(self: ?*pf.ke_profiler) Result {
    if (profilerOf(self) == null) return R.code(error.InvalidArgument);
    return R.ok;
}

/// Slot `zone_begin`.
fn zoneBegin(self: ?*pf.ke_profiler, name: ?[*:0]const u8) callconv(.c) Result {
    if (name == null) return R.code(error.InvalidArgument);
    return profiling(self);
}

/// Slot `zone_end`.
fn zoneEnd(self: ?*pf.ke_profiler) callconv(.c) Result {
    return profiling(self);
}

/// Slot `frame_mark`.
fn frameMark(self: ?*pf.ke_profiler) callconv(.c) Result {
    return profiling(self);
}

/// Slot `plot`.
fn plot(self: ?*pf.ke_profiler, name: ?[*:0]const u8, _: f64) callconv(.c) Result {
    if (name == null) return R.code(error.InvalidArgument);
    return profiling(self);
}

/// Slot `duration`.
fn duration(self: ?*pf.ke_profiler, name: ?[*:0]const u8, seconds: f64) callconv(.c) Result {
    if (name == null or seconds < 0) return R.code(error.InvalidArgument);
    return profiling(self);
}

/// The handle's `destroy`.
fn destroyProfiler(self: ?*pf.ke_profiler) callconv(.c) void {
    heap.gpa.destroy(profilerOf(self) orelse return);
}

export fn ke_profiler_none_create(settings: ?*abi_settings.c.ke_settings, out_profiler: ?*pf.ke_profiler_handle) callconv(.c) Result {
    const out = out_profiler orelse return R.code(error.InvalidArgument);
    out.* = std.mem.zeroes(pf.ke_profiler_handle);
    _ = settings_schema.read(Settings, settings orelse return R.code(error.InvalidArgument)) catch |err| {
        log.warn("creating the profiler failed: {t}", .{err});
        return R.code(err);
    };
    const state = heap.gpa.create(ProfilerState) catch return R.code(error.OutOfMemory);
    state.* = .{ .api = .{ .handle = state, .zone_begin = zoneBegin, .zone_end = zoneEnd, .frame_mark = frameMark, .plot = plot, .duration = duration } };
    out.* = .{ .ref = &state.api, .destroy = destroyProfiler };
    return R.ok;
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_debug_draw_none_create, .{ .name = "debug_draw_none", .slots = &.{}, .set_log = @ptrCast(&@import("log").Destination("ke_diagnostics_none").setLogCallback) }),
    part.of(ke_profiler_none_create, .{ .name = "profiler_none", .slots = &.{}, .set_log = @ptrCast(&@import("log").Destination("ke_diagnostics_none").setLogCallback) }),
};

/// The library's parts.
export fn ke_diagnostics_none_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

const testing = std.testing;

const origin = Vec3{ .x = 0, .y = 0, .z = 0 };
const plain = dd.ke_debug_style{ .color = .{ .x = 1, .y = 1, .z = 1, .w = 1 }, .duration = 0, .space = dd.KE_DEBUG_SPACE_WORLD };

fn created() anyerror!dd.ke_debug_draw_handle {
    var h: dd.ke_debug_draw_handle = undefined;
    var empty = settings_schema.Fixed.init(&.{});
    try R.check(ke_debug_draw_none_create(&empty.api, &h));
    return h;
}

test "a none debug draw accepts every primitive and draws nothing" {
    const h = try created();
    defer h.destroy.?(h.ref);
    const d = h.ref.?;
    try R.check(d.line.?(d, origin, origin, &plain));
    try R.check(d.box.?(d, origin, origin, .{ .x = 0, .y = 0, .z = 0, .w = 1 }, &plain));
    try R.check(d.sphere.?(d, origin, 1, &plain));
    try R.check(d.capsule.?(d, origin, origin, 1, &plain));
    try R.check(d.arrow.?(d, origin, origin, 1, &plain));
    try R.check(d.text.?(d, origin, 8, "score", &plain));
}

test "a primitive with no style or a text with no characters is refused as an invalid argument" {
    const h = try created();
    defer h.destroy.?(h.ref);
    const d = h.ref.?;
    try testing.expectError(error.InvalidArgument, R.check(d.line.?(d, origin, origin, null)));
    try testing.expectError(error.InvalidArgument, R.check(d.text.?(d, origin, 8, null, &plain)));
    try testing.expectError(error.InvalidArgument, R.check(line(null, origin, origin, &plain)));
}

test "a setting the none debug draw does not have is refused" {
    var h: dd.ke_debug_draw_handle = undefined;
    var unknown = settings_schema.Fixed.init(&.{.{ .key = "capacity", .value = .{ .int = 1 } }});
    try testing.expectError(error.InvalidArgument, R.check(ke_debug_draw_none_create(&unknown.api, &h)));
    try testing.expect(h.ref == null);
    try testing.expectError(error.InvalidArgument, R.check(ke_debug_draw_none_create(null, &h)));
}

test "the library's part is debug_draw_none, providing ke_debug_draw" {
    var count: usize = 0;
    const p = ke_diagnostics_none_parts(&count).?;
    try testing.expectEqual(@as(usize, 2), count);
    try testing.expectEqualStrings("debug_draw_none", std.mem.span(p.name.?));
    try testing.expectEqual(@as(usize, 1), p.provides_count);
    try testing.expectEqualStrings("ke_debug_draw", std.mem.span(p.provides.?.*.?));
    try testing.expectEqual(@as(usize, 0), p.slot_count);
    const profiler = @as([*]const abi_part.c.ke_part, @ptrCast(p))[1];
    try testing.expectEqualStrings("profiler_none", std.mem.span(profiler.name.?));
    try testing.expectEqualStrings("ke_profiler", std.mem.span(profiler.provides.?.*.?));
}

fn profilerCreated() anyerror!pf.ke_profiler_handle {
    var h: pf.ke_profiler_handle = undefined;
    var empty = settings_schema.Fixed.init(&.{});
    try R.check(ke_profiler_none_create(&empty.api, &h));
    return h;
}

test "a none profiler accepts every call and records nothing" {
    const h = try profilerCreated();
    defer h.destroy.?(h.ref);
    const p = h.ref.?;
    try R.check(p.zone_begin.?(p, "update"));
    try R.check(p.zone_end.?(p));
    try R.check(p.frame_mark.?(p));
    try R.check(p.plot.?(p, "entities", 12));
    try R.check(p.duration.?(p, "shadow pass", 0.002));
}

test "a call with no name, a negative duration or no profiler is refused as an invalid argument" {
    const h = try profilerCreated();
    defer h.destroy.?(h.ref);
    const p = h.ref.?;
    try testing.expectError(error.InvalidArgument, R.check(p.zone_begin.?(p, null)));
    try testing.expectError(error.InvalidArgument, R.check(p.plot.?(p, null, 1)));
    try testing.expectError(error.InvalidArgument, R.check(p.duration.?(p, "x", -1)));
    try testing.expectError(error.InvalidArgument, R.check(p.duration.?(p, null, 1)));
    try testing.expectError(error.InvalidArgument, R.check(zoneEnd(null)));
}

test "a setting the none profiler does not have is refused" {
    var h: pf.ke_profiler_handle = undefined;
    var unknown = settings_schema.Fixed.init(&.{.{ .key = "capacity", .value = .{ .int = 1 } }});
    try testing.expectError(error.InvalidArgument, R.check(ke_profiler_none_create(&unknown.api, &h)));
    try testing.expect(h.ref == null);
    try testing.expectError(error.InvalidArgument, R.check(ke_profiler_none_create(null, &h)));
}

test "creating and destroying debug draws and profilers leaves no block allocated" {
    const h = try created();
    h.destroy.?(h.ref);
    const p = try profilerCreated();
    p.destroy.?(p.ref);
    try heap.expectNoLeaks();
}
