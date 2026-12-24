//! The audio device with no output behind it: it pulls what a frame lasts and drops it, for a run with no sound
//! hardware or one that has to come out the same every time.

const std = @import("std");
const abi_audio_device = @import("abi_audio_device");
const abi_part = @import("abi_part");
const abi_result = @import("abi_result");
const abi_schedule = @import("abi_schedule");
const abi_settings = @import("abi_settings");
const hooked_systems = @import("hooked_systems");
const part = @import("part");
const settings_schema = @import("settings_schema");
const heap = @import("heap");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_audio_none").logFn };

const R = @import("result").Result(.{});
const log = std.log.scoped(.audio_none);
const ad = abi_audio_device.c;
const Result = abi_result.c.ke_result;

const Settings = struct {
    channels: u32 = 2,
    sample_rate: u32 = 48000,

    pub const ranges = .{ .channels = .{ 1, 32 }, .sample_rate = .{ 8000, 384000 } };
};

/// The state behind a device handle. The schedule keeps its address as the user data of the system. `owed` is the
/// part of a sample frame the last pull could not cover, and `dropped` takes the samples of one call to the source.
const State = struct {
    api: ad.ke_audio_device,
    systems: hooked_systems.Systems(1) = .{},
    settings: Settings,
    fill: ad.ke_audio_fill_fn = null,
    user: ?*anyopaque = null,
    owed: f64 = 0,
    dropped: [4096]f32 = undefined,
};

fn stateOf(self: ?*ad.ke_audio_device) ?*State {
    const api = self orelse return null;
    return @ptrCast(@alignCast(api.handle));
}

/// The system: pulls the sample frames that `dt` covers, as many calls as the buffer asks for.
fn pullFrame(_: ?*abi_schedule.c.ke_schedule_ctx, user: ?*anyopaque, dt: f32) callconv(.c) Result {
    const s: *State = @ptrCast(@alignCast(user.?));
    const fill = s.fill orelse return R.ok;
    s.owed += @as(f64, dt) * @as(f64, @floatFromInt(s.settings.sample_rate));
    const most: u32 = @intCast(s.dropped.len / s.settings.channels);
    while (s.owed >= 1) {
        const frames = @min(most, std.math.lossyCast(u32, s.owed));
        fill(s.user, &s.dropped[0], frames);
        s.owed -= @floatFromInt(frames);
    }
    return R.ok;
}

/// Slot `sample_rate`.
fn sampleRate(self: ?*ad.ke_audio_device) callconv(.c) u32 {
    return (stateOf(self) orelse return 0).settings.sample_rate;
}

/// Slot `channels`.
fn channels(self: ?*ad.ke_audio_device) callconv(.c) u32 {
    return (stateOf(self) orelse return 0).settings.channels;
}

/// Slot `start`.
fn start(self: ?*ad.ke_audio_device, fill: ad.ke_audio_fill_fn, user: ?*anyopaque) callconv(.c) Result {
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    if (fill == null) return R.code(error.InvalidArgument);
    if (s.fill != null) return R.code(error.AlreadyExists);
    s.fill = fill;
    s.user = user;
    s.owed = 0;
    return R.ok;
}

/// Slot `stop`.
fn stop(self: ?*ad.ke_audio_device) callconv(.c) void {
    const s = stateOf(self) orelse return;
    s.fill = null;
}

/// The handle's `destroy`.
fn destroy(self: ?*ad.ke_audio_device) callconv(.c) void {
    const s = stateOf(self) orelse return;
    s.systems.unregister();
    heap.gpa.destroy(s);
}

export fn ke_audio_device_none_create(
    pre_update: ?*abi_schedule.c.ke_schedule,
    pre_update_set: abi_schedule.c.ke_schedule_set_id,
    settings: ?*abi_settings.c.ke_settings,
    out_device: ?*ad.ke_audio_device_handle,
) callconv(.c) Result {
    const out = out_device orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    if (pre_update == null or settings == null) return R.code(error.InvalidArgument);
    out.* = create(.{ .schedule = pre_update, .set = pre_update_set }, settings.?) catch |err| {
        log.warn("creating the audio device failed: {t}", .{err});
        return R.code(err);
    };
    return R.ok;
}

fn create(hook: hooked_systems.Hook, settings: *abi_settings.c.ke_settings) R.Error!ad.ke_audio_device_handle {
    const given = try settings_schema.read(Settings, settings);
    const s = try heap.gpa.create(State);
    errdefer heap.gpa.destroy(s);
    s.* = .{
        .api = .{ .handle = s, .sample_rate = sampleRate, .channels = channels, .start = start, .stop = stop },
        .settings = given,
    };
    try R.check(s.systems.register(.{.{ .name = "audio.device_none", .execute = pullFrame, .user = s, .hook = 0 }}, &.{hook}));
    return .{ .ref = &s.api, .destroy = destroy };
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_audio_device_none_create, .{ .name = "audio_device_none", .slots = &.{}, .hooks = &.{"pre_update"}, .set_log = @ptrCast(&@import("log").Destination("ke_audio_none").setLogCallback) }),
};

/// The library's parts.
export fn ke_audio_none_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

const testing = std.testing;
const zsub = @import("zsub");

const Rig = struct {
    schedule: zsub.For(abi_schedule.c.ke_schedule),
    h: ad.ke_audio_device_handle,

    fn init(self: *Rig, pairs: []const settings_schema.Pair) !void {
        try self.schedule.init();
        _ = self.schedule.when(.register_system).writesFresh(2);
        var settings = settings_schema.Fixed.init(pairs);
        try R.check(ke_audio_device_none_create(self.schedule.api(), 3, &settings.api, &self.h));
    }

    fn deinit(self: *Rig) void {
        self.h.destroy.?(self.h.ref);
        self.schedule.deinit();
    }

    fn frame(self: *Rig, dt: f32) !void {
        try R.check(pullFrame(null, stateOf(self.h.ref), dt));
    }
};

fn count(user: ?*anyopaque, out: [*c]f32, frames: u32) callconv(.c) void {
    const total: *u64 = @ptrCast(@alignCast(user.?));
    total.* += frames;
    @memset(out[0..frames], 1);
}

test "the source is asked for exactly the time the frames cover, a remainder carried over" {
    var rig: Rig = undefined;
    try rig.init(&.{.{ .key = ad.KE_AUDIO_DEVICE_SETTING_SAMPLE_RATE, .value = .{ .int = 44100 } }});
    defer rig.deinit();
    var total: u64 = 0;
    try R.check(rig.h.ref.?.start.?(rig.h.ref, count, &total));
    for (0..64) |_| try rig.frame(1.0 / 64.0);
    try testing.expectEqual(@as(u64, 44100), total);
}

test "a frame longer than the buffer is pulled in several calls" {
    var rig: Rig = undefined;
    try rig.init(&.{.{ .key = ad.KE_AUDIO_DEVICE_SETTING_CHANNELS, .value = .{ .int = 32 } }});
    defer rig.deinit();
    var total: u64 = 0;
    try R.check(rig.h.ref.?.start.?(rig.h.ref, count, &total));
    try rig.frame(1);
    try testing.expectEqual(@as(u64, 48000), total);
}

test "a device pulls from one source at a time and from none once stopped" {
    var rig: Rig = undefined;
    try rig.init(&.{});
    defer rig.deinit();
    const d = rig.h.ref.?;
    var total: u64 = 0;
    try testing.expectError(error.InvalidArgument, R.check(d.start.?(d, null, null)));
    try R.check(d.start.?(d, count, &total));
    try testing.expectError(error.AlreadyExists, R.check(d.start.?(d, count, &total)));
    d.stop.?(d);
    try rig.frame(1);
    try testing.expectEqual(@as(u64, 0), total);
    try R.check(d.start.?(d, count, &total));
}

test "the format is the one the settings give" {
    var rig: Rig = undefined;
    try rig.init(&.{ .{ .key = ad.KE_AUDIO_DEVICE_SETTING_CHANNELS, .value = .{ .int = 6 } }, .{ .key = ad.KE_AUDIO_DEVICE_SETTING_SAMPLE_RATE, .value = .{ .int = 96000 } } });
    defer rig.deinit();
    try testing.expectEqual(@as(u32, 6), rig.h.ref.?.channels.?(rig.h.ref));
    try testing.expectEqual(@as(u32, 96000), rig.h.ref.?.sample_rate.?(rig.h.ref));
}

test "a device registers one system and destroying it unregisters the system" {
    var rig: Rig = undefined;
    try rig.init(&.{});
    try rig.schedule.received(.register_system).times(1);
    rig.h.destroy.?(rig.h.ref);
    try rig.schedule.received(.unregister_system).times(1);
    rig.schedule.deinit();
}

test "a missing schedule, missing settings and a setting out of range are refused" {
    var schedule: zsub.For(abi_schedule.c.ke_schedule) = undefined;
    try schedule.init();
    defer schedule.deinit();
    var h: ad.ke_audio_device_handle = undefined;
    var empty = settings_schema.Fixed.init(&.{});
    var slow = settings_schema.Fixed.init(&.{.{ .key = ad.KE_AUDIO_DEVICE_SETTING_SAMPLE_RATE, .value = .{ .int = 1 } }});
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_device_none_create(null, 3, &empty.api, &h)));
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_device_none_create(schedule.api(), 3, null, &h)));
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_device_none_create(schedule.api(), 3, &slow.api, &h)));
    try testing.expect(h.ref == null and h.destroy == null);
}

test "nothing the library allocated is left behind" {
    try heap.expectNoLeaks();
}
