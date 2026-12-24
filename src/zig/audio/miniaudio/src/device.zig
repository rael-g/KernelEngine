//! The audio device over miniaudio's playback output, which calls the source on the thread miniaudio
//! starts for it.

const std = @import("std");
const ma = @import("c");
const abi_audio_device = @import("abi_audio_device");
const abi_result = @import("abi_result");
const abi_settings = @import("abi_settings");
const settings_schema = @import("settings_schema");
const heap = @import("heap");

const R = @import("result").Result(.{});
const log = std.log.scoped(.audio_device_miniaudio);
const ad = abi_audio_device.c;
const Result = abi_result.c.ke_result;

const Settings = struct {
    channels: u32 = 2,
    sample_rate: u32 = 48000,

    pub const ranges = .{ .channels = .{ 1, 32 }, .sample_rate = .{ 8000, 384000 } };
};

/// The state behind a device handle. miniaudio keeps the address of `output` and of the state, so neither moves.
/// `fill` and `user` are written only while the output is stopped, which is when no other thread reads them.
const State = struct {
    api: ad.ke_audio_device,
    output: ma.ma_device,
    fill: ad.ke_audio_fill_fn = null,
    user: ?*anyopaque = null,
};

fn stateOf(self: ?*ad.ke_audio_device) ?*State {
    const api = self orelse return null;
    return @ptrCast(@alignCast(api.handle));
}

/// What miniaudio calls on its thread for the next samples.
fn pull(output: [*c]ma.ma_device, out: ?*anyopaque, _: ?*const anyopaque, frames: ma.ma_uint32) callconv(.c) void {
    const s: *State = @ptrCast(@alignCast(output.*.pUserData));
    const fill = s.fill orelse return;
    fill(s.user, @ptrCast(@alignCast(out)), frames);
}

/// Slot `sample_rate`.
fn sampleRate(self: ?*ad.ke_audio_device) callconv(.c) u32 {
    return (stateOf(self) orelse return 0).output.sampleRate;
}

/// Slot `channels`.
fn channels(self: ?*ad.ke_audio_device) callconv(.c) u32 {
    return (stateOf(self) orelse return 0).output.playback.channels;
}

/// Slot `start`.
fn start(self: ?*ad.ke_audio_device, fill: ad.ke_audio_fill_fn, user: ?*anyopaque) callconv(.c) Result {
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    if (fill == null) return R.code(error.InvalidArgument);
    if (s.fill != null) return R.code(error.AlreadyExists);
    s.fill = fill;
    s.user = user;
    const started = ma.ma_device_start(&s.output);
    if (started == ma.MA_SUCCESS) return R.ok;
    s.fill = null;
    log.warn("the output did not start: {s}", .{ma.ma_result_description(started)});
    return R.code(error.General);
}

/// Slot `stop`. miniaudio returns once its thread has left the callback.
fn stop(self: ?*ad.ke_audio_device) callconv(.c) void {
    const s = stateOf(self) orelse return;
    if (s.fill == null) return;
    _ = ma.ma_device_stop(&s.output);
    s.fill = null;
}

/// The handle's `destroy`.
fn destroy(self: ?*ad.ke_audio_device) callconv(.c) void {
    const s = stateOf(self) orelse return;
    ma.ma_device_uninit(&s.output);
    heap.gpa.destroy(s);
}

pub export fn ke_audio_device_miniaudio_create(settings: ?*abi_settings.c.ke_settings, out_device: ?*ad.ke_audio_device_handle) callconv(.c) Result {
    const out = out_device orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    out.* = create(settings orelse return R.code(error.InvalidArgument)) catch |err| {
        log.warn("creating the audio device failed: {t}", .{err});
        return R.code(err);
    };
    return R.ok;
}

fn create(settings: *abi_settings.c.ke_settings) R.Error!ad.ke_audio_device_handle {
    const given = try settings_schema.read(Settings, settings);
    const s = try heap.gpa.create(State);
    errdefer heap.gpa.destroy(s);
    s.* = .{
        .api = .{ .handle = s, .sample_rate = sampleRate, .channels = channels, .start = start, .stop = stop },
        .output = undefined,
    };
    var config = ma.ma_device_config_init(ma.ma_device_type_playback);
    config.playback.format = ma.ma_format_f32;
    config.playback.channels = given.channels;
    config.sampleRate = given.sample_rate;
    config.dataCallback = pull;
    config.pUserData = s;
    const opened = ma.ma_device_init(null, &config, &s.output);
    if (opened != ma.MA_SUCCESS) {
        log.warn("no output opened: {s}", .{ma.ma_result_description(opened)});
        return error.General;
    }
    return .{ .ref = &s.api, .destroy = destroy };
}

const testing = std.testing;

test "a null settings, an unknown key and a rate out of range are refused and leave the handle zeroed" {
    var h: ad.ke_audio_device_handle = undefined;
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_device_miniaudio_create(null, &h)));
    var unknown = settings_schema.Fixed.init(&.{.{ .key = "speakers", .value = .{ .int = 2 } }});
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_device_miniaudio_create(&unknown.api, &h)));
    var slow = settings_schema.Fixed.init(&.{.{ .key = ad.KE_AUDIO_DEVICE_SETTING_SAMPLE_RATE, .value = .{ .int = 1 } }});
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_device_miniaudio_create(&slow.api, &h)));
    try testing.expect(h.ref == null and h.destroy == null);
}

test "slots refuse a null device" {
    try testing.expectEqual(@as(u32, 0), sampleRate(null));
    try testing.expectEqual(@as(u32, 0), channels(null));
    try testing.expectError(error.InvalidArgument, R.check(start(null, null, null)));
    stop(null);
    destroy(null);
}
