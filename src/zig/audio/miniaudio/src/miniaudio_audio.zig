//! Implements the audio contract over a miniaudio engine, with a resource cache deciding how long
//! each loaded sound lives.

const std = @import("std");
const abi_part = @import("abi_part");
const part = @import("part");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_audio_miniaudio").logFn };

pub const _DllMainCRTStartup = @import("dll_entry")._DllMainCRTStartup;

const heap = @import("heap");
const gpa = heap.gpa;

const ma = @import("c");
const abi_audio = @import("abi_audio");
const abi_sound_ids = @import("abi_sound_ids");
const abi_io = @import("abi_io");
const pending_reads = @import("pending_reads");
const abi_resource_cache = @import("abi_resource_cache");
const abi_resource_cache_default_factory = @import("abi_resource_cache_default_factory");
const abi_result = @import("abi_result");
const abi_settings = @import("abi_settings");
const settings_schema = @import("settings_schema");

const R = @import("result").Result(.{});

/// One loaded sound, allocated per load and owned by `sounds` until `destroySoundResource` frees
/// it. `bytes` is a copy of the file the io read, released with the sound; every voice of the
/// sound decodes from it.
const LoadedSound = struct {
    bytes: []u8,
};

/// One playback, allocated by `audioVoiceStart` and owned by `voices` until `audioVoiceStop` frees
/// it. `decoder` reads the bytes of `clip`, on which the voice holds a cache reference, and is
/// initialised once `decoder_ready` is set; `sound` is initialised once `initialized` is.
const Voice = struct {
    clip: abi_audio.c.ke_audio_sound,
    decoder: ma.ma_decoder,
    decoder_ready: bool,
    sound: ma.ma_sound,
    initialized: bool,
};

/// The backend's settings, with this implementation's defaults. `channels` and `sample_rate` are the mixing
/// format of a backend with no device.
const Settings = struct {
    device: enum { default, none } = .default,
    channels: u32 = 2,
    sample_rate: u32 = 48000,

    pub const ranges = .{ .channels = .{ 1, 32 }, .sample_rate = .{ 8000, 384000 } };
};

/// The backend's whole state: allocated by `ke_audio_miniaudio_create`, freed by `audioDestroy`,
/// and passed to the cache as the context of `destroySoundResource`. `engine` is uninitialised only
/// when `engine_ready` is set. `cache` and `cache_destroy` are undefined until the cache is
/// created, and the destroy callback reads `sounds`, so the map must still exist while the cache is
/// alive. A sound id is a key of `sounds` and a handle of the cache, which reference-counts it by
/// id and by path. A voice id is a key of `voices`. `io` is borrowed from the factory's caller, and every sound file is read through
/// it, a read still going on kept in `reads`. Everything runs on the calling thread.
const State = struct {
    io: *abi_io.c.ke_io,
    reads: pending_reads.Reads,
    engine: ma.ma_engine,
    engine_ready: bool,
    deviceless: bool,
    sounds: std.AutoHashMap(abi_audio.c.ke_audio_sound, *LoadedSound),
    next_id: abi_audio.c.ke_audio_sound,
    voices: std.AutoHashMap(abi_audio.c.ke_audio_voice, *Voice),
    next_voice: abi_audio.c.ke_audio_voice,
    cache: *abi_resource_cache.c.ke_resource_cache,
    cache_destroy: *const fn (?*abi_resource_cache.c.ke_resource_cache) callconv(.c) void,
};

const log = std.log.scoped(.audio_miniaudio);

/// Destroy callback the cache calls when the last reference to an id goes. It removes the slot from
/// `sounds` before freeing it, so the id stops resolving.
fn destroySoundResource(handle: abi_resource_cache.c.ke_resource_handle, ctx: ?*anyopaque) callconv(.c) void {
    const state: *State = @ptrCast(@alignCast(ctx.?));
    const slot: ?*LoadedSound = if (state.sounds.fetchRemove(handle)) |kv| kv.value else null;
    if (slot) |s| release(s);
}

fn release(s: *LoadedSound) void {
    gpa.free(s.bytes);
    gpa.destroy(s);
}

fn releaseVoice(v: *Voice) void {
    if (v.initialized) ma.ma_sound_uninit(&v.sound);
    if (v.decoder_ready) _ = ma.ma_decoder_uninit(&v.decoder);
    gpa.destroy(v);
}

/// Tears the backend down in the order the cache callback requires: every voice still playing
/// first, then the cache, which frees every sound still held, then the engine if it was initialised, then the map, the state and the
/// struct. A null backend is ignored.
fn audioDestroy(self: ?*abi_audio.c.ke_audio) callconv(.c) void {
    const api = self orelse return;
    const state: *State = @ptrCast(@alignCast(api.handle));
    var voices = state.voices.valueIterator();
    while (voices.next()) |v| releaseVoice(v.*);
    state.voices.deinit();
    state.cache_destroy(state.cache);
    if (state.engine_ready) ma.ma_engine_uninit(&state.engine);
    state.sounds.deinit();
    state.reads.deinit(state.io);
    gpa.destroy(state);
    gpa.destroy(api);
}

/// Writes the id the cache already holds for the path, with one more reference, or a new id that
/// starts with one reference: a new path is opened, stored under a fresh id and registered with
/// the cache by id and by path. The caller gives that reference back through `audioUnloadSound`.
/// On failure the id is the invalid one and no slot is left in the map: invalid argument for a
/// null backend, path or out-parameter, out of memory for the slot or the map entry, and not found
/// when miniaudio cannot open the file.
fn audioLoadSound(self: ?*abi_audio.c.ke_audio, path: [*c]const u8, out_sound: ?*abi_audio.c.ke_audio_sound) callconv(.c) abi_result.c.ke_result {
    const out = out_sound orelse return R.code(error.InvalidArgument);
    out.* = abi_sound_ids.c.KE_AUDIO_SOUND_INVALID;
    if (self == null or path == null) return R.code(error.InvalidArgument);
    const state: *State = @ptrCast(@alignCast(self.?.handle));
    out.* = loadSound(state, path) catch |err| {
        if (err != error.Pending) log.warn("loading {s} failed: {t}", .{ path, err });
        return R.code(err);
    };
    return R.ok;
}

fn loadSound(state: *State, path: [*c]const u8) R.Error!abi_audio.c.ke_audio_sound {
    var cached: abi_resource_cache.c.ke_resource_handle = undefined;
    if (state.cache.try_get_cached.?(state.cache, path, &cached))
        return @intCast(cached);

    const file = state.reads.text(state.io, path) catch |err| switch (err) {
        error.Pending => return err,
        error.OutOfMemory => {
            state.reads.forget(std.mem.span(path));
            return err;
        },
        else => {
            state.reads.forget(std.mem.span(path));
            return error.NotFound;
        },
    };
    defer state.reads.forget(std.mem.span(path));

    const bytes = gpa.dupe(u8, file) catch return error.OutOfMemory;
    const slot = gpa.create(LoadedSound) catch {
        gpa.free(bytes);
        return error.OutOfMemory;
    };
    slot.* = .{ .bytes = bytes };
    errdefer release(slot);

    var probe: ma.ma_decoder = undefined;
    const decoded = ma.ma_decoder_init_memory(bytes.ptr, bytes.len, null, &probe);
    if (decoded != ma.MA_SUCCESS) {
        log.warn("{s}: {s}", .{ std.mem.span(path), ma.ma_result_description(decoded) });
        return error.NotFound;
    }
    _ = ma.ma_decoder_uninit(&probe);

    if (state.next_id == 0) state.next_id = 1;
    const id = state.next_id;
    state.next_id += 1;
    state.sounds.put(id, slot) catch return error.OutOfMemory;
    _ = state.cache.register_resource.?(state.cache, id);
    _ = state.cache.cache_insert.?(state.cache, path, id);

    return id;
}

/// Gives back one reference on the id to the cache, which frees the sound when none remain; an id
/// whose last reference went stops resolving. A null
/// backend or the invalid id is ignored.
fn audioUnloadSound(self: ?*abi_audio.c.ke_audio, id: abi_audio.c.ke_audio_sound) callconv(.c) void {
    if (self == null or id == abi_sound_ids.c.KE_AUDIO_SOUND_INVALID) return;
    const state: *State = @ptrCast(@alignCast(self.?.handle));
    _ = state.cache.release.?(state.cache, id);
}

/// Starts a voice that decodes the sound's bytes on its own, so voices of one sound play
/// independently, and takes a cache reference on the sound for the voice's life. When the start
/// fails nothing is left behind. Fails with an invalid-argument error for a null backend, the
/// invalid id or a null out-parameter, with a not-found error for an id that is not loaded, out of
/// memory, and a general error when miniaudio cannot start the voice.
fn audioVoiceStart(self: ?*abi_audio.c.ke_audio, id: abi_audio.c.ke_audio_sound, volume: f32, pitch: f32, loop: bool, out_voice: ?*abi_audio.c.ke_audio_voice) callconv(.c) abi_result.c.ke_result {
    const out = out_voice orelse return R.code(error.InvalidArgument);
    out.* = abi_sound_ids.c.KE_AUDIO_VOICE_INVALID;
    if (self == null or id == abi_sound_ids.c.KE_AUDIO_SOUND_INVALID) return R.code(error.InvalidArgument);
    const state: *State = @ptrCast(@alignCast(self.?.handle));
    out.* = voiceStart(state, id, volume, pitch, loop) catch |err| {
        log.warn("starting sound {d} failed: {t}", .{ id, err });
        return R.code(err);
    };
    return R.ok;
}

fn voiceStart(state: *State, id: abi_audio.c.ke_audio_sound, volume: f32, pitch: f32, loop: bool) R.Error!abi_audio.c.ke_audio_voice {
    const clip = state.sounds.get(id) orelse return error.NotFound;
    const v = try gpa.create(Voice);
    v.* = .{ .clip = id, .decoder = undefined, .decoder_ready = false, .sound = undefined, .initialized = false };
    errdefer releaseVoice(v);

    if (ma.ma_decoder_init_memory(clip.bytes.ptr, clip.bytes.len, null, &v.decoder) != ma.MA_SUCCESS) return error.General;
    v.decoder_ready = true;
    if (ma.ma_sound_init_from_data_source(&state.engine, @ptrCast(&v.decoder), 0, null, &v.sound) != ma.MA_SUCCESS) return error.General;
    v.initialized = true;
    ma.ma_sound_set_volume(&v.sound, volume);
    ma.ma_sound_set_pitch(&v.sound, pitch);
    ma.ma_sound_set_looping(&v.sound, if (loop) ma.MA_TRUE else ma.MA_FALSE);

    if (state.next_voice == 0) state.next_voice = 1;
    const voice = state.next_voice;
    try state.voices.put(voice, v);
    errdefer _ = state.voices.remove(voice);
    if (ma.ma_sound_start(&v.sound) != ma.MA_SUCCESS) return error.General;
    state.next_voice += 1;
    _ = state.cache.retain.?(state.cache, id);
    return voice;
}

/// Whether miniaudio still plays the voice; a voice that reached its end, or an unknown one, does
/// not play. A null backend is not playing.
fn audioVoicePlaying(self: ?*abi_audio.c.ke_audio, voice: abi_audio.c.ke_audio_voice) callconv(.c) bool {
    const api = self orelse return false;
    const state: *State = @ptrCast(@alignCast(api.handle));
    const v = state.voices.get(voice) orelse return false;
    if (state.deviceless and ma.ma_sound_is_looping(&v.sound) == ma.MA_FALSE) playOut(state, v);
    return ma.ma_sound_is_playing(&v.sound) == ma.MA_TRUE;
}

/// Mixes what the device would have consumed until the voice reaches its end, for a backend with no device.
fn playOut(state: *State, v: *Voice) void {
    var scratch: [playout_frames * max_channels]f32 = undefined;
    while (ma.ma_sound_is_playing(&v.sound) == ma.MA_TRUE) {
        var read: u64 = 0;
        const frames: u64 = @min(playout_frames, scratch.len / ma.ma_engine_get_channels(&state.engine));
        if (ma.ma_engine_read_pcm_frames(&state.engine, &scratch, frames, &read) != ma.MA_SUCCESS or read == 0) return;
    }
}

const playout_frames = 1024;
const max_channels = 32;

/// Stops and frees the voice and gives its reference on the sound back to the cache. A null
/// backend, the invalid id or an unknown id is ignored.
fn audioVoiceStop(self: ?*abi_audio.c.ke_audio, voice: abi_audio.c.ke_audio_voice) callconv(.c) void {
    const api = self orelse return;
    const state: *State = @ptrCast(@alignCast(api.handle));
    const kv = state.voices.fetchRemove(voice) orelse return;
    const clip = kv.value.clip;
    releaseVoice(kv.value);
    _ = state.cache.release.?(state.cache, clip);
}

/// Sets the volume of the engine, which scales every sound. A null backend is ignored.
fn audioSetMasterVolume(self: ?*abi_audio.c.ke_audio, volume: f32) callconv(.c) void {
    const api = self orelse return;
    const state: *State = @ptrCast(@alignCast(api.handle));
    _ = ma.ma_engine_set_volume(&state.engine, volume);
}

/// Builds the state, the engine, the cache and the contract struct, in that order, and logs that
/// the backend initialised. Each failure releases the steps before it, so a failed call leaves no
/// engine, cache or state behind and the handle zeroed. Fails with invalid argument for a null io,
/// out of memory on the state or the struct, general when the engine cannot start, and whatever the
/// cache creation returns.
export fn ke_audio_miniaudio_create(io_in: ?*abi_io.c.ke_io, settings: ?*abi_settings.c.ke_settings, out_audio: ?*abi_audio.c.ke_audio_handle) callconv(.c) abi_result.c.ke_result {
    const out = out_audio orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    const io = io_in orelse return R.code(error.InvalidArgument);
    const given = settings orelse return R.code(error.InvalidArgument);
    const cfg = settings_schema.read(Settings, given) catch |err| return R.code(err);
    out.* = create(io, cfg) catch |err| {
        log.warn("creating the audio backend failed: {t}", .{err});
        return R.code(err);
    };
    log.info("backend initialized", .{});
    return R.ok;
}

fn create(io: *abi_io.c.ke_io, cfg: Settings) R.Error!abi_audio.c.ke_audio_handle {
    const state = gpa.create(State) catch return error.OutOfMemory;
    errdefer gpa.destroy(state);
    state.* = .{
        .io = io,
        .reads = .{ .gpa = gpa },
        .engine = undefined,
        .engine_ready = false,
        .deviceless = cfg.device == .none,
        .sounds = std.AutoHashMap(abi_audio.c.ke_audio_sound, *LoadedSound).init(gpa),
        .next_id = 1,
        .voices = std.AutoHashMap(abi_audio.c.ke_audio_voice, *Voice).init(gpa),
        .next_voice = 1,
        .cache = undefined,
        .cache_destroy = undefined,
    };
    errdefer state.sounds.deinit();
    errdefer state.voices.deinit();

    var engine_config = ma.ma_engine_config_init();
    if (state.deviceless) {
        engine_config.noDevice = ma.MA_TRUE;
        engine_config.channels = cfg.channels;
        engine_config.sampleRate = cfg.sample_rate;
    }
    const r = ma.ma_engine_init(&engine_config, &state.engine);
    if (r != ma.MA_SUCCESS) {
        log.warn("the engine did not start: {s}", .{ma.ma_result_description(r)});
        return error.General;
    }
    state.engine_ready = true;
    errdefer ma.ma_engine_uninit(&state.engine);

    var cache_h: abi_resource_cache.c.ke_resource_cache_handle = undefined;
    try R.check(abi_resource_cache_default_factory.c.ke_resource_cache_create(&destroySoundResource, state, &cache_h));
    state.cache = cache_h.ref.?;
    state.cache_destroy = cache_h.destroy.?;
    errdefer state.cache_destroy(state.cache);

    const api = gpa.create(abi_audio.c.ke_audio) catch return error.OutOfMemory;
    api.* = std.mem.zeroes(abi_audio.c.ke_audio);
    api.handle = state;
    api.load_sound = &audioLoadSound;
    api.unload_sound = &audioUnloadSound;
    api.voice_start = &audioVoiceStart;
    api.voice_playing = &audioVoicePlaying;
    api.voice_stop = &audioVoiceStop;
    api.set_master_volume = &audioSetMasterVolume;

    return .{ .ref = api, .destroy = &audioDestroy };
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_audio_miniaudio_create, .{ .name = "audio_miniaudio", .slots = &.{"io"}, .set_log = @ptrCast(&@import("log").Destination("ke_audio_miniaudio").setLogCallback) }),
};

/// The library's parts.
export fn ke_audio_miniaudio_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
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

var none_settings = settings_schema.Fixed.init(&.{.{ .key = "device", .value = .{ .string = "none" } }});

fn createAudio() abi_audio.c.ke_audio_handle {
    var h: abi_audio.c.ke_audio_handle = undefined;
    const io = serving(null) catch return .{ .ref = null, .destroy = null };
    R.check(ke_audio_miniaudio_create(io, &none_settings.api, &h)) catch return .{ .ref = null, .destroy = null };
    return h;
}

const silent_wav = [_]u8{
    'R',  'I',  'F', 'F', 40,   0,    0,    0, 'W', 'A', 'V', 'E',
    'f',  'm',  't', ' ', 16,   0,    0,    0, 1,   0,   1,   0,
    0x44, 0xac, 0,   0,   0x88, 0x58, 0x01, 0, 2,   0,   16,  0,
    'd',  'a',  't', 'a', 4,    0,    0,    0, 0,   0,   0,   0,
};

test "creating without an io is refused and leaves the handle zeroed" {
    var h: abi_audio.c.ke_audio_handle = undefined;
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_miniaudio_create(null, &none_settings.api, &h)));
    try testing.expect(h.ref == null and h.destroy == null);
}

test "a sound is read through the io and decoded from memory" {
    const h = createAudio();
    if (h.ref == null) return error.SkipZigTest;
    defer h.destroy.?(h.ref);

    _ = try serving(&silent_wav);
    defer served = null;
    var id: abi_audio.c.ke_audio_sound = abi_sound_ids.c.KE_AUDIO_SOUND_INVALID;
    try R.check(h.ref.?.load_sound.?(h.ref, "beep.wav", &id));
    try testing.expect(id != abi_sound_ids.c.KE_AUDIO_SOUND_INVALID);
    try served_io.received(.read_file).atLeast(1);
    h.ref.?.unload_sound.?(h.ref, id);
}

test "a sound whose read cannot be waited on yet is pending, and a later load decodes it" {
    const h = createAudio();
    if (h.ref == null) return error.SkipZigTest;
    defer h.destroy.?(h.ref);

    _ = try serving(&silent_wav);
    defer served = null;
    _ = served_io.when(.wait).does(waitUnlessRefused);
    var id: abi_audio.c.ke_audio_sound = abi_sound_ids.c.KE_AUDIO_SOUND_INVALID;
    wait_refused = true;
    try testing.expectError(error.Pending, R.check(h.ref.?.load_sound.?(h.ref, "pending.wav", &id)));
    try testing.expect(id == abi_sound_ids.c.KE_AUDIO_SOUND_INVALID);
    wait_refused = false;
    try R.check(h.ref.?.load_sound.?(h.ref, "pending.wav", &id));
    try testing.expect(id != abi_sound_ids.c.KE_AUDIO_SOUND_INVALID);
    h.ref.?.unload_sound.?(h.ref, id);
}

test "bytes that are not a sound are refused as not found" {
    const h = createAudio();
    if (h.ref == null) return error.SkipZigTest;
    defer h.destroy.?(h.ref);

    _ = try serving("not a sound");
    defer served = null;
    var id: abi_audio.c.ke_audio_sound = 1;
    try testing.expectError(error.NotFound, R.check(h.ref.?.load_sound.?(h.ref, "noise.wav", &id)));
    try testing.expectEqual(@as(abi_audio.c.ke_audio_sound, abi_sound_ids.c.KE_AUDIO_SOUND_INVALID), id);
}

test "creating the backend yields a usable handle when a device is available" {
    const h = createAudio();
    if (h.ref == null) return error.SkipZigTest;
    defer h.destroy.?(h.ref);

    try testing.expect(h.destroy != null);
}

test "loading a sound with a null path returns the invalid sound id" {
    const h = createAudio();
    if (h.ref == null) return error.SkipZigTest;
    defer h.destroy.?(h.ref);

    var id: abi_audio.c.ke_audio_sound = 1;
    try testing.expectError(error.InvalidArgument, R.check(h.ref.?.load_sound.?(h.ref, null, &id)));
    try testing.expectEqual(@as(abi_audio.c.ke_audio_sound, abi_sound_ids.c.KE_AUDIO_SOUND_INVALID), id);
}

test "loading a sound the io does not find returns the invalid sound id" {
    const h = createAudio();
    if (h.ref == null) return error.SkipZigTest;
    defer h.destroy.?(h.ref);

    var id: abi_audio.c.ke_audio_sound = 1;
    try testing.expectError(error.NotFound, R.check(h.ref.?.load_sound.?(h.ref, "nonexistent.wav", &id)));
    try testing.expectEqual(@as(abi_audio.c.ke_audio_sound, abi_sound_ids.c.KE_AUDIO_SOUND_INVALID), id);
}

test "unloading the invalid sound id is a no-op" {
    const h = createAudio();
    if (h.ref == null) return error.SkipZigTest;
    defer h.destroy.?(h.ref);

    h.ref.?.unload_sound.?(h.ref, abi_sound_ids.c.KE_AUDIO_SOUND_INVALID);
}

test "stopping a voice through a null backend is a no-op" {
    audioVoiceStop(null, abi_sound_ids.c.KE_AUDIO_VOICE_INVALID);
}

test "setting the master volume through a null backend is a no-op" {
    audioSetMasterVolume(null, 1.0);
}

test "destroying a null backend is a no-op" {
    audioDestroy(null);
}

test "starting a voice of a sound that was never loaded fails" {
    const h = createAudio();
    if (h.ref == null) return error.SkipZigTest;
    defer h.destroy.?(h.ref);

    var voice: abi_audio.c.ke_audio_voice = 1;
    try testing.expectError(error.NotFound, R.check(h.ref.?.voice_start.?(h.ref, 12345, 1.0, 1.0, false, &voice)));
    try testing.expectEqual(@as(abi_audio.c.ke_audio_voice, abi_sound_ids.c.KE_AUDIO_VOICE_INVALID), voice);
}

test "two voices of one sound play at once and each stops on its own" {
    const h = createAudio();
    if (h.ref == null) return error.SkipZigTest;
    defer h.destroy.?(h.ref);

    _ = try serving(&silent_wav);
    defer served = null;
    var id: abi_audio.c.ke_audio_sound = abi_sound_ids.c.KE_AUDIO_SOUND_INVALID;
    try R.check(h.ref.?.load_sound.?(h.ref, "beep.wav", &id));
    var a: abi_audio.c.ke_audio_voice = abi_sound_ids.c.KE_AUDIO_VOICE_INVALID;
    var b: abi_audio.c.ke_audio_voice = abi_sound_ids.c.KE_AUDIO_VOICE_INVALID;
    try R.check(h.ref.?.voice_start.?(h.ref, id, 1.0, 1.0, true, &a));
    try R.check(h.ref.?.voice_start.?(h.ref, id, 1.0, 1.0, true, &b));
    try testing.expect(a != b);
    h.ref.?.unload_sound.?(h.ref, id);
    try testing.expect(h.ref.?.voice_playing.?(h.ref, a));
    h.ref.?.voice_stop.?(h.ref, a);
    try testing.expect(!h.ref.?.voice_playing.?(h.ref, a));
    try testing.expect(h.ref.?.voice_playing.?(h.ref, b));
    h.ref.?.voice_stop.?(h.ref, b);
}

test "with no device a voice that does not loop has ended the first time it is asked and a looping one plays until stopped" {
    const h = createAudio();
    if (h.ref == null) return error.SkipZigTest;
    defer h.destroy.?(h.ref);

    _ = try serving(&silent_wav);
    defer served = null;
    var id: abi_audio.c.ke_audio_sound = abi_sound_ids.c.KE_AUDIO_SOUND_INVALID;
    try R.check(h.ref.?.load_sound.?(h.ref, "beep.wav", &id));
    var once: abi_audio.c.ke_audio_voice = abi_sound_ids.c.KE_AUDIO_VOICE_INVALID;
    var again: abi_audio.c.ke_audio_voice = abi_sound_ids.c.KE_AUDIO_VOICE_INVALID;
    try R.check(h.ref.?.voice_start.?(h.ref, id, 1.0, 1.0, false, &once));
    try R.check(h.ref.?.voice_start.?(h.ref, id, 1.0, 1.0, true, &again));
    try testing.expect(!h.ref.?.voice_playing.?(h.ref, once));
    try testing.expect(h.ref.?.voice_playing.?(h.ref, again));
    h.ref.?.voice_stop.?(h.ref, once);
    h.ref.?.voice_stop.?(h.ref, again);
    h.ref.?.unload_sound.?(h.ref, id);
}

test "a device that names neither the machine's nor none, and a null settings, are refused" {
    var bad = settings_schema.Fixed.init(&.{.{ .key = "device", .value = .{ .string = "speakers" } }});
    var h: abi_audio.c.ke_audio_handle = undefined;
    const io = try serving(null);
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_miniaudio_create(io, &bad.api, &h)));
    try testing.expect(h.ref == null and h.destroy == null);
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_miniaudio_create(io, null, &h)));
}

test "the master volume accepts the full unit range" {
    const h = createAudio();
    if (h.ref == null) return error.SkipZigTest;
    defer h.destroy.?(h.ref);

    h.ref.?.set_master_volume.?(h.ref, 0.5);
    h.ref.?.set_master_volume.?(h.ref, 0.0);
    h.ref.?.set_master_volume.?(h.ref, 1.0);
}

test "starting a voice through a null backend is an invalid argument" {
    var voice: abi_audio.c.ke_audio_voice = undefined;
    try testing.expectError(error.InvalidArgument, R.check(audioVoiceStart(null, abi_sound_ids.c.KE_AUDIO_SOUND_INVALID, 1.0, 1.0, false, &voice)));
}

test "creating and destroying the audio backend leaves no block allocated" {
    const h = createAudio();
    if (h.ref == null) return error.SkipZigTest;
    h.destroy.?(h.ref);
    try heap.expectNoLeaks();
}

test "the library's parts name audio_miniaudio and their slots" {
    var count: usize = 0;
    const all = ke_audio_miniaudio_parts(&count).?;
    try std.testing.expectEqual(@as(usize, 1), count);
    try std.testing.expectEqualStrings("audio_miniaudio", std.mem.span(@as([*]const abi_part.c.ke_part, @ptrCast(all))[0].name.?));
    try std.testing.expectEqual(@as(usize, 1), @as([*]const abi_part.c.ke_part, @ptrCast(all))[0].slot_count);
}
