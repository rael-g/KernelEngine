//! The audio mixer over miniaudio's engine, which has no device of its own: the device it is given pulls the
//! mixed samples. A resource cache decides how long each loaded clip lives.

const std = @import("std");
const ma = @import("c");
const abi_audio_device = @import("abi_audio_device");
const abi_audio_ids = @import("abi_audio_ids");
const abi_audio_mixer = @import("abi_audio_mixer");
const abi_io = @import("abi_io");
const abi_resource_cache = @import("abi_resource_cache");
const abi_resource_cache_default_factory = @import("abi_resource_cache_default_factory");
const abi_result = @import("abi_result");
const pending_reads = @import("pending_reads");
const heap = @import("heap");
const gpa = heap.gpa;

const R = @import("result").Result(.{});
const log = std.log.scoped(.audio_mixer_miniaudio);

const am = abi_audio_mixer.c;
const Device = abi_audio_device.c.ke_audio_device;
const Result = abi_result.c.ke_result;
const ClipId = abi_audio_ids.c.ke_audio_clip;
const VoiceId = abi_audio_ids.c.ke_audio_voice;
const GroupId = abi_audio_ids.c.ke_audio_group;
const no_clip = abi_audio_ids.c.KE_AUDIO_CLIP_INVALID;
const no_voice = abi_audio_ids.c.KE_AUDIO_VOICE_INVALID;
const master = abi_audio_ids.c.KE_AUDIO_GROUP_MASTER;

/// One loaded clip, owned by `State.clips` until the cache drops its last reference. Every voice decodes from `bytes`.
const Clip = struct {
    bytes: []u8,
};

/// One playback. miniaudio keeps the address of `decoder` and `sound`, so it never moves. It holds a cache reference
/// on `clip`, whose bytes `decoder` reads.
const Voice = struct {
    clip: ClipId,
    group: GroupId,
    decoder: ma.ma_decoder,
    sound: ma.ma_sound,
};

/// One group under the master. miniaudio keeps the address of `node`, so it never moves. `volume` is what the group
/// goes back to when it is no longer muted.
const Group = struct {
    parent: GroupId,
    volume: f32 = 1,
    muted: bool = false,
    node: ma.ma_sound_group,
};

/// The state behind a mixer handle. The device's thread enters only through `fill`, which reads `engine`; miniaudio
/// orders that against the changes the other slots make to the engine's graph. `fading` holds the voices that were
/// stopped and are still heard, freed by the next call that finds their fade ended. The cache calls `dropClip`, which
/// reads `clips`, so the map outlives the cache.
const State = struct {
    api: am.ke_audio_mixer,
    io: *abi_io.c.ke_io,
    device: *Device,
    reads: pending_reads.Reads,
    engine: ma.ma_engine,
    clips: std.AutoHashMapUnmanaged(ClipId, *Clip) = .empty,
    voices: std.AutoHashMapUnmanaged(VoiceId, *Voice) = .empty,
    groups: std.AutoHashMapUnmanaged(GroupId, *Group) = .empty,
    fading: std.ArrayListUnmanaged(*Voice) = .empty,
    next_clip: ClipId = 1,
    next_voice: VoiceId = 1,
    next_group: GroupId = 1,
    master_volume: f32 = 1,
    master_muted: bool = false,
    cache: abi_resource_cache.c.ke_resource_cache_handle,
};

fn stateOf(self: ?*am.ke_audio_mixer) ?*State {
    const api = self orelse return null;
    return @ptrCast(@alignCast(api.handle));
}

/// The next free id of a counter that skips zero, which no clip, voice or group has.
fn take(next: *u32) u32 {
    const id = next.*;
    next.* = if (id == std.math.maxInt(u32)) 1 else id + 1;
    return id;
}

fn isGain(v: f32) bool {
    return std.math.isFinite(v) and v >= 0;
}

fn isPitch(v: f32) bool {
    return std.math.isFinite(v) and v > 0;
}

fn isPan(v: f32) bool {
    return v >= -1 and v <= 1;
}

/// The source the device pulls from, on the device's thread.
fn fill(user: ?*anyopaque, out: [*c]f32, frames: u32) callconv(.c) void {
    const s: *State = @ptrCast(@alignCast(user.?));
    var read: u64 = 0;
    _ = ma.ma_engine_read_pcm_frames(&s.engine, out, frames, &read);
    const width: usize = ma.ma_engine_get_channels(&s.engine);
    @memset(out[@as(usize, @intCast(read)) * width .. @as(usize, frames) * width], 0);
}

/// What the cache calls when the last reference to a clip goes.
fn dropClip(handle: abi_resource_cache.c.ke_resource_handle, ctx: ?*anyopaque) callconv(.c) void {
    const s: *State = @ptrCast(@alignCast(ctx.?));
    const kv = s.clips.fetchRemove(@intCast(handle)) orelse return;
    freeClip(kv.value);
}

fn freeClip(clip: *Clip) void {
    gpa.free(clip.bytes);
    gpa.destroy(clip);
}

fn unref(s: *State, clip: ClipId) void {
    _ = s.cache.ref.?.*.release.?(s.cache.ref, clip);
}

/// Detaches a voice from the engine, which waits for the device's thread to leave it, and frees it.
fn freeVoice(s: *State, v: *Voice) void {
    ma.ma_sound_uninit(&v.sound);
    _ = ma.ma_decoder_uninit(&v.decoder);
    unref(s, v.clip);
    gpa.destroy(v);
}

fn reapFaded(s: *State) void {
    var i: usize = 0;
    while (i < s.fading.items.len) {
        const v = s.fading.items[i];
        if (ma.ma_sound_is_playing(&v.sound) == ma.MA_TRUE) {
            i += 1;
            continue;
        }
        freeVoice(s, v);
        _ = s.fading.swapRemove(i);
    }
}

/// Slot `load_clip`.
fn loadClip(self: ?*am.ke_audio_mixer, path: ?[*:0]const u8, out_clip: ?*ClipId) callconv(.c) Result {
    const out = out_clip orelse return R.code(error.InvalidArgument);
    out.* = no_clip;
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    const name = std.mem.span(path orelse return R.code(error.InvalidArgument));
    out.* = load(s, name) catch |err| {
        if (err != error.Pending) log.warn("loading {s} failed: {t}", .{ name, err });
        return R.code(err);
    };
    return R.ok;
}

fn load(s: *State, path: [:0]const u8) R.Error!ClipId {
    const cache = s.cache.ref.?;
    var cached: abi_resource_cache.c.ke_resource_handle = undefined;
    if (cache.*.try_get_cached.?(cache, path.ptr, &cached)) return @intCast(cached);

    const file = s.reads.text(s.io, path.ptr) catch |err| {
        if (err == error.Pending) return err;
        s.reads.forget(path);
        return if (err == error.OutOfMemory) err else error.NotFound;
    };
    defer s.reads.forget(path);

    const clip = try gpa.create(Clip);
    clip.bytes = gpa.dupe(u8, file) catch {
        gpa.destroy(clip);
        return error.OutOfMemory;
    };
    errdefer freeClip(clip);

    var probe: ma.ma_decoder = undefined;
    const decoded = ma.ma_decoder_init_memory(clip.bytes.ptr, clip.bytes.len, null, &probe);
    if (decoded != ma.MA_SUCCESS) {
        log.warn("{s}: {s}", .{ path, ma.ma_result_description(decoded) });
        return error.NotFound;
    }
    _ = ma.ma_decoder_uninit(&probe);

    const id = take(&s.next_clip);
    try s.clips.put(gpa, id, clip);
    _ = cache.*.register_resource.?(cache, id);
    _ = cache.*.cache_insert.?(cache, path.ptr, id);
    return id;
}

/// Slot `unload_clip`.
fn unloadClip(self: ?*am.ke_audio_mixer, clip: ClipId) callconv(.c) void {
    const s = stateOf(self) orelse return;
    if (clip != no_clip) unref(s, clip);
}

/// Slot `voice_start`.
fn voiceStart(self: ?*am.ke_audio_mixer, desc: ?*const am.ke_audio_voice_desc, out_voice: ?*VoiceId) callconv(.c) Result {
    const out = out_voice orelse return R.code(error.InvalidArgument);
    out.* = no_voice;
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    const d = desc orelse return R.code(error.InvalidArgument);
    out.* = startVoice(s, d.*) catch |err| {
        log.warn("starting a voice of clip {d} failed: {t}", .{ d.clip, err });
        return R.code(err);
    };
    return R.ok;
}

fn startVoice(s: *State, d: am.ke_audio_voice_desc) R.Error!VoiceId {
    if (d.clip == no_clip or !isGain(d.volume) or !isPitch(d.pitch) or !isPan(d.pan) or !isGain(d.delay) or !isGain(d.fade_in)) return error.InvalidArgument;
    const clip = s.clips.get(d.clip) orelse return error.NotFound;
    const group = try groupNode(s, d.group);
    reapFaded(s);
    try s.voices.ensureUnusedCapacity(gpa, 1);
    try s.fading.ensureTotalCapacity(gpa, s.fading.items.len + s.voices.count() + 1);

    const v = try gpa.create(Voice);
    errdefer gpa.destroy(v);
    v.clip = d.clip;
    v.group = d.group;
    if (ma.ma_decoder_init_memory(clip.bytes.ptr, clip.bytes.len, null, &v.decoder) != ma.MA_SUCCESS) return error.General;
    errdefer _ = ma.ma_decoder_uninit(&v.decoder);
    if (ma.ma_sound_init_from_data_source(&s.engine, @ptrCast(&v.decoder), ma.MA_SOUND_FLAG_NO_SPATIALIZATION, group, &v.sound) != ma.MA_SUCCESS) return error.General;
    errdefer ma.ma_sound_uninit(&v.sound);

    ma.ma_sound_set_volume(&v.sound, d.volume);
    ma.ma_sound_set_pitch(&v.sound, d.pitch);
    ma.ma_sound_set_pan(&v.sound, d.pan);
    ma.ma_sound_set_looping(&v.sound, if (d.loop) ma.MA_TRUE else ma.MA_FALSE);
    const begins = ma.ma_engine_get_time_in_pcm_frames(&s.engine) + framesOf(s, d.delay);
    if (d.delay > 0) ma.ma_sound_set_start_time_in_pcm_frames(&v.sound, begins);
    if (d.fade_in > 0) ma.ma_sound_set_fade_start_in_pcm_frames(&v.sound, 0, 1, framesOf(s, d.fade_in), begins);
    if (ma.ma_sound_start(&v.sound) != ma.MA_SUCCESS) return error.General;

    const id = take(&s.next_voice);
    s.voices.putAssumeCapacity(id, v);
    _ = s.cache.ref.?.*.retain.?(s.cache.ref, d.clip);
    return id;
}

fn framesOf(s: *State, seconds: f32) u64 {
    return std.math.lossyCast(u64, @as(f64, seconds) * @as(f64, @floatFromInt(ma.ma_engine_get_sample_rate(&s.engine))));
}

/// Slot `voice_stop`. `startVoice` reserved the place in `fading`, so stopping never allocates.
fn voiceStop(self: ?*am.ke_audio_mixer, voice: VoiceId, fade_out: f32) callconv(.c) void {
    const s = stateOf(self) orelse return;
    const kv = s.voices.fetchRemove(voice) orelse return;
    const v = kv.value;
    reapFaded(s);
    if (isPitch(fade_out) and ma.ma_sound_is_playing(&v.sound) == ma.MA_TRUE) {
        _ = ma.ma_sound_stop_with_fade_in_pcm_frames(&v.sound, framesOf(s, fade_out));
        s.fading.appendAssumeCapacity(v);
        return;
    }
    freeVoice(s, v);
}

fn voiceOf(self: ?*am.ke_audio_mixer, voice: VoiceId) R.Error!*Voice {
    const s = stateOf(self) orelse return error.InvalidArgument;
    return s.voices.get(voice) orelse error.NotFound;
}

/// Slot `voice_playing`.
fn voicePlaying(self: ?*am.ke_audio_mixer, voice: VoiceId) callconv(.c) bool {
    const v = voiceOf(self, voice) catch return false;
    return ma.ma_sound_at_end(&v.sound) == ma.MA_FALSE;
}

/// Slot `voice_position`.
fn voicePosition(self: ?*am.ke_audio_mixer, voice: VoiceId, out_seconds: ?*f32) callconv(.c) Result {
    const out = out_seconds orelse return R.code(error.InvalidArgument);
    out.* = 0;
    const v = voiceOf(self, voice) catch |err| return R.code(err);
    if (ma.ma_sound_get_cursor_in_seconds(&v.sound, out) != ma.MA_SUCCESS) out.* = 0;
    return R.ok;
}

/// Slot `voice_set_volume`.
fn voiceSetVolume(self: ?*am.ke_audio_mixer, voice: VoiceId, volume: f32) callconv(.c) Result {
    if (!isGain(volume)) return R.code(error.InvalidArgument);
    const v = voiceOf(self, voice) catch |err| return R.code(err);
    ma.ma_sound_set_volume(&v.sound, volume);
    return R.ok;
}

/// Slot `voice_set_pitch`.
fn voiceSetPitch(self: ?*am.ke_audio_mixer, voice: VoiceId, pitch: f32) callconv(.c) Result {
    if (!isPitch(pitch)) return R.code(error.InvalidArgument);
    const v = voiceOf(self, voice) catch |err| return R.code(err);
    ma.ma_sound_set_pitch(&v.sound, pitch);
    return R.ok;
}

/// Slot `voice_set_pan`.
fn voiceSetPan(self: ?*am.ke_audio_mixer, voice: VoiceId, pan: f32) callconv(.c) Result {
    if (!isPan(pan)) return R.code(error.InvalidArgument);
    const v = voiceOf(self, voice) catch |err| return R.code(err);
    ma.ma_sound_set_pan(&v.sound, pan);
    return R.ok;
}

/// Slot `voice_set_group`.
fn voiceSetGroup(self: ?*am.ke_audio_mixer, voice: VoiceId, group: GroupId) callconv(.c) Result {
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    const v = s.voices.get(voice) orelse return R.code(error.NotFound);
    const node = groupNode(s, group) catch |err| return R.code(err);
    attach(s, &v.sound, node);
    v.group = group;
    return R.ok;
}

/// The miniaudio group of an id, null for the master, which is the engine itself.
fn groupNode(s: *State, group: GroupId) R.Error!?*ma.ma_sound_group {
    if (group == master) return null;
    const g = s.groups.get(group) orelse return error.NotFound;
    return &g.node;
}

fn attach(s: *State, sound: *ma.ma_sound, group: ?*ma.ma_sound_group) void {
    const target: ?*anyopaque = if (group) |g| @ptrCast(g) else ma.ma_engine_get_endpoint(&s.engine);
    _ = ma.ma_node_attach_output_bus(@ptrCast(sound), 0, target, 0);
}

/// Slot `group_create`.
fn groupCreate(self: ?*am.ke_audio_mixer, parent: GroupId, out_group: ?*GroupId) callconv(.c) Result {
    const out = out_group orelse return R.code(error.InvalidArgument);
    out.* = master;
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    out.* = createGroup(s, parent) catch |err| {
        log.warn("creating a group under {d} failed: {t}", .{ parent, err });
        return R.code(err);
    };
    return R.ok;
}

fn createGroup(s: *State, parent: GroupId) R.Error!GroupId {
    const above = try groupNode(s, parent);
    try s.groups.ensureUnusedCapacity(gpa, 1);
    const g = try gpa.create(Group);
    errdefer gpa.destroy(g);
    g.* = .{ .parent = parent, .node = undefined };
    if (ma.ma_sound_group_init(&s.engine, ma.MA_SOUND_FLAG_NO_SPATIALIZATION, above, &g.node) != ma.MA_SUCCESS) return error.General;
    const id = take(&s.next_group);
    s.groups.putAssumeCapacity(id, g);
    return id;
}

/// Slot `group_destroy`. A voice still fading through the group moves up with the others.
fn groupDestroy(self: ?*am.ke_audio_mixer, group: GroupId) callconv(.c) void {
    const s = stateOf(self) orelse return;
    const kv = s.groups.fetchRemove(group) orelse return;
    const g = kv.value;
    const above = groupNode(s, g.parent) catch null;
    var voices = s.voices.valueIterator();
    while (voices.next()) |v| moveUp(s, v.*, group, g.parent, above);
    for (s.fading.items) |v| moveUp(s, v, group, g.parent, above);
    var groups = s.groups.valueIterator();
    while (groups.next()) |child| if (child.*.parent == group) {
        attach(s, &child.*.node, above);
        child.*.parent = g.parent;
    };
    ma.ma_sound_group_uninit(&g.node);
    gpa.destroy(g);
}

fn moveUp(s: *State, v: *Voice, from: GroupId, to: GroupId, node: ?*ma.ma_sound_group) void {
    if (v.group != from) return;
    attach(s, &v.sound, node);
    v.group = to;
}

/// Slot `group_set_parent`.
fn groupSetParent(self: ?*am.ke_audio_mixer, group: GroupId, parent: GroupId) callconv(.c) Result {
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    if (group == master) return R.code(error.InvalidArgument);
    const g = s.groups.get(group) orelse return R.code(error.NotFound);
    const above = groupNode(s, parent) catch |err| return R.code(err);
    var up = parent;
    while (up != master) : (up = s.groups.get(up).?.parent) if (up == group) return R.code(error.InvalidArgument);
    attach(s, &g.node, above);
    g.parent = parent;
    return R.ok;
}

/// Slot `group_set_volume`.
fn groupSetVolume(self: ?*am.ke_audio_mixer, group: GroupId, volume: f32) callconv(.c) Result {
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    if (!isGain(volume)) return R.code(error.InvalidArgument);
    if (group == master) s.master_volume = volume else (s.groups.get(group) orelse return R.code(error.NotFound)).volume = volume;
    applyGain(s, group);
    return R.ok;
}

/// Slot `group_set_muted`.
fn groupSetMuted(self: ?*am.ke_audio_mixer, group: GroupId, muted: bool) callconv(.c) Result {
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    if (group == master) s.master_muted = muted else (s.groups.get(group) orelse return R.code(error.NotFound)).muted = muted;
    applyGain(s, group);
    return R.ok;
}

fn applyGain(s: *State, group: GroupId) void {
    if (group == master) {
        _ = ma.ma_engine_set_volume(&s.engine, if (s.master_muted) 0 else s.master_volume);
        return;
    }
    const g = s.groups.get(group) orelse return;
    ma.ma_sound_group_set_volume(&g.node, if (g.muted) 0 else g.volume);
}

/// The handle's `destroy`. The device stops pulling first, so nothing reads the engine while it is taken apart.
fn destroy(self: ?*am.ke_audio_mixer) callconv(.c) void {
    const s = stateOf(self) orelse return;
    s.device.stop.?(s.device);
    var voices = s.voices.valueIterator();
    while (voices.next()) |v| freeVoice(s, v.*);
    s.voices.deinit(gpa);
    for (s.fading.items) |v| freeVoice(s, v);
    s.fading.deinit(gpa);
    var groups = s.groups.valueIterator();
    while (groups.next()) |g| {
        ma.ma_sound_group_uninit(&g.*.node);
        gpa.destroy(g.*);
    }
    s.groups.deinit(gpa);
    s.cache.destroy.?(s.cache.ref);
    s.clips.deinit(gpa);
    ma.ma_engine_uninit(&s.engine);
    s.reads.deinit(s.io);
    gpa.destroy(s);
}

pub export fn ke_audio_mixer_miniaudio_create(io: ?*abi_io.c.ke_io, device: ?*Device, out_mixer: ?*am.ke_audio_mixer_handle) callconv(.c) Result {
    const out = out_mixer orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    if (io == null or device == null) return R.code(error.InvalidArgument);
    out.* = create(io.?, device.?) catch |err| {
        log.warn("creating the audio mixer failed: {t}", .{err});
        return R.code(err);
    };
    return R.ok;
}

fn create(io: *abi_io.c.ke_io, device: *Device) R.Error!am.ke_audio_mixer_handle {
    const s = try gpa.create(State);
    errdefer gpa.destroy(s);
    s.* = .{
        .api = .{
            .handle = s,
            .load_clip = loadClip,
            .unload_clip = unloadClip,
            .voice_start = voiceStart,
            .voice_stop = voiceStop,
            .voice_playing = voicePlaying,
            .voice_position = voicePosition,
            .voice_set_volume = voiceSetVolume,
            .voice_set_pitch = voiceSetPitch,
            .voice_set_pan = voiceSetPan,
            .voice_set_group = voiceSetGroup,
            .group_create = groupCreate,
            .group_destroy = groupDestroy,
            .group_set_parent = groupSetParent,
            .group_set_volume = groupSetVolume,
            .group_set_muted = groupSetMuted,
        },
        .io = io,
        .device = device,
        .reads = .{ .gpa = gpa },
        .engine = undefined,
        .cache = undefined,
    };

    var config = ma.ma_engine_config_init();
    config.noDevice = ma.MA_TRUE;
    config.channels = device.channels.?(device);
    config.sampleRate = device.sample_rate.?(device);
    const started = ma.ma_engine_init(&config, &s.engine);
    if (started != ma.MA_SUCCESS) {
        log.warn("the engine did not start: {s}", .{ma.ma_result_description(started)});
        return error.General;
    }
    errdefer ma.ma_engine_uninit(&s.engine);
    try R.check(abi_resource_cache_default_factory.c.ke_resource_cache_create(&dropClip, s, &s.cache));
    errdefer s.cache.destroy.?(s.cache.ref);
    try R.check(device.start.?(device, fill, s));
    return .{ .ref = &s.api, .destroy = destroy };
}

const testing = std.testing;
const zsub = @import("zsub");

var served: ?[]const u8 = null;
var request_token: u8 = 0;

fn readServed(args: zsub.For(abi_io.c.ke_io).Args(.read_file)) abi_result.c.ke_result {
    args[2].?.* = @ptrCast(&request_token);
    return R.ok;
}

fn waitServed(args: zsub.For(abi_io.c.ke_io).Args(.wait)) abi_result.c.ke_result {
    const bytes = served orelse return R.code(error.NotFound);
    if (args[2]) |out| {
        out.* = std.mem.zeroes(abi_io.c.ke_io_result);
        out.bytes = @constCast(bytes.ptr);
        out.size = bytes.len;
    }
    return R.ok;
}

var wait_refused = false;

fn waitUnlessRefused(args: zsub.For(abi_io.c.ke_io).Args(.wait)) abi_result.c.ke_result {
    if (wait_refused) return R.code(error.NotSupported);
    return waitServed(args);
}

fn freeServed(_: zsub.For(abi_io.c.ke_io).Args(.free_bytes)) void {}

var served_io: zsub.For(abi_io.c.ke_io) = undefined;
var served_io_ready = false;

fn serving(bytes: ?[]const u8) !*abi_io.c.ke_io {
    served = bytes;
    if (!served_io_ready) {
        try served_io.init();
        _ = served_io.when(.read_file).does(readServed);
        _ = served_io.when(.wait).does(waitServed);
        _ = served_io.when(.free_bytes).does(freeServed);
        served_io_ready = true;
    }
    return served_io.api();
}

/// A device that pulls only when a test asks it to.
const Pulled = struct {
    const rate = 1000;
    const width = 2;

    var api: Device = .{ .handle = null, .sample_rate = sampleRate, .channels = channels, .start = start, .stop = stop };
    var source: abi_audio_device.c.ke_audio_fill_fn = null;
    var user: ?*anyopaque = null;
    var stops: usize = 0;
    var refuses = false;
    var samples: [4096 * width]f32 = undefined;

    fn sampleRate(_: [*c]Device) callconv(.c) u32 {
        return rate;
    }

    fn channels(_: [*c]Device) callconv(.c) u32 {
        return width;
    }

    fn start(_: [*c]Device, given: abi_audio_device.c.ke_audio_fill_fn, ctx: ?*anyopaque) callconv(.c) Result {
        if (refuses) return R.code(error.General);
        source = given;
        user = ctx;
        return R.ok;
    }

    fn stop(_: [*c]Device) callconv(.c) void {
        source = null;
        stops += 1;
    }

    /// The loudest sample of the next `seconds` in each channel.
    fn hear(seconds: f32) [width]f32 {
        const frames: usize = @intFromFloat(seconds * rate);
        @memset(samples[0 .. frames * width], 9);
        source.?(user, &samples[0], @intCast(frames));
        var peak = [_]f32{0} ** width;
        for (samples[0 .. frames * width], 0..) |v, i| peak[i % width] = @max(peak[i % width], @abs(v));
        return peak;
    }
};

/// A second of a constant half-scale sample, at the rate of `Pulled`.
const tone = blk: {
    @setEvalBranchQuota(10_000);
    const count = Pulled.rate;
    var file: [44 + count * 2]u8 = undefined;
    @memcpy(file[0..4], "RIFF");
    std.mem.writeInt(u32, file[4..8], 36 + count * 2, .little);
    @memcpy(file[8..16], "WAVEfmt ");
    std.mem.writeInt(u32, file[16..20], 16, .little);
    std.mem.writeInt(u16, file[20..22], 1, .little);
    std.mem.writeInt(u16, file[22..24], 1, .little);
    std.mem.writeInt(u32, file[24..28], Pulled.rate, .little);
    std.mem.writeInt(u32, file[28..32], Pulled.rate * 2, .little);
    std.mem.writeInt(u16, file[32..34], 2, .little);
    std.mem.writeInt(u16, file[34..36], 16, .little);
    @memcpy(file[36..40], "data");
    std.mem.writeInt(u32, file[40..44], count * 2, .little);
    for (0..count) |i| std.mem.writeInt(i16, file[44 + i * 2 ..][0..2], 16384, .little);
    break :blk file;
};

/// A mixer over the pulled device and an io that serves `tone`.
const Rig = struct {
    h: am.ke_audio_mixer_handle,
    m: *am.ke_audio_mixer,

    fn init() !Rig {
        Pulled.stops = 0;
        var h: am.ke_audio_mixer_handle = undefined;
        try R.check(ke_audio_mixer_miniaudio_create(try serving(&tone), &Pulled.api, &h));
        return .{ .h = h, .m = h.ref.? };
    }

    fn deinit(r: Rig) void {
        r.h.destroy.?(r.h.ref);
        served = null;
    }

    fn clip(r: Rig) !ClipId {
        var id: ClipId = no_clip;
        try R.check(r.m.load_clip.?(r.m, "tone.wav", &id));
        return id;
    }

    fn start(r: Rig, desc: am.ke_audio_voice_desc) !VoiceId {
        var id: VoiceId = no_voice;
        try R.check(r.m.voice_start.?(r.m, &desc, &id));
        return id;
    }

    fn playing(r: Rig, voice: VoiceId) bool {
        return r.m.voice_playing.?(r.m, voice);
    }

    fn group(r: Rig, parent: GroupId) !GroupId {
        var id: GroupId = master;
        try R.check(r.m.group_create.?(r.m, parent, &id));
        return id;
    }
};

fn plain(clip: ClipId) am.ke_audio_voice_desc {
    return .{ .clip = clip, .group = master, .volume = 1, .pitch = 1, .pan = 0, .delay = 0, .fade_in = 0, .loop = false };
}

test "a mixer missing its io or its device is refused, and one whose device does not start leaves nothing" {
    var h: am.ke_audio_mixer_handle = undefined;
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_mixer_miniaudio_create(null, &Pulled.api, &h)));
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_mixer_miniaudio_create(try serving(null), null, &h)));
    Pulled.refuses = true;
    defer Pulled.refuses = false;
    try testing.expectError(error.General, R.check(ke_audio_mixer_miniaudio_create(try serving(null), &Pulled.api, &h)));
    try testing.expect(h.ref == null and h.destroy == null);
}

test "destroying the mixer stops the device, with voices and groups alive" {
    const r = try Rig.init();
    const g = try r.group(master);
    var desc = plain(try r.clip());
    desc.group = g;
    const v = try r.start(desc);
    _ = try r.start(desc);
    _ = Pulled.hear(0.01);
    r.m.voice_stop.?(r.m, v, 5);
    r.deinit();
    try testing.expectEqual(@as(usize, 1), Pulled.stops);
}

test "with no voice the device is given silence" {
    const r = try Rig.init();
    defer r.deinit();
    try testing.expectEqual([2]f32{ 0, 0 }, Pulled.hear(0.1));
}

test "a path that is loading is pending and a later call collects it" {
    const r = try Rig.init();
    defer r.deinit();
    _ = served_io.when(.wait).does(waitUnlessRefused);
    var id: ClipId = 1;
    wait_refused = true;
    try testing.expectError(error.Pending, R.check(r.m.load_clip.?(r.m, "late.wav", &id)));
    try testing.expectEqual(@as(ClipId, no_clip), id);
    wait_refused = false;
    try R.check(r.m.load_clip.?(r.m, "late.wav", &id));
    try testing.expect(id != no_clip);
}

test "a null path is refused, and a file that is missing or is not audio is not found" {
    const r = try Rig.init();
    defer r.deinit();
    var id: ClipId = 1;
    try testing.expectError(error.InvalidArgument, R.check(r.m.load_clip.?(r.m, null, &id)));
    served = null;
    try testing.expectError(error.NotFound, R.check(r.m.load_clip.?(r.m, "missing.wav", &id)));
    served = "not a sound";
    try testing.expectError(error.NotFound, R.check(r.m.load_clip.?(r.m, "noise.wav", &id)));
    try testing.expectEqual(@as(ClipId, no_clip), id);
}

test "an Ogg Vorbis file is heard for as long as it lasts" {
    const r = try Rig.init();
    defer r.deinit();
    served = @embedFile("tone.ogg");
    const v = try r.start(plain(try r.clip()));
    try testing.expect(Pulled.hear(0.4)[0] > 0.05);
    try testing.expect(r.playing(v));
    _ = Pulled.hear(0.2);
    try testing.expect(!r.playing(v));
}

test "a path loaded twice is one clip, gone with its last reference and its last voice" {
    const r = try Rig.init();
    defer r.deinit();
    const id = try r.clip();
    try testing.expectEqual(id, try r.clip());
    r.m.unload_clip.?(r.m, id);
    const v = try r.start(plain(id));
    r.m.unload_clip.?(r.m, id);
    try testing.expect(r.playing(v));
    try testing.expect(Pulled.hear(0.1)[0] > 0.4);
    r.m.voice_stop.?(r.m, v, 0);
    var again: VoiceId = 1;
    try testing.expectError(error.NotFound, R.check(r.m.voice_start.?(r.m, &plain(id), &again)));
    try testing.expectEqual(@as(VoiceId, no_voice), again);
}

test "a voice ends when its clip has been heard whole, and a looping one goes on" {
    const r = try Rig.init();
    defer r.deinit();
    const id = try r.clip();
    const once = try r.start(plain(id));
    var desc = plain(id);
    desc.loop = true;
    const forever = try r.start(desc);
    _ = Pulled.hear(0.5);
    try testing.expect(r.playing(once));
    var at: f32 = 0;
    try R.check(r.m.voice_position.?(r.m, once, &at));
    try testing.expect(at >= 0.5 and at < 1);
    _ = Pulled.hear(1);
    try testing.expect(!r.playing(once));
    try testing.expect(r.playing(forever));
}

test "a delayed voice plays from its start and is heard after the delay" {
    const r = try Rig.init();
    defer r.deinit();
    var desc = plain(try r.clip());
    desc.delay = 0.5;
    const v = try r.start(desc);
    try testing.expectEqual(@as(f32, 0), Pulled.hear(0.4)[0]);
    try testing.expect(r.playing(v));
    try testing.expect(Pulled.hear(0.4)[0] > 0.4);
    _ = Pulled.hear(1);
    try testing.expect(!r.playing(v));
}

test "a voice fades in, and one stopped with a fade is unknown at once and heard until it ends" {
    const r = try Rig.init();
    defer r.deinit();
    var desc = plain(try r.clip());
    desc.loop = true;
    desc.fade_in = 1;
    const v = try r.start(desc);
    try testing.expect(Pulled.hear(0.1)[0] < 0.1);
    _ = Pulled.hear(1);
    try testing.expect(Pulled.hear(0.1)[0] > 0.4);
    r.m.voice_stop.?(r.m, v, 0.5);
    try testing.expect(!r.playing(v));
    try testing.expect(Pulled.hear(0.1)[0] > 0.3);
    _ = Pulled.hear(1);
    try testing.expectEqual(@as(f32, 0), Pulled.hear(0.1)[0]);
    _ = try r.start(desc);
    try testing.expectEqual(@as(usize, 0), stateOf(r.m).?.fading.items.len);
}

test "volume, pitch and pan change while a voice is heard" {
    const r = try Rig.init();
    defer r.deinit();
    const v = try r.start(plain(try r.clip()));
    try R.check(r.m.voice_set_volume.?(r.m, v, 0.5));
    _ = Pulled.hear(0.05);
    const half = Pulled.hear(0.05)[0];
    try testing.expect(half > 0.2 and half < 0.3);
    try R.check(r.m.voice_set_pan.?(r.m, v, -1));
    _ = Pulled.hear(0.05);
    const left = Pulled.hear(0.05);
    try testing.expect(left[0] > 0.2 and left[1] < 0.01);
    try R.check(r.m.voice_set_pitch.?(r.m, v, 4));
    _ = Pulled.hear(0.3);
    try testing.expect(!r.playing(v));
}

test "a group scales and silences what is heard through it, down from the master" {
    const r = try Rig.init();
    defer r.deinit();
    const music = try r.group(master);
    const drums = try r.group(music);
    var desc = plain(try r.clip());
    desc.loop = true;
    desc.group = drums;
    _ = try r.start(desc);
    try R.check(r.m.group_set_volume.?(r.m, music, 0.5));
    _ = Pulled.hear(0.05);
    const half = Pulled.hear(0.05)[0];
    try testing.expect(half > 0.2 and half < 0.3);
    try R.check(r.m.group_set_muted.?(r.m, music, true));
    try R.check(r.m.group_set_volume.?(r.m, music, 1));
    _ = Pulled.hear(0.05);
    try testing.expect(Pulled.hear(0.05)[0] < 0.01);
    try R.check(r.m.group_set_muted.?(r.m, music, false));
    _ = Pulled.hear(0.05);
    try testing.expect(Pulled.hear(0.05)[0] > 0.4);
    try R.check(r.m.group_set_muted.?(r.m, master, true));
    _ = Pulled.hear(0.05);
    try testing.expect(Pulled.hear(0.05)[0] < 0.01);
}

test "a destroyed group gives its voices and its groups to its parent" {
    const r = try Rig.init();
    defer r.deinit();
    const outer = try r.group(master);
    const inner = try r.group(outer);
    var desc = plain(try r.clip());
    desc.loop = true;
    desc.group = outer;
    const a = try r.start(desc);
    desc.group = inner;
    const b = try r.start(desc);
    r.m.group_destroy.?(r.m, outer);
    const s = stateOf(r.m).?;
    try testing.expectEqual(@as(GroupId, master), s.voices.get(a).?.group);
    try testing.expectEqual(@as(GroupId, master), s.groups.get(inner).?.parent);
    try testing.expect(Pulled.hear(0.05)[0] > 0.9);
    r.m.voice_stop.?(r.m, a, 0);
    try testing.expect(Pulled.hear(0.05)[0] > 0.4);
    try R.check(r.m.voice_set_group.?(r.m, b, master));
    r.m.group_destroy.?(r.m, inner);
    try testing.expect(Pulled.hear(0.05)[0] > 0.4);
}

test "a group is not moved under itself or its own descendants" {
    const r = try Rig.init();
    defer r.deinit();
    const outer = try r.group(master);
    const inner = try r.group(outer);
    try testing.expectError(error.InvalidArgument, R.check(r.m.group_set_parent.?(r.m, outer, inner)));
    try testing.expectError(error.InvalidArgument, R.check(r.m.group_set_parent.?(r.m, outer, outer)));
    try testing.expectError(error.InvalidArgument, R.check(r.m.group_set_parent.?(r.m, master, outer)));
    try testing.expectError(error.NotFound, R.check(r.m.group_set_parent.?(r.m, inner, 99)));
    try R.check(r.m.group_set_parent.?(r.m, inner, master));
}

test "values out of range and unknown ids are refused" {
    const r = try Rig.init();
    defer r.deinit();
    const id = try r.clip();
    var v: VoiceId = 1;
    try testing.expectError(error.InvalidArgument, R.check(r.m.voice_start.?(r.m, null, &v)));
    inline for (.{ .{ "volume", -1 }, .{ "pitch", 0 }, .{ "pan", 2 }, .{ "delay", std.math.nan(f32) }, .{ "fade_in", std.math.inf(f32) } }) |bad| {
        var desc = plain(id);
        @field(desc, bad[0]) = bad[1];
        try testing.expectError(error.InvalidArgument, R.check(r.m.voice_start.?(r.m, &desc, &v)));
        try testing.expectEqual(@as(VoiceId, no_voice), v);
    }
    var lost = plain(id);
    lost.group = 99;
    try testing.expectError(error.NotFound, R.check(r.m.voice_start.?(r.m, &lost, &v)));
    try testing.expectError(error.NotFound, R.check(r.m.voice_set_volume.?(r.m, 99, 1)));
    try testing.expectError(error.NotFound, R.check(r.m.group_set_volume.?(r.m, 99, 1)));
    r.m.voice_stop.?(r.m, no_voice, 0);
    r.m.unload_clip.?(r.m, no_clip);
    r.m.group_destroy.?(r.m, master);
}

test "slots refuse a null mixer" {
    var id: u32 = 1;
    try testing.expectError(error.InvalidArgument, R.check(loadClip(null, "tone.wav", &id)));
    try testing.expectError(error.InvalidArgument, R.check(voiceStart(null, &plain(1), &id)));
    try testing.expectError(error.InvalidArgument, R.check(groupCreate(null, master, &id)));
    try testing.expect(!voicePlaying(null, 1));
    voiceStop(null, 1, 0);
    destroy(null);
}
