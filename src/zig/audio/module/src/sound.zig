//! The sound system: keeps the clip of every `ke_sound` loaded while its entity holds the
//! component, and keeps a voice playing exactly while the component says it plays.

const std = @import("std");

const abi_audio_ids = @import("abi_audio_ids");
const abi_audio_mixer = @import("abi_audio_mixer");
const abi_audio_components = @import("abi_audio_components");
const abi_audio_contract = @import("abi_audio_contract");
const abi_audio_module_factory = @import("abi_audio_module_factory");
const abi_ecs = @import("abi_ecs");
const abi_ecs_components = @import("abi_ecs_components");
const abi_result = @import("abi_result");
const abi_part = @import("abi_part");
const abi_schedule = @import("abi_schedule");

const heap = @import("heap");
var gpa = heap.gpa;

const log = std.log.scoped(.sound);
const R = @import("result").Result(.{});

const Sound = abi_audio_components.c.ke_sound;

/// A clip the module loaded, the voice playing it, if any, and the update in which its entity was
/// last seen holding it.
const Tracked = struct {
    clip: abi_audio_ids.c.ke_audio_clip,
    voice: abi_audio_ids.c.ke_audio_voice = abi_audio_ids.c.KE_AUDIO_VOICE_INVALID,
    seen: u64,
};

/// The state behind the owner `ke_sound_create` hands out. The query declaration points into this struct's own
/// term array, so its address stays fixed while the system is registered in `scheduler`. `tracked` holds every
/// clip the module loaded and every voice it started,
/// by entity, and `update` counts the system's runs, so a sound whose entity no longer holds it is
/// found.
const Module = struct {
    mixer: *abi_audio_mixer.c.ke_audio_mixer,
    scheduler: *abi_schedule.c.ke_schedule,
    system: abi_schedule.c.ke_schedule_system_id = 0,
    set: [1]abi_schedule.c.ke_schedule_set_id = .{0},
    tracked: std.AutoHashMapUnmanaged(abi_ecs.c.ke_entity, Tracked) = .empty,
    update: u64 = 0,
    terms: [1]abi_ecs.c.ke_ecs_query_term = undefined,
    queries: [1]abi_ecs.c.ke_ecs_query_desc = undefined,
};

fn moduleOf(user: ?*anyopaque) *Module {
    return @ptrCast(@alignCast(user.?));
}

/// The post-update-phase system. A component whose clip is not loaded and whose path is not empty
/// has it loaded, from its path as written, and waits while the file is read. A voice that reached its
/// end ends the sound; a cleared `playing` stops the voice; a set `playing` without a voice starts one
/// at the component's volume, pitch and looping. A sound ends by clearing `playing`, and its entity is despawned
/// through the context's command queue when its release is when-done; a clip that cannot be loaded
/// or a voice that cannot start ends the sound the same way, and is logged. A tracked sound whose
/// entity no longer holds the component is then stopped and its clip released.
fn soundSystem(ctx: ?*abi_schedule.c.ke_schedule_ctx, user: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    const m = moduleOf(user);
    m.update += 1;

    var segc: usize = 0;
    const segs = ctx.?.view.?(ctx, 0, &segc);
    var s: usize = 0;
    while (s < segc) : (s += 1) {
        const sounds: [*]Sound = @ptrCast(@alignCast(segs.?[s].columns.?[0]));
        var i: usize = 0;
        while (i < segs.?[s].count) : (i += 1) reconcile(m, ctx.?, segs.?[s].entities.?[i], &sounds[i]);
    }
    releaseUnseen(m);
    return R.ok;
}

fn reconcile(m: *Module, ctx: *abi_schedule.c.ke_schedule_ctx, entity: abi_ecs.c.ke_entity, p: *Sound) void {
    if (p.clip == abi_audio_ids.c.KE_AUDIO_CLIP_INVALID) load(m, entity, p) catch |err| if (err == error.Pending) return;
    const t = m.tracked.getPtr(entity) orelse {
        if (p.playing) end(ctx, entity, p);
        return;
    };
    t.seen = m.update;

    if (t.voice != abi_audio_ids.c.KE_AUDIO_VOICE_INVALID) {
        const finished = !m.mixer.voice_playing.?(m.mixer, t.voice);
        if (finished or !p.playing) stopVoice(m, t, p);
        if (finished and p.playing) end(ctx, entity, p);
    }
    if (!p.playing or t.voice != abi_audio_ids.c.KE_AUDIO_VOICE_INVALID) return;
    if (!(p.pitch > 0)) {
        log.warn("the sound of entity {d} has pitch {d}, which plays nothing; it is ended", .{ entity, p.pitch });
        end(ctx, entity, p);
        return;
    }

    const desc: abi_audio_mixer.c.ke_audio_voice_desc = .{ .clip = t.clip, .group = abi_audio_ids.c.KE_AUDIO_GROUP_MASTER, .volume = p.volume, .pitch = p.pitch, .pan = 0, .delay = 0, .fade_in = 0, .loop = p.loop };
    var voice: abi_audio_ids.c.ke_audio_voice = abi_audio_ids.c.KE_AUDIO_VOICE_INVALID;
    R.check(m.mixer.voice_start.?(m.mixer, &desc, &voice)) catch |err| {
        log.warn("starting the sound of entity {d} failed: {t}", .{ entity, err });
        end(ctx, entity, p);
        return;
    };
    t.voice = voice;
    p.voice = voice;
}

fn stopVoice(m: *Module, t: *Tracked, p: *Sound) void {
    m.mixer.voice_stop.?(m.mixer, t.voice, 0);
    t.voice = abi_audio_ids.c.KE_AUDIO_VOICE_INVALID;
    p.voice = abi_audio_ids.c.KE_AUDIO_VOICE_INVALID;
}

fn commandsFromHandle(ctx: ?*abi_schedule.c.ke_schedule_ctx) callconv(.c) ?*abi_ecs.c.ke_ecs_commands {
    return @ptrCast(@alignCast(ctx.?.handle));
}

fn end(ctx: *abi_schedule.c.ke_schedule_ctx, entity: abi_ecs.c.ke_entity, p: *Sound) void {
    p.playing = false;
    if (p.release != abi_audio_components.c.KE_SOUND_RELEASE_WHEN_DONE) return;
    const commands = ctx.commands.?(ctx).?;
    R.check(commands.despawn.?(commands, entity)) catch |err|
        log.warn("despawning the finished sound of entity {d} failed: {t}", .{ entity, err });
}

fn load(m: *Module, entity: abi_ecs.c.ke_entity, p: *Sound) R.Error!void {
    const path = std.mem.span(p.path orelse return);
    if (path.len == 0) return;
    const full = try gpa.dupeZ(u8, path);
    defer gpa.free(full);
    var clip: abi_audio_ids.c.ke_audio_clip = abi_audio_ids.c.KE_AUDIO_CLIP_INVALID;
    R.check(m.mixer.load_clip.?(m.mixer, full.ptr, &clip)) catch |err| {
        if (err != error.Pending) log.warn("loading {s} failed: {t}", .{ full, err });
        return err;
    };
    m.tracked.put(gpa, entity, .{ .clip = clip, .seen = m.update }) catch |err| {
        m.mixer.unload_clip.?(m.mixer, clip);
        return err;
    };
    p.clip = clip;
}

fn release(m: *Module, t: Tracked) void {
    if (t.voice != abi_audio_ids.c.KE_AUDIO_VOICE_INVALID) m.mixer.voice_stop.?(m.mixer, t.voice, 0);
    m.mixer.unload_clip.?(m.mixer, t.clip);
}

fn releaseUnseen(m: *Module) void {
    var it = m.tracked.iterator();
    while (it.next()) |entry| {
        if (entry.value_ptr.seen == m.update) continue;
        release(m, entry.value_ptr.*);
        m.tracked.removeByPtr(entry.key_ptr);
        it = m.tracked.iterator();
    }
}

fn destroyModule(m: *Module) void {
    var it = m.tracked.valueIterator();
    while (it.next()) |t| release(m, t.*);
    m.tracked.deinit(gpa);
    gpa.destroy(m);
}

/// The owner's `destroy`: unregisters the sound system, stops every voice and releases every clip the module
/// holds, and frees the module.
fn destroyHandle(ref: ?*anyopaque) callconv(.c) void {
    const m: *Module = @ptrCast(@alignCast(ref orelse return));
    _ = m.scheduler.unregister_system.?(m.scheduler, m.system);
    destroyModule(m);
}

/// Builds the module and registers its system in `post_update_set` of `post_update`. A missing ecs, mixer or
/// schedule fails as an invalid argument; the objects made so far are released on any failure.
pub export fn ke_sound_create(
    ecs: ?*abi_ecs.c.ke_ecs,
    mixer: ?*abi_audio_mixer.c.ke_audio_mixer,
    post_update: ?*abi_schedule.c.ke_schedule,
    post_update_set: abi_schedule.c.ke_schedule_set_id,
    out_module: ?*abi_part.c.ke_owner,
) callconv(.c) abi_result.c.ke_result {
    const out = out_module orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    out.* = create(ecs orelse return R.code(error.InvalidArgument), mixer orelse return R.code(error.InvalidArgument), post_update orelse return R.code(error.InvalidArgument), post_update_set) catch |err| {
        log.warn("creating the sound module failed: {t}", .{err});
        return R.code(err);
    };
    return R.ok;
}

fn create(ecs: *abi_ecs.c.ke_ecs, mixer: *abi_audio_mixer.c.ke_audio_mixer, sched: *abi_schedule.c.ke_schedule, set: abi_schedule.c.ke_schedule_set_id) R.Error!abi_part.c.ke_owner {
    const m = try gpa.create(Module);
    m.* = .{ .mixer = mixer, .scheduler = sched, .set = .{set} };
    errdefer destroyModule(m);

    var cid: abi_ecs.c.ke_component_id = abi_ecs_components.c.KE_COMPONENT_INVALID;
    try R.check(ecs.*.component_register.?(ecs, &abi_audio_contract.c.ke_sound_desc, &cid));

    m.terms = .{.{ .component = cid, .access = abi_ecs.c.KE_ECS_ACCESS_WRITE }};
    m.queries = .{.{ .terms = &m.terms, .term_count = 1 }};
    const desc: abi_schedule.c.ke_schedule_system_desc = .{
        .name = "audio.sound",
        .user_data = m,
        .execute = soundSystem,
        .queries = &m.queries,
        .query_count = m.queries.len,
        .sets = &m.set,
        .set_count = 1,
    };
    try R.check(sched.register_system.?(sched, &desc, &m.system));
    return .{ .ref = m, .destroy = destroyHandle };
}

const testing = std.testing;
const zsub = @import("zsub");

const EcsSub = zsub.For(abi_ecs.c.ke_ecs);
const RuntimeSub = zsub.For(abi_schedule.c.ke_schedule);
const CommandsSub = zsub.For(abi_ecs.c.ke_ecs_commands);

const FakeMixer = struct {
    var loaded: [4][256]u8 = undefined;
    var load_count: usize = 0;
    var unloaded: usize = 0;
    var started: usize = 0;
    var stopped: usize = 0;
    var playing: bool = true;
    var refuses: bool = false;
    var reading: bool = false;
    var last_pitch: f32 = 0;

    fn reset() void {
        load_count = 0;
        unloaded = 0;
        started = 0;
        stopped = 0;
        playing = true;
        refuses = false;
        reading = false;
        last_pitch = 0;
    }

    fn api() abi_audio_mixer.c.ke_audio_mixer {
        var a = std.mem.zeroes(abi_audio_mixer.c.ke_audio_mixer);
        a.load_clip = loadClip;
        a.unload_clip = unloadClip;
        a.voice_start = voiceStart;
        a.voice_playing = voicePlaying;
        a.voice_stop = voiceStop;
        return a;
    }

    fn loadClip(_: [*c]abi_audio_mixer.c.ke_audio_mixer, path: [*c]const u8, out: [*c]abi_audio_ids.c.ke_audio_clip) callconv(.c) abi_result.c.ke_result {
        if (refuses) return R.code(error.NotFound);
        if (reading) return R.code(error.Pending);
        const span = std.mem.span(path);
        @memcpy(loaded[load_count][0..span.len], span);
        loaded[load_count][span.len] = 0;
        load_count += 1;
        out.* = @intCast(load_count);
        return R.ok;
    }

    fn unloadClip(_: [*c]abi_audio_mixer.c.ke_audio_mixer, _: abi_audio_ids.c.ke_audio_clip) callconv(.c) void {
        unloaded += 1;
    }

    fn voiceStart(_: [*c]abi_audio_mixer.c.ke_audio_mixer, desc: ?*const abi_audio_mixer.c.ke_audio_voice_desc, out: [*c]abi_audio_ids.c.ke_audio_voice) callconv(.c) abi_result.c.ke_result {
        started += 1;
        last_pitch = desc.?.pitch;
        out.* = @intCast(started);
        return R.ok;
    }

    fn voicePlaying(_: [*c]abi_audio_mixer.c.ke_audio_mixer, _: abi_audio_ids.c.ke_audio_voice) callconv(.c) bool {
        return playing;
    }

    fn voiceStop(_: [*c]abi_audio_mixer.c.ke_audio_mixer, _: abi_audio_ids.c.ke_audio_voice, _: f32) callconv(.c) void {
        stopped += 1;
    }
};

const SoundView = struct {
    var sounds: [1]Sound = undefined;
    var entities: [1]abi_ecs.c.ke_entity = .{5};
    var columns: [1]?*anyopaque = undefined;
    var segment: abi_ecs.c.ke_ecs_segment = undefined;
    var live: usize = 1;

    fn view(_: [*c]abi_schedule.c.ke_schedule_ctx, _: u32, out_count: [*c]usize) callconv(.c) [*c]const abi_ecs.c.ke_ecs_segment {
        segment = std.mem.zeroes(abi_ecs.c.ke_ecs_segment);
        columns = .{&sounds};
        segment.columns = &columns;
        segment.entities = &entities;
        segment.count = live;
        out_count.* = 1;
        return &segment;
    }

    fn author(path: [*:0]const u8) void {
        sounds[0] = std.mem.zeroes(Sound);
        sounds[0].path = path;
        sounds[0].volume = 1;
        sounds[0].pitch = 1;
        live = 1;
    }
};

const Harness = struct {
    mixer: abi_audio_mixer.c.ke_audio_mixer,
    rt: RuntimeSub,
    cmds: CommandsSub,
    ctx: abi_schedule.c.ke_schedule_ctx,
    m: *Module,

    fn init(h: *Harness) !void {
        FakeMixer.reset();
        h.mixer = FakeMixer.api();
        try h.rt.init();
        try h.cmds.init();
        h.ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
        h.ctx.view = SoundView.view;
        h.ctx.handle = h.cmds.api();
        h.ctx.commands = commandsFromHandle;
        h.m = try gpa.create(Module);
        h.m.* = .{ .mixer = &h.mixer, .scheduler = h.rt.api() };
    }

    fn tick(h: *Harness) !void {
        try testing.expect(soundSystem(&h.ctx, h.m, 0) == R.ok);
    }

    fn deinit(h: *Harness) void {
        destroyModule(h.m);
        h.cmds.deinit();
        h.rt.deinit();
    }
};

test "a clip is loaded from its path, as written, on the first update" {
    var h: Harness = undefined;
    try h.init();
    SoundView.author("hit.wav");
    try h.tick();
    try h.tick();
    try testing.expectEqual(@as(usize, 1), FakeMixer.load_count);
    try testing.expectEqualStrings("hit.wav", std.mem.sliceTo(&FakeMixer.loaded[0], 0));
    try testing.expect(SoundView.sounds[0].clip != abi_audio_ids.c.KE_AUDIO_CLIP_INVALID);
    h.deinit();
    try testing.expectEqual(@as(usize, 1), FakeMixer.unloaded);
}

test "a playing sound starts one voice at its pitch and keeps it while the voice plays" {
    var h: Harness = undefined;
    try h.init();
    defer h.deinit();
    SoundView.author("hit.wav");
    SoundView.sounds[0].playing = true;
    SoundView.sounds[0].pitch = 1.5;
    try h.tick();
    try h.tick();
    try testing.expectEqual(@as(usize, 1), FakeMixer.started);
    try testing.expectEqual(@as(f32, 1.5), FakeMixer.last_pitch);
    try testing.expect(SoundView.sounds[0].playing);
    try testing.expect(SoundView.sounds[0].voice != abi_audio_ids.c.KE_AUDIO_VOICE_INVALID);
}

test "a sound whose pitch is not positive starts no voice and ends" {
    var h: Harness = undefined;
    try h.init();
    defer h.deinit();
    SoundView.author("hit.wav");
    SoundView.sounds[0].playing = true;
    SoundView.sounds[0].pitch = 0;
    try h.tick();
    try h.tick();
    try testing.expectEqual(@as(usize, 0), FakeMixer.started);
    try testing.expect(!SoundView.sounds[0].playing);
}

test "clearing playing stops the voice, and setting it again starts a new one" {
    var h: Harness = undefined;
    try h.init();
    defer h.deinit();
    SoundView.author("hit.wav");
    SoundView.sounds[0].playing = true;
    try h.tick();
    SoundView.sounds[0].playing = false;
    try h.tick();
    try testing.expectEqual(@as(usize, 1), FakeMixer.stopped);
    try testing.expect(SoundView.sounds[0].voice == abi_audio_ids.c.KE_AUDIO_VOICE_INVALID);
    SoundView.sounds[0].playing = true;
    try h.tick();
    try testing.expectEqual(@as(usize, 2), FakeMixer.started);
}

test "a voice that reached its end clears playing and keeps the entity of a kept sound" {
    var h: Harness = undefined;
    try h.init();
    defer h.deinit();
    SoundView.author("hit.wav");
    SoundView.sounds[0].playing = true;
    try h.tick();
    FakeMixer.playing = false;
    try h.tick();
    try testing.expect(!SoundView.sounds[0].playing);
    try testing.expectEqual(@as(usize, 1), FakeMixer.stopped);
    try testing.expectEqual(@as(usize, 1), FakeMixer.started);
    try h.cmds.received(.despawn).never();
}

test "a voice that reached its end despawns the entity of a sound released when done" {
    var h: Harness = undefined;
    try h.init();
    defer h.deinit();
    SoundView.author("hit.wav");
    SoundView.sounds[0].playing = true;
    SoundView.sounds[0].release = abi_audio_components.c.KE_SOUND_RELEASE_WHEN_DONE;
    try h.tick();
    FakeMixer.playing = false;
    try h.tick();
    try h.cmds.received(.despawn).times(1);
    try testing.expectEqual(@as(abi_ecs.c.ke_entity, 5), h.cmds.received(.despawn).lastArgs().?[1]);
}

test "a clip the mixer cannot load ends the sound without a voice and is retried" {
    var h: Harness = undefined;
    try h.init();
    defer h.deinit();
    FakeMixer.refuses = true;
    SoundView.author("missing.wav");
    SoundView.sounds[0].playing = true;
    SoundView.sounds[0].release = abi_audio_components.c.KE_SOUND_RELEASE_WHEN_DONE;
    try h.tick();
    try testing.expectEqual(@as(usize, 0), FakeMixer.started);
    try testing.expect(!SoundView.sounds[0].playing);
    try h.cmds.received(.despawn).times(1);
    FakeMixer.refuses = false;
    try h.tick();
    try testing.expectEqual(@as(usize, 1), FakeMixer.load_count);
}

test "a sound whose clip is still being read waits for it and then plays" {
    var h: Harness = undefined;
    try h.init();
    defer h.deinit();
    FakeMixer.reading = true;
    SoundView.author("hit.wav");
    SoundView.sounds[0].playing = true;
    SoundView.sounds[0].release = abi_audio_components.c.KE_SOUND_RELEASE_WHEN_DONE;
    try h.tick();
    try h.tick();
    try testing.expect(SoundView.sounds[0].playing);
    try h.cmds.received(.despawn).never();
    FakeMixer.reading = false;
    try h.tick();
    try testing.expectEqual(@as(usize, 1), FakeMixer.started);
}

test "a sound whose entity no longer holds it is stopped and its clip released on the next update" {
    var h: Harness = undefined;
    try h.init();
    SoundView.author("hit.wav");
    SoundView.sounds[0].playing = true;
    try h.tick();
    SoundView.live = 0;
    try h.tick();
    try testing.expectEqual(@as(usize, 1), FakeMixer.stopped);
    try testing.expectEqual(@as(usize, 1), FakeMixer.unloaded);
    h.deinit();
    try testing.expectEqual(@as(usize, 1), FakeMixer.unloaded);
}

test "a sound module missing its ecs, mixer or schedule is refused, and a whole one registers one system" {
    FakeMixer.reset();
    var mixer = FakeMixer.api();
    var ecs: EcsSub = undefined;
    try ecs.init();
    defer ecs.deinit();
    _ = ecs.when(.component_register).writesFresh(2);
    var rt: RuntimeSub = undefined;
    try rt.init();
    defer rt.deinit();
    _ = rt.when(.register_system).writesFresh(2);

    var h: abi_part.c.ke_owner = undefined;
    try testing.expectError(error.InvalidArgument, R.check(ke_sound_create(null, &mixer, rt.api(), 7, &h)));
    try testing.expectError(error.InvalidArgument, R.check(ke_sound_create(ecs.api(), null, rt.api(), 7, &h)));
    try testing.expectError(error.InvalidArgument, R.check(ke_sound_create(ecs.api(), &mixer, null, 7, &h)));
    try testing.expect(h.ref == null);
    try R.check(ke_sound_create(ecs.api(), &mixer, rt.api(), 7, &h));
    try rt.received(.register_system).times(1);
    h.destroy.?(h.ref);
    try rt.received(.unregister_system).sameAs(rt.received(.register_system));
}
