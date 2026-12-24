//! The clips a program names, and the system that keeps every audio source and mixer group of the nodes in
//! agreement with the mixer: a voice while a source plays, and a group while its node lives.

const std = @import("std");

const abi_audio_clips = @import("abi_audio_clips");
const abi_audio_components = @import("abi_audio_components");
const abi_audio_contract = @import("abi_audio_contract");
const abi_audio_ids = @import("abi_audio_ids");
const abi_audio_mixer = @import("abi_audio_mixer");
const abi_audio_module_factory = @import("abi_audio_module_factory");
const abi_ecs = @import("abi_ecs");
const abi_ecs_components = @import("abi_ecs_components");
const abi_framework_components = @import("abi_framework_components");
const abi_node_types = @import("abi_node_types");
const abi_nodes = @import("abi_nodes");
const abi_result = @import("abi_result");
const abi_schedule = @import("abi_schedule");
const abi_settings = @import("abi_settings");
const settings_schema = @import("settings_schema");

const heap = @import("heap");
const gpa = heap.gpa;

const log = std.log.scoped(.audio_sources);
const R = @import("result").Result(.{});

const Result = abi_result.c.ke_result;
const Entity = abi_ecs.c.ke_entity;
const Ctx = abi_schedule.c.ke_schedule_ctx;
const Mixer = abi_audio_mixer.c.ke_audio_mixer;
const Source = abi_audio_components.c.ke_audio_source;
const GroupNode = abi_audio_components.c.ke_audio_mixer_group;
const Hierarchy = abi_framework_components.c.ke_hierarchy;
const Desc = abi_audio_clips.c.ke_audio_clip_desc;
const FileId = abi_audio_ids.c.ke_audio_clip;
const VoiceId = abi_audio_ids.c.ke_audio_voice;
const GroupId = abi_audio_ids.c.ke_audio_group;
const no_file = abi_audio_ids.c.KE_AUDIO_CLIP_INVALID;
const no_voice = abi_audio_ids.c.KE_AUDIO_VOICE_INVALID;
const master = abi_audio_ids.c.KE_AUDIO_GROUP_MASTER;
const no_event = abi_ecs_components.c.KE_COMPONENT_INVALID;

const Settings = struct {
    /// What the draws of a clip's file, volume and pitch start from.
    seed: u32 = 0,

    pub const ranges = .{ .seed = .{ 0, std.math.maxInt(u32) } };
};

const File = struct {
    path: [:0]u8,
    id: FileId = no_file,
};

/// A named clip. `files` loses the files that turned out not to be playable, and `waiting` counts the ones still
/// being read, whose id is not known yet.
const Clip = struct {
    files: std.ArrayListUnmanaged(File) = .empty,
    waiting: usize = 0,
    volume: [2]f32,
    pitch: [2]f32,
    loop: bool,
};

/// The voice of a source, the volume and pitch drawn for it, what the mixer was last told, and the update in which
/// its entity was last seen.
const Playing = struct {
    voice: VoiceId,
    drawn_volume: f32,
    drawn_pitch: f32,
    volume: f32,
    pitch: f32,
    group: GroupId,
    warned: bool,
    seen: u64,
};

/// A mixer group, what the mixer was last told of it, the order it was first seen in, and the update in which its
/// entity was last seen. One the mixer refused to create has the master's id.
const Group = struct {
    id: GroupId,
    name: []const u8 = "",
    volume: f32 = 1,
    muted: bool = false,
    above: Entity = abi_ecs_components.c.KE_ENTITY_INVALID,
    parent: GroupId = master,
    order: u64,
    seen: u64 = 0,
};

/// The state behind the handle `ke_audio_sources_create` fills. The queries point into this struct's own terms, so
/// it does not move while the system is registered. `update` counts the system's runs, so that a voice or a group
/// whose entity is gone is found.
const State = struct {
    api: abi_audio_clips.c.ke_audio_clips,
    mixer: *Mixer,
    nodes: *abi_nodes.c.ke_nodes,
    schedule: *abi_schedule.c.ke_schedule,
    system: abi_schedule.c.ke_schedule_system_id = 0,
    set: [1]abi_schedule.c.ke_schedule_set_id = .{0},
    finished: abi_node_types.c.ke_event_id = no_event,
    random: std.Random.DefaultPrng,
    clips: std.StringHashMapUnmanaged(Clip) = .empty,
    playing: std.AutoHashMapUnmanaged(Entity, Playing) = .empty,
    groups: std.AutoHashMapUnmanaged(Entity, Group) = .empty,
    grouped: u64 = 0,
    update: u64 = 0,
    terms: [3]abi_ecs.c.ke_ecs_query_term = undefined,
    queries: [2]abi_ecs.c.ke_ecs_query_desc = undefined,
};

fn stateOf(self: ?*abi_audio_clips.c.ke_audio_clips) ?*State {
    const api = self orelse return null;
    return @ptrCast(@alignCast(api.handle orelse return null));
}

fn text(name: abi_ecs.c.ke_name) []const u8 {
    return std.mem.span(@as([*:0]const u8, name orelse return ""));
}

fn within(range: [2]f32, valid: bool) bool {
    return valid and std.math.isFinite(range[0]) and std.math.isFinite(range[1]) and range[0] <= range[1];
}

/// Slot `create`.
fn createClip(self: ?*abi_audio_clips.c.ke_audio_clips, name_in: ?[*:0]const u8, desc_in: ?*const Desc) callconv(.c) Result {
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    const name = std.mem.span(name_in orelse return R.code(error.InvalidArgument));
    const desc = desc_in orelse return R.code(error.InvalidArgument);
    addClip(s, name, desc) catch |err| {
        log.warn("creating the clip '{s}' failed: {t}", .{ name, err });
        return R.code(err);
    };
    return R.ok;
}

fn addClip(s: *State, name: []const u8, desc: *const Desc) R.Error!void {
    const given = desc.files orelse return error.InvalidArgument;
    if (desc.file_count == 0) return error.InvalidArgument;
    var clip: Clip = .{ .volume = .{ desc.volume_min, desc.volume_max }, .pitch = .{ desc.pitch_min, desc.pitch_max }, .loop = desc.loop };
    if (!within(clip.volume, desc.volume_min >= 0) or !within(clip.pitch, desc.pitch_min > 0)) return error.InvalidArgument;
    const files = given[0..desc.file_count];
    for (files) |f| if (f == null) return error.InvalidArgument;
    if (s.clips.contains(name)) return error.AlreadyExists;

    errdefer releaseClip(s, &clip);
    try clip.files.ensureTotalCapacityPrecise(gpa, files.len);
    for (files) |f| {
        var file: File = .{ .path = try gpa.dupeZ(u8, std.mem.span(f.?)) };
        const read = readFile(s, &file);
        clip.files.appendAssumeCapacity(file);
        read catch |err| if (err == error.Pending) {
            clip.waiting += 1;
        } else return err;
    }
    const key = try gpa.dupe(u8, name);
    errdefer gpa.free(key);
    try s.clips.put(gpa, key, clip);
}

fn readFile(s: *State, file: *File) R.Error!void {
    try R.check(s.mixer.load_clip.?(s.mixer, file.path.ptr, &file.id));
}

fn releaseClip(s: *State, clip: *Clip) void {
    for (clip.files.items) |f| {
        if (f.id != no_file) s.mixer.unload_clip.?(s.mixer, f.id);
        gpa.free(f.path);
    }
    clip.files.deinit(gpa);
}

/// Slot `remove`.
fn removeClip(self: ?*abi_audio_clips.c.ke_audio_clips, name_in: ?[*:0]const u8) callconv(.c) Result {
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    const name = std.mem.span(name_in orelse return R.code(error.InvalidArgument));
    var entry = s.clips.fetchRemove(name) orelse return R.code(error.NotFound);
    releaseClip(s, &entry.value);
    gpa.free(entry.key);
    return R.ok;
}

/// The post-update-phase system: collects the files that were being read, brings the groups up to date, then the
/// sources, and stops the voices whose source is gone.
fn audioSystem(ctx_in: ?*Ctx, user: ?*anyopaque, _: f32) callconv(.c) Result {
    const s: *State = @ptrCast(@alignCast(user.?));
    const ctx = ctx_in.?;
    s.update += 1;
    collectFiles(s);

    var count: usize = 0;
    const groups = ctx.view.?(ctx, 0, &count);
    for (0..count) |i| {
        const segment = groups.?[i];
        const nodes: [*]const GroupNode = @ptrCast(@alignCast(segment.columns.?[0]));
        const places: [*]const Hierarchy = @ptrCast(@alignCast(segment.columns.?[1]));
        for (0..segment.count) |j| keepGroup(s, segment.entities.?[j], &nodes[j], places[j].parent);
    }
    dropGroups(s);
    placeGroups(s);

    const sources = ctx.view.?(ctx, 1, &count);
    for (0..count) |i| {
        const segment = sources.?[i];
        const all: [*]Source = @ptrCast(@alignCast(segment.columns.?[0]));
        for (0..segment.count) |j| keepSource(s, ctx, segment.entities.?[j], &all[j]);
    }
    dropVoices(s);
    return R.ok;
}

/// Asks again for each file still being read. One that cannot be played leaves its clip, and is logged.
fn collectFiles(s: *State) void {
    var it = s.clips.iterator();
    while (it.next()) |entry| {
        const clip = entry.value_ptr;
        if (clip.waiting == 0) continue;
        clip.waiting = 0;
        var i: usize = 0;
        while (i < clip.files.items.len) {
            const file = &clip.files.items[i];
            if (file.id == no_file) readFile(s, file) catch |err| {
                if (err != error.Pending) {
                    log.warn("the clip '{s}' lost the file {s}: {t}", .{ entry.key_ptr.*, file.path, err });
                    gpa.free(clip.files.orderedRemove(i).path);
                    continue;
                }
                clip.waiting += 1;
            };
            i += 1;
        }
    }
}

/// Creates the group of a node seen for the first time, and tells the mixer the volume and the silence that changed.
fn keepGroup(s: *State, entity: Entity, node: *const GroupNode, above: Entity) void {
    const g = s.groups.getPtr(entity) orelse created: {
        s.groups.ensureUnusedCapacity(gpa, 1) catch return;
        var id: GroupId = master;
        R.check(s.mixer.group_create.?(s.mixer, master, &id)) catch |err|
            log.warn("creating the mixer group '{s}' failed: {t}; what names it is heard through the master", .{ text(node.group), err });
        s.grouped += 1;
        s.groups.putAssumeCapacity(entity, .{ .id = id, .order = s.grouped });
        break :created s.groups.getPtr(entity).?;
    };
    g.seen = s.update;
    g.above = above;
    const name = text(node.group);
    if (!std.mem.eql(u8, g.name, name)) {
        g.name = name;
        if (name.len != 0 and groupNamed(s, name) != g) log.warn("two mixer groups are named '{s}'; the first is the one sources reach", .{name});
    }
    if (g.id == master) return;
    if (g.volume != node.volume) {
        g.volume = node.volume;
        R.check(s.mixer.group_set_volume.?(s.mixer, g.id, node.volume)) catch |err|
            log.warn("the mixer group '{s}' keeps its volume, {d} was refused: {t}", .{ name, node.volume, err });
    }
    if (g.muted != node.muted) {
        g.muted = node.muted;
        _ = s.mixer.group_set_muted.?(s.mixer, g.id, node.muted);
    }
}

fn dropGroups(s: *State) void {
    var it = s.groups.iterator();
    while (it.next()) |entry| {
        if (entry.value_ptr.seen == s.update) continue;
        if (entry.value_ptr.id != master) s.mixer.group_destroy.?(s.mixer, entry.value_ptr.id);
        s.groups.removeByPtr(entry.key_ptr);
        it = s.groups.iterator();
    }
}

/// Puts every group under the group of its parent node, or under the master. A move the mixer refuses, for the new
/// parent still being below the group, is made on a later update, once the parent moved.
fn placeGroups(s: *State) void {
    var it = s.groups.valueIterator();
    while (it.next()) |g| {
        const parent = if (s.groups.get(g.above)) |above| above.id else master;
        if (g.id == master or g.parent == parent) continue;
        if (s.mixer.group_set_parent.?(s.mixer, g.id, parent) == R.ok) g.parent = parent;
    }
}

fn groupNamed(s: *State, name: []const u8) ?*Group {
    var first: ?*Group = null;
    var it = s.groups.valueIterator();
    while (it.next()) |g| {
        if (std.mem.eql(u8, g.name, name) and (first == null or g.order < first.?.order)) first = g;
    }
    return first;
}

/// The group a source is heard through. `warned` is set when a name no group has was logged.
fn groupOf(s: *State, entity: Entity, source: *const Source, warned: *bool) GroupId {
    const name = text(source.mixer_group);
    if (name.len == 0) return master;
    if (groupNamed(s, name)) |g| return g.id;
    if (!warned.*) log.warn("the source of entity {d} names the mixer group '{s}', which does not exist; it is heard through the master", .{ entity, name });
    warned.* = true;
    return master;
}

/// Brings one source and its voice into agreement: a voice that ended ends the source, a cleared `playing` stops the
/// voice, a volume, pitch or group that changed reaches the voice, and a set `playing` without a voice starts one.
fn keepSource(s: *State, ctx: *Ctx, entity: Entity, source: *Source) void {
    const p = s.playing.getPtr(entity) orelse {
        if (source.playing) startVoice(s, ctx, entity, source);
        return;
    };
    p.seen = s.update;
    const ended = !s.mixer.voice_playing.?(s.mixer, p.voice);
    if (ended or !source.playing) {
        s.mixer.voice_stop.?(s.mixer, p.voice, 0);
        _ = s.playing.remove(entity);
        if (source.playing) finish(s, ctx, entity, source);
        return;
    }
    if (p.volume != source.volume) {
        p.volume = source.volume;
        R.check(s.mixer.voice_set_volume.?(s.mixer, p.voice, source.volume * p.drawn_volume)) catch |err|
            log.warn("the source of entity {d} keeps its volume, {d} was refused: {t}", .{ entity, source.volume, err });
    }
    if (p.pitch != source.pitch) {
        p.pitch = source.pitch;
        R.check(s.mixer.voice_set_pitch.?(s.mixer, p.voice, source.pitch * p.drawn_pitch)) catch |err|
            log.warn("the source of entity {d} keeps its pitch, {d} was refused: {t}", .{ entity, source.pitch, err });
    }
    const group = groupOf(s, entity, source, &p.warned);
    if (p.group != group and s.mixer.voice_set_group.?(s.mixer, p.voice, group) == R.ok) p.group = group;
}

/// Starts the voice of a source, once the files of its clip are read. A clip that does not exist or has nothing to
/// play, and a voice the mixer refuses, end the source and are logged.
fn startVoice(s: *State, ctx: *Ctx, entity: Entity, source: *Source) void {
    const name = text(source.clip);
    const clip = s.clips.getPtr(name) orelse {
        log.warn("the source of entity {d} names the clip '{s}', which does not exist", .{ entity, name });
        return finish(s, ctx, entity, source);
    };
    if (clip.waiting != 0) return;
    if (clip.files.items.len == 0) {
        log.warn("the source of entity {d} names the clip '{s}', which has no file to play", .{ entity, name });
        return finish(s, ctx, entity, source);
    }
    const random = s.random.random();
    var p: Playing = .{
        .voice = no_voice,
        .drawn_volume = draw(random, clip.volume),
        .drawn_pitch = draw(random, clip.pitch),
        .volume = source.volume,
        .pitch = source.pitch,
        .group = undefined,
        .warned = false,
        .seen = s.update,
    };
    p.group = groupOf(s, entity, source, &p.warned);
    const desc: abi_audio_mixer.c.ke_audio_voice_desc = .{
        .clip = clip.files.items[random.uintLessThan(usize, clip.files.items.len)].id,
        .group = p.group,
        .volume = p.volume * p.drawn_volume,
        .pitch = p.pitch * p.drawn_pitch,
        .pan = 0,
        .delay = 0,
        .fade_in = 0,
        .loop = clip.loop,
    };
    start(s, entity, &desc, &p) catch |err| {
        log.warn("starting the clip '{s}' for entity {d} failed: {t}", .{ name, entity, err });
        finish(s, ctx, entity, source);
    };
}

fn start(s: *State, entity: Entity, desc: *const abi_audio_mixer.c.ke_audio_voice_desc, p: *Playing) R.Error!void {
    try s.playing.ensureUnusedCapacity(gpa, 1);
    try R.check(s.mixer.voice_start.?(s.mixer, desc, &p.voice));
    s.playing.putAssumeCapacity(entity, p.*);
}

fn draw(random: std.Random, range: [2]f32) f32 {
    return range[0] + (range[1] - range[0]) * random.float(f32);
}

/// Ends a source that stopped by itself: its node is destroyed when released when done, and told otherwise.
fn finish(s: *State, ctx: *Ctx, entity: Entity, source: *Source) void {
    source.playing = false;
    const commands = ctx.commands.?(ctx).?;
    if (source.release == abi_audio_components.c.KE_AUDIO_RELEASE_WHEN_DONE) {
        R.check(commands.despawn.?(commands, entity)) catch |err|
            log.warn("destroying the finished source of entity {d} failed: {t}", .{ entity, err });
        return;
    }
    if (!s.nodes.handles.?(s.nodes, entity, s.finished)) return;
    R.check(s.nodes.raise.?(s.nodes, commands, s.finished, entity, null, 0)) catch |err|
        log.warn("the end of the source of entity {d} could not be raised: {t}", .{ entity, err });
}

fn dropVoices(s: *State) void {
    var it = s.playing.iterator();
    while (it.next()) |entry| {
        if (entry.value_ptr.seen == s.update) continue;
        s.mixer.voice_stop.?(s.mixer, entry.value_ptr.voice, 0);
        s.playing.removeByPtr(entry.key_ptr);
        it = s.playing.iterator();
    }
}

fn free(s: *State) void {
    var playing = s.playing.valueIterator();
    while (playing.next()) |p| s.mixer.voice_stop.?(s.mixer, p.voice, 0);
    s.playing.deinit(gpa);
    var groups = s.groups.valueIterator();
    while (groups.next()) |g| if (g.id != master) s.mixer.group_destroy.?(s.mixer, g.id);
    s.groups.deinit(gpa);
    var clips = s.clips.iterator();
    while (clips.next()) |entry| {
        releaseClip(s, entry.value_ptr);
        gpa.free(entry.key_ptr.*);
    }
    s.clips.deinit(gpa);
    gpa.destroy(s);
}

/// The handle's `destroy`.
fn destroy(self: ?*abi_audio_clips.c.ke_audio_clips) callconv(.c) void {
    const s = stateOf(self) orelse return;
    _ = s.schedule.unregister_system.?(s.schedule, s.system);
    free(s);
}

pub export fn ke_audio_sources_create(
    ecs: ?*abi_ecs.c.ke_ecs,
    mixer: ?*Mixer,
    types: ?*abi_node_types.c.ke_node_types,
    nodes: ?*abi_nodes.c.ke_nodes,
    post_update: ?*abi_schedule.c.ke_schedule,
    post_update_set: abi_schedule.c.ke_schedule_set_id,
    settings: ?*abi_settings.c.ke_settings,
    out_clips: ?*abi_audio_clips.c.ke_audio_clips_handle,
) callconv(.c) Result {
    const out = out_clips orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    if (ecs == null or mixer == null or types == null or nodes == null or post_update == null or settings == null) return R.code(error.InvalidArgument);
    out.* = create(ecs.?, mixer.?, types.?, nodes.?, post_update.?, post_update_set, settings.?) catch |err| {
        log.warn("creating the audio sources failed: {t}", .{err});
        return R.code(err);
    };
    return R.ok;
}

fn create(ecs: *abi_ecs.c.ke_ecs, mixer: *Mixer, types: *abi_node_types.c.ke_node_types, nodes: *abi_nodes.c.ke_nodes, schedule: *abi_schedule.c.ke_schedule, set: abi_schedule.c.ke_schedule_set_id, settings: *abi_settings.c.ke_settings) R.Error!abi_audio_clips.c.ke_audio_clips_handle {
    const given = try settings_schema.read(Settings, settings);
    const s = try gpa.create(State);
    errdefer free(s);
    s.* = .{
        .api = .{ .handle = s, .create = createClip, .remove = removeClip },
        .mixer = mixer,
        .nodes = nodes,
        .schedule = schedule,
        .set = .{set},
        .random = .init(given.seed),
    };
    const event: abi_node_types.c.ke_event_desc = .{ .name = abi_audio_components.c.KE_AUDIO_EVENT_FINISHED, .form = abi_node_types.c.KE_EVENT_ADDRESSED };
    try R.check(types.register_event.?(types, &event, &s.finished));

    var group: abi_ecs.c.ke_component_id = no_event;
    var hierarchy: abi_ecs.c.ke_component_id = no_event;
    var source: abi_ecs.c.ke_component_id = no_event;
    try R.check(ecs.component_register.?(ecs, &abi_audio_contract.c.ke_audio_mixer_group_desc, &group));
    try R.check(ecs.component_register.?(ecs, &abi_framework_components.c.ke_hierarchy_desc, &hierarchy));
    try R.check(ecs.component_register.?(ecs, &abi_audio_contract.c.ke_audio_source_desc, &source));
    s.terms = .{
        .{ .component = group, .access = abi_ecs.c.KE_ECS_ACCESS_READ },
        .{ .component = hierarchy, .access = abi_ecs.c.KE_ECS_ACCESS_READ },
        .{ .component = source, .access = abi_ecs.c.KE_ECS_ACCESS_WRITE },
    };
    s.queries = .{ .{ .terms = s.terms[0..].ptr, .term_count = 2 }, .{ .terms = s.terms[2..].ptr, .term_count = 1 } };
    const desc: abi_schedule.c.ke_schedule_system_desc = .{
        .name = "audio.sources",
        .user_data = s,
        .execute = audioSystem,
        .queries = &s.queries,
        .query_count = s.queries.len,
        .sets = &s.set,
        .set_count = 1,
    };
    try R.check(schedule.register_system.?(schedule, &desc, &s.system));
    return .{ .ref = &s.api, .destroy = destroy };
}

const testing = std.testing;
const zsub = @import("zsub");

/// A mixer that records what it is told of its last voice and of its groups.
const FakeMixer = struct {
    var held: i32 = 0;
    var started: u32 = 0;
    var stopped: u32 = 0;
    var heard: bool = true;
    var reading: bool = false;
    var missing: bool = false;
    var last: abi_audio_mixer.c.ke_audio_voice_desc = undefined;
    var volume: f32 = 0;
    var pitch: f32 = 0;
    var group: GroupId = master;
    var made: u32 = 0;
    var parents: [8]GroupId = undefined;
    var gains: [8]f32 = undefined;
    var muted: [8]bool = undefined;
    var alive: [8]bool = undefined;

    fn api() Mixer {
        held = 0;
        started = 0;
        stopped = 0;
        heard = true;
        reading = false;
        missing = false;
        group = master;
        made = 0;
        parents = @splat(master);
        gains = @splat(1);
        muted = @splat(false);
        alive = @splat(false);
        var a = std.mem.zeroes(Mixer);
        a.load_clip = load;
        a.unload_clip = unload;
        a.voice_start = begin;
        a.voice_stop = stop;
        a.voice_playing = isPlaying;
        a.voice_set_volume = setVolume;
        a.voice_set_pitch = setPitch;
        a.voice_set_group = setGroup;
        a.group_create = groupCreate;
        a.group_destroy = groupDestroy;
        a.group_set_parent = groupParent;
        a.group_set_volume = groupVolume;
        a.group_set_muted = groupMuted;
        return a;
    }

    fn load(_: [*c]Mixer, path: [*c]const u8, out: [*c]FileId) callconv(.c) Result {
        if (missing) return R.code(error.NotFound);
        if (reading) return R.code(error.Pending);
        held += 1;
        out.* = path[0];
        return R.ok;
    }

    fn unload(_: [*c]Mixer, _: FileId) callconv(.c) void {
        held -= 1;
    }

    fn begin(_: [*c]Mixer, desc: ?*const abi_audio_mixer.c.ke_audio_voice_desc, out: [*c]VoiceId) callconv(.c) Result {
        if (!(desc.?.pitch > 0)) return R.code(error.InvalidArgument);
        started += 1;
        last = desc.?.*;
        group = last.group;
        out.* = started;
        return R.ok;
    }

    fn stop(_: [*c]Mixer, _: VoiceId, _: f32) callconv(.c) void {
        stopped += 1;
    }

    fn isPlaying(_: [*c]Mixer, _: VoiceId) callconv(.c) bool {
        return heard;
    }

    fn setVolume(_: [*c]Mixer, _: VoiceId, v: f32) callconv(.c) Result {
        volume = v;
        return R.ok;
    }

    fn setPitch(_: [*c]Mixer, _: VoiceId, v: f32) callconv(.c) Result {
        pitch = v;
        return R.ok;
    }

    fn setGroup(_: [*c]Mixer, _: VoiceId, g: GroupId) callconv(.c) Result {
        group = g;
        return R.ok;
    }

    fn groupCreate(_: [*c]Mixer, parent: GroupId, out: [*c]GroupId) callconv(.c) Result {
        made += 1;
        parents[made] = parent;
        alive[made] = true;
        out.* = made;
        return R.ok;
    }

    fn groupDestroy(_: [*c]Mixer, g: GroupId) callconv(.c) void {
        alive[g] = false;
        for (&parents) |*p| {
            if (p.* == g) p.* = parents[g];
        }
    }

    fn groupParent(_: [*c]Mixer, g: GroupId, parent: GroupId) callconv(.c) Result {
        parents[g] = parent;
        return R.ok;
    }

    fn groupVolume(_: [*c]Mixer, g: GroupId, v: f32) callconv(.c) Result {
        gains[g] = v;
        return R.ok;
    }

    fn groupMuted(_: [*c]Mixer, g: GroupId, m: bool) callconv(.c) Result {
        muted[g] = m;
        return R.ok;
    }
};

const finished_id = 71;
const source_entity = 5;

/// The nodes of a test: one source of entity 5 and groups of entities 10, 11 and on, and the calls the system makes.
const Rig = struct {
    var mixer: Mixer = undefined;
    var sources: [1]Source = undefined;
    var source_count: usize = 1;
    var groups: [3]GroupNode = undefined;
    var places: [3]Hierarchy = undefined;
    var group_count: usize = 0;
    var segment: abi_ecs.c.ke_ecs_segment = undefined;
    var columns: [2]?*anyopaque = undefined;
    const source_entities = [_]Entity{source_entity};
    const group_entities = [_]Entity{ 10, 11, 12 };

    ecs: zsub.For(abi_ecs.c.ke_ecs),
    types: zsub.For(abi_node_types.c.ke_node_types),
    nodes: zsub.For(abi_nodes.c.ke_nodes),
    schedule: zsub.For(abi_schedule.c.ke_schedule),
    commands: zsub.For(abi_ecs.c.ke_ecs_commands),
    ctx: Ctx,
    h: abi_audio_clips.c.ke_audio_clips_handle,

    fn init(r: *Rig) !void {
        mixer = FakeMixer.api();
        sources = .{.{ .clip = "hit", .volume = 1, .pitch = 1, .playing = true }};
        source_count = 1;
        group_count = 0;
        groups = @splat(.{ .volume = 1 });
        places = @splat(std.mem.zeroes(Hierarchy));
        try r.ecs.init();
        try r.types.init();
        try r.nodes.init();
        try r.schedule.init();
        try r.commands.init();
        _ = r.nodes.when(.handles).returns(true);
        r.ctx = std.mem.zeroes(Ctx);
        r.ctx.handle = r.commands.api();
        r.ctx.view = view;
        r.ctx.commands = commandsOf;
        var settings = settings_schema.Fixed.init(&.{.{ .key = "seed", .value = .{ .int = 7 } }});
        try R.check(ke_audio_sources_create(r.ecs.api(), &mixer, r.types.api(), r.nodes.api(), r.schedule.api(), 3, &settings.api, &r.h));
        stateOf(r.h.ref).?.finished = finished_id;
    }

    fn deinit(r: *Rig) void {
        r.h.destroy.?(r.h.ref);
        r.commands.deinit();
        r.schedule.deinit();
        r.nodes.deinit();
        r.types.deinit();
        r.ecs.deinit();
    }

    fn commandsOf(ctx: ?*Ctx) callconv(.c) ?*abi_ecs.c.ke_ecs_commands {
        return @ptrCast(@alignCast(ctx.?.handle));
    }

    fn view(_: [*c]Ctx, query: u32, out_count: [*c]usize) callconv(.c) [*c]const abi_ecs.c.ke_ecs_segment {
        segment = std.mem.zeroes(abi_ecs.c.ke_ecs_segment);
        segment.columns = &columns;
        if (query == 0) {
            columns = .{ &groups, &places };
            segment.entities = &group_entities;
            segment.count = group_count;
        } else {
            columns = .{ &sources, null };
            segment.entities = &source_entities;
            segment.count = source_count;
        }
        out_count.* = 1;
        return &segment;
    }

    fn tick(r: *Rig) !void {
        try testing.expectEqual(R.ok, audioSystem(&r.ctx, stateOf(r.h.ref).?, 0));
    }

    fn clip(r: *Rig, name: [*:0]const u8, desc: Desc) R.Error!void {
        try R.check(r.h.ref.?.create.?(r.h.ref, name, &desc));
    }

    fn hit(r: *Rig) !void {
        try r.clip("hit", plain(&.{"a.wav"}));
    }
};

fn plain(files: []const ?[*:0]const u8) Desc {
    return .{ .files = files.ptr, .file_count = @intCast(files.len), .volume_min = 1, .volume_max = 1, .pitch_min = 1, .pitch_max = 1, .loop = false };
}

test "a playing source starts one voice of its clip and keeps it while it is heard" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    var looping = plain(&.{"a.wav"});
    looping.loop = true;
    try r.clip("hit", looping);
    try r.tick();
    try r.tick();
    try testing.expectEqual(@as(u32, 1), FakeMixer.started);
    try testing.expectEqual(@as(FileId, 'a'), FakeMixer.last.clip);
    try testing.expect(FakeMixer.last.loop);
    try testing.expectEqual(@as(GroupId, master), FakeMixer.last.group);
    try testing.expect(Rig.sources[0].playing);
}

test "a source waits for the files of its clip" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    FakeMixer.reading = true;
    try r.hit();
    try r.tick();
    try testing.expectEqual(@as(u32, 0), FakeMixer.started);
    try testing.expect(Rig.sources[0].playing);
    FakeMixer.reading = false;
    try r.tick();
    try testing.expectEqual(@as(u32, 1), FakeMixer.started);
}

test "a file that turns out missing leaves its clip, and a clip without files ends the source" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    FakeMixer.reading = true;
    try r.hit();
    FakeMixer.missing = true;
    try r.tick();
    try testing.expectEqual(@as(u32, 0), FakeMixer.started);
    try testing.expect(!Rig.sources[0].playing);
    try r.nodes.received(.raise).times(1);
}

test "a clip that reaches its end clears playing and tells the node" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    try r.hit();
    try r.tick();
    FakeMixer.heard = false;
    try r.tick();
    try r.tick();
    try testing.expect(!Rig.sources[0].playing);
    try testing.expectEqual(@as(u32, 1), FakeMixer.started);
    try r.nodes.received(.raise).times(1);
    try r.commands.received(.despawn).never();
}

test "a node that does not handle the end is told nothing" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    _ = r.nodes.when(.handles).returns(false);
    try r.hit();
    try r.tick();
    FakeMixer.heard = false;
    try r.tick();
    try testing.expect(!Rig.sources[0].playing);
    try r.nodes.received(.raise).never();
}

test "a source released when done is destroyed at the end of its clip" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    Rig.sources[0].release = abi_audio_components.c.KE_AUDIO_RELEASE_WHEN_DONE;
    try r.hit();
    try r.tick();
    FakeMixer.heard = false;
    try r.tick();
    try r.commands.received(.despawn).times(1);
    try r.nodes.received(.raise).never();
}

test "clearing playing stops the voice without an event, and setting it starts another" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    try r.hit();
    try r.tick();
    Rig.sources[0].playing = false;
    try r.tick();
    try testing.expectEqual(@as(u32, 1), FakeMixer.stopped);
    try r.nodes.received(.raise).never();
    Rig.sources[0].playing = true;
    try r.tick();
    try testing.expectEqual(@as(u32, 2), FakeMixer.started);
}

test "a source that names no clip, or has a pitch that plays nothing, ends" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    try r.tick();
    try testing.expect(!Rig.sources[0].playing);
    try r.hit();
    Rig.sources[0].playing = true;
    Rig.sources[0].pitch = 0;
    try r.tick();
    try testing.expect(!Rig.sources[0].playing);
    try testing.expectEqual(@as(u32, 0), FakeMixer.started);
}

test "a volume and a pitch that change reach the voice, times what the clip drew" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    var desc = plain(&.{"a.wav"});
    desc.volume_min = 0.5;
    desc.volume_max = 0.5;
    desc.pitch_min = 2;
    desc.pitch_max = 2;
    try r.clip("hit", desc);
    try r.tick();
    try testing.expectEqual(@as(f32, 0.5), FakeMixer.last.volume);
    try testing.expectEqual(@as(f32, 2), FakeMixer.last.pitch);
    Rig.sources[0].volume = 0.5;
    Rig.sources[0].pitch = 1.5;
    try r.tick();
    try testing.expectEqual(@as(f32, 0.25), FakeMixer.volume);
    try testing.expectEqual(@as(f32, 3), FakeMixer.pitch);
}

test "each start draws a file, a volume and a pitch within the clip's ranges" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    var desc = plain(&.{ "a.wav", "b.wav" });
    desc.volume_min = 0.5;
    desc.pitch_max = 1.2;
    try r.clip("hit", desc);
    var files = [_]u32{ 0, 0 };
    var quietest: f32 = 1;
    var loudest: f32 = 0;
    for (0..64) |_| {
        Rig.sources[0].playing = true;
        try r.tick();
        files[FakeMixer.last.clip - 'a'] += 1;
        quietest = @min(quietest, FakeMixer.last.volume);
        loudest = @max(loudest, FakeMixer.last.volume);
        try testing.expect(FakeMixer.last.pitch >= 1 and FakeMixer.last.pitch <= 1.2);
        Rig.sources[0].playing = false;
        try r.tick();
    }
    try testing.expect(files[0] > 0 and files[1] > 0);
    try testing.expect(quietest >= 0.5 and quietest < 0.7 and loudest > 0.8 and loudest <= 1);
}

test "a source is heard through the group it names, whatever the order they appear in" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    Rig.sources[0].mixer_group = "music";
    try r.hit();
    try r.tick();
    try testing.expectEqual(@as(GroupId, master), FakeMixer.group);
    Rig.groups[0].group = "music";
    Rig.group_count = 1;
    try r.tick();
    try testing.expectEqual(@as(GroupId, 1), FakeMixer.group);
    Rig.group_count = 0;
    try r.tick();
    try testing.expectEqual(@as(GroupId, master), FakeMixer.group);
    try testing.expect(!FakeMixer.alive[1]);
}

test "of two groups with one name the first is the one reached" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    Rig.sources[0].mixer_group = "music";
    Rig.groups[0].group = "music";
    Rig.groups[1].group = "music";
    Rig.group_count = 2;
    try r.hit();
    try r.tick();
    try testing.expectEqual(@as(GroupId, 1), FakeMixer.last.group);
}

test "a group follows its node's volume, silence and parent" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    Rig.group_count = 2;
    Rig.groups[1].volume = 0.25;
    Rig.places[1].parent = Rig.group_entities[0];
    try r.tick();
    try testing.expectEqual(@as(f32, 0.25), FakeMixer.gains[2]);
    try testing.expectEqual(@as(GroupId, 1), FakeMixer.parents[2]);
    Rig.groups[1].muted = true;
    Rig.places[1].parent = 99;
    try r.tick();
    try testing.expect(FakeMixer.muted[2]);
    try testing.expectEqual(@as(GroupId, master), FakeMixer.parents[2]);
}

test "a source whose node is gone is stopped" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    try r.hit();
    try r.tick();
    Rig.source_count = 0;
    try r.tick();
    try testing.expectEqual(@as(u32, 1), FakeMixer.stopped);
}

test "a clip removed frees its name and its files" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    try r.clip("hit", plain(&.{ "a.wav", "b.wav" }));
    try testing.expectError(error.AlreadyExists, r.hit());
    try testing.expectEqual(@as(i32, 2), FakeMixer.held);
    try R.check(r.h.ref.?.remove.?(r.h.ref, "hit"));
    try testing.expectEqual(@as(i32, 0), FakeMixer.held);
    try testing.expectError(error.NotFound, R.check(r.h.ref.?.remove.?(r.h.ref, "hit")));
    try r.hit();
}

test "a clip without files, with a file known to be missing or with a range that is not one is refused" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    try testing.expectError(error.InvalidArgument, r.clip("hit", plain(&.{})));
    try testing.expectError(error.InvalidArgument, r.clip("hit", plain(&.{ "a.wav", null })));
    var reversed = plain(&.{"a.wav"});
    reversed.volume_min = 2;
    try testing.expectError(error.InvalidArgument, r.clip("hit", reversed));
    var silent = plain(&.{"a.wav"});
    silent.pitch_min = 0;
    try testing.expectError(error.InvalidArgument, r.clip("hit", silent));
    FakeMixer.missing = true;
    try testing.expectError(error.NotFound, r.hit());
    try testing.expectEqual(@as(i32, 0), FakeMixer.held);
}

test "slots refuse a null clips or name" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    const desc = plain(&.{"a.wav"});
    try testing.expectError(error.InvalidArgument, R.check(createClip(null, "hit", &desc)));
    try testing.expectError(error.InvalidArgument, R.check(createClip(r.h.ref, null, &desc)));
    try testing.expectError(error.InvalidArgument, R.check(createClip(r.h.ref, "hit", null)));
    try testing.expectError(error.InvalidArgument, R.check(removeClip(null, "hit")));
    try testing.expectError(error.InvalidArgument, R.check(removeClip(r.h.ref, null)));
}

test "a missing dependency or an unknown setting is refused and leaves the handle zeroed" {
    var r: Rig = undefined;
    try r.init();
    defer r.deinit();
    var h: abi_audio_clips.c.ke_audio_clips_handle = undefined;
    var none = settings_schema.Fixed.init(&.{});
    var unknown = settings_schema.Fixed.init(&.{.{ .key = "sede", .value = .{ .int = 7 } }});
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_sources_create(r.ecs.api(), null, r.types.api(), r.nodes.api(), r.schedule.api(), 3, &none.api, &h)));
    try testing.expectError(error.InvalidArgument, R.check(ke_audio_sources_create(r.ecs.api(), &Rig.mixer, r.types.api(), r.nodes.api(), r.schedule.api(), 3, &unknown.api, &h)));
    try testing.expect(h.ref == null and h.destroy == null);
}
