//! Scene files: reads a scene file and records, into the commands it is given, a node of the
//! declared type for each entry, with the values its blocks write over the components' defaults.

const std = @import("std");

const c = @import("c");
const abi_asset_resolver = @import("abi_asset_resolver");
const abi_ecs = @import("abi_ecs");
const abi_ecs_components = @import("abi_ecs_components");
const abi_ecs_variant = @import("abi_ecs_variant");
const abi_node_ids = @import("abi_node_ids");
const abi_node_types = @import("abi_node_types");
const abi_nodes = @import("abi_nodes");
const abi_scene_files = @import("abi_scene_files");
const abi_io = @import("abi_io");
const abi_result = @import("abi_result");
const part = @import("part");
const abi_part = @import("abi_part");
const abi_schedule = @import("abi_schedule");
const abi_settings = @import("abi_settings");
const heap = @import("heap");
const settings_schema = @import("settings_schema");
const pending_reads = @import("pending_reads");
const fields_apply = @import("component_fields_apply.zig");
const values = @import("scene_values.zig");
const names_mod = @import("scene_names.zig");
const Arena = values.Arena;
const NameMap = names_mod.NameMap;

const R = @import("result").Result(.{});
const log = std.log.scoped(.framework);

const Entity = abi_ecs.c.ke_entity;
const Cid = abi_ecs.c.ke_component_id;
const invalid = abi_ecs_components.c.KE_ENTITY_INVALID;
const res_prefix = "res://";
const base_type = "node";
const type_tag_prefix = "node.";
const format_version: i64 = 2;
const component_alignment: std.mem.Alignment = .@"16";

/// Created by `ke_scene_files_create` and freed by `vtDestroy`. It holds only borrowed services;
/// what one instantiate reads lives in an arena of that call. With a first scene, `opener` is the
/// system of the first scene hook, whose user data is this record, and `opened` turns true on its
/// first run.
const State = struct {
    api: abi_scene_files.c.ke_scene_files,
    ecs: *abi_ecs.c.ke_ecs,
    types: *abi_node_types.c.ke_node_types,
    nodes: *abi_nodes.c.ke_nodes,
    assets: *abi_asset_resolver.c.ke_asset_resolver,
    io: *abi_io.c.ke_io,
    reads: pending_reads.Reads,
    first_schedule: *abi_schedule.c.ke_schedule,
    first_set: [1]abi_schedule.c.ke_schedule_set_id,
    first_scene: @FieldType(abi_scene_files.c.ke_scene_slot_component, "path") = std.mem.zeroes(@FieldType(abi_scene_files.c.ke_scene_slot_component, "path")),
    opener: ?abi_schedule.c.ke_schedule_system_id = null,
    opened: bool = false,
};

/// The settings' own shape: the `res://` path of the scene opened on the first run of the first
/// scene hook, none by default.
const Settings = struct {
    first_scene: ?[:0]const u8 = null,
};

fn stateOf(self: ?*abi_scene_files.c.ke_scene_files) ?*State {
    const api = self orelse return null;
    return @ptrCast(@alignCast(api.handle orelse return null));
}

/// The bytes one component of the node being read will be attached with: its defaults, then
/// every block written for it, in the order they are read.
const Pending = struct {
    cid: Cid,
    bytes: []align(16) u8,
};

/// A node the load spawned and what it will be attached with once every reference is resolved.
const LoadedNode = struct {
    entity: Entity,
    name: [*:0]const u8,
    parent: Entity,
    pending: std.ArrayList(Pending),
};

/// A node reference written as a path from the node that holds it, and the place it is written to.
const NodeRef = struct {
    from: Entity,
    slot: *u64,
    path: [*:0]const u8,
};

/// What one instantiate works with: the queue it records into and the arena its reads live in.
const Load = struct {
    s: *State,
    commands: *abi_ecs.c.ke_ecs_commands,
    arena: Arena,
    touched: std.ArrayList([]u8) = .empty,
    nodes: std.ArrayList(LoadedNode) = .empty,
    refs: std.ArrayList(NodeRef) = .empty,

    fn freeNodes(load: *Load) void {
        for (load.nodes.items) |*n| freePending(&n.pending);
        load.nodes.deinit(heap.gpa);
        load.refs.deinit(heap.gpa);
    }

    fn recordOf(load: *Load, entity: Entity) ?*LoadedNode {
        for (load.nodes.items) |*n| if (n.entity == entity) return n;
        return null;
    }

    fn childNamed(load: *Load, parent: Entity, name: []const u8) ?Entity {
        var found: ?Entity = null;
        for (load.nodes.items) |n| {
            if (n.parent != parent or !std.mem.eql(u8, std.mem.span(n.name), name)) continue;
            if (found != null) return null;
            found = n.entity;
        }
        return found;
    }

    fn resolveRef(load: *Load, from: Entity, path: []const u8) ?Entity {
        if (path.len == 0 or path[0] == '/') return null;
        var at = from;
        var segments = std.mem.splitScalar(u8, path, '/');
        while (segments.next()) |segment| {
            if (segment.len == 0 or std.mem.eql(u8, segment, ".")) continue;
            if (std.mem.eql(u8, segment, "..")) {
                const up = (load.recordOf(at) orelse return null).parent;
                if (load.recordOf(up) == null) return null;
                at = up;
                continue;
            }
            at = load.childNamed(at, segment) orelse return null;
        }
        return at;
    }

    fn finish(load: *Load) R.Error!void {
        var unresolved = false;
        for (load.refs.items) |ref| {
            ref.slot.* = load.resolveRef(ref.from, std.mem.span(ref.path)) orelse {
                log.warn("scene files: the node reference '{s}' of a node does not lead to a node of the scene", .{ref.path});
                unresolved = true;
                continue;
            };
        }
        if (unresolved) return error.InvalidArgument;
        for (load.nodes.items) |n| {
            for (n.pending.items) |p| try R.check(load.commands.attach.?(load.commands, n.entity, p.cid, p.bytes.ptr, p.bytes.len));
        }
    }

    fn takeRef(context: ?*anyopaque, slot: *u64, path: [*:0]const u8) bool {
        const sink: *RefSink = @ptrCast(@alignCast(context.?));
        sink.load.refs.append(heap.gpa, .{ .from = sink.from, .slot = slot, .path = path }) catch return false;
        return true;
    }

    fn touch(load: *Load, path: [*:0]const u8) R.Error!void {
        const owned = try heap.gpa.dupe(u8, std.mem.span(path));
        load.touched.append(heap.gpa, owned) catch {
            heap.gpa.free(owned);
            return error.OutOfMemory;
        };
    }

    fn forgetTouched(load: *Load) void {
        for (load.touched.items) |path| {
            load.s.reads.forget(path);
            heap.gpa.free(path);
        }
        load.touched.deinit(heap.gpa);
    }
};

fn structural(comptime fmt: []const u8, args: anytype) R.Error {
    log.warn(fmt, args);
    return error.InvalidArgument;
}

fn pathDirname(path: []const u8) []const u8 {
    const idx = std.mem.lastIndexOfAny(u8, path, "/\\") orelse return ".";
    return path[0..idx];
}

fn resolvePath(s: *const State, base_dir: []const u8, ref: [*:0]const u8, out: []u8) R.Error!void {
    const r = std.mem.span(ref);
    if (std.mem.startsWith(u8, r, res_prefix)) {
        R.check(s.assets.resolve_path.?(s.assets, ref, out.ptr, out.len)) catch |err| {
            log.warn("scene files: the asset resolver could not resolve '{s}'", .{r});
            return err;
        };
        return;
    }
    const absolute = r.len > 0 and (r[0] == '/' or (r.len > 1 and r[1] == ':'));
    const written = if (absolute) std.fmt.bufPrintZ(out, "{s}", .{r}) else std.fmt.bufPrintZ(out, "{s}/{s}", .{ base_dir, r });
    _ = written catch return structural("scene files: the path '{s}' does not fit", .{r});
}

fn checkHeader(root: *c.toml_table_t) R.Error!void {
    var i: c_int = 0;
    while (c.toml_key_in(root, i)) |key| : (i += 1) {
        const k = std.mem.span(key);
        if (std.mem.eql(u8, k, "entity") or std.mem.eql(u8, k, "scene")) continue;
        return structural("scene files: top-level key '{s}' is not entity or scene", .{k});
    }
    const header = c.toml_table_in(root, "scene") orelse return;
    var j: c_int = 0;
    while (c.toml_key_in(header, j)) |key| : (j += 1) {
        if (std.mem.eql(u8, std.mem.span(key), "version")) continue;
        return structural("scene files: [scene] key '{s}' is not version", .{key});
    }
    const version = c.toml_int_in(header, "version");
    if (version.ok != 0 and version.u.i != format_version) {
        return structural("scene files: format version {d} is not {d}", .{ version.u.i, format_version });
    }
}

fn entryKey(key: []const u8) bool {
    for ([_][]const u8{ "name", "parent", "scene", "type" }) |known| {
        if (std.mem.eql(u8, key, known)) return true;
    }
    return false;
}

fn lookup(s: *State, comptime fmt: []const u8, args: anytype) ?abi_ecs_components.c.ke_component_meta {
    const z = std.fmt.allocPrintSentinel(heap.gpa, fmt, args, 0) catch return null;
    defer heap.gpa.free(z);
    var meta = std.mem.zeroes(abi_ecs_components.c.ke_component_meta);
    if (!s.ecs.component_lookup.?(s.ecs, z.ptr, &meta)) return null;
    return meta;
}

fn resolveBlock(s: *State, tag: Cid, type_name: []const u8, block: []const u8) ?abi_ecs_components.c.ke_component_meta {
    if (lookup(s, "{s}", .{block})) |meta| {
        if (s.nodes.carries.?(s.nodes, tag, meta.cid)) return meta;
    }
    const dot = std.mem.lastIndexOfScalar(u8, type_name, '.') orelse return null;
    const meta = lookup(s, "{s}.{s}", .{ type_name[0..dot], block }) orelse return null;
    return if (s.nodes.carries.?(s.nodes, tag, meta.cid)) meta else null;
}

fn pendingFor(s: *State, pending: *std.ArrayList(Pending), tag: Cid, meta: abi_ecs_components.c.ke_component_meta) R.Error!*Pending {
    for (pending.items) |*p| if (p.cid == meta.cid) return p;
    const bytes = heap.gpa.alignedAlloc(u8, component_alignment, meta.size) catch return error.OutOfMemory;
    if (s.nodes.initial.?(s.nodes, tag, meta.cid)) |born| @memcpy(bytes, @as([*]const u8, @ptrCast(born))[0..meta.size]) else @memset(bytes, 0);
    pending.append(heap.gpa, .{ .cid = meta.cid, .bytes = bytes }) catch {
        heap.gpa.free(bytes);
        return error.OutOfMemory;
    };
    return &pending.items[pending.items.len - 1];
}

const RefSink = struct { load: *Load, from: Entity };

fn writeBlocks(load: *Load, node: Entity, tbl: *c.toml_table_t, tag: Cid, type_name: []const u8, pending: *std.ArrayList(Pending)) R.Error!void {
    const s = load.s;
    var sink: RefSink = .{ .load = load, .from = node };
    const host: fields_apply.Host = .{ .nodes = s.nodes, .context = &sink, .node_ref = Load.takeRef };
    var i: c_int = 0;
    while (c.toml_key_in(tbl, i)) |key_z| : (i += 1) {
        const key = std.mem.span(key_z);
        if (std.mem.eql(u8, key, "connect")) {
            return structural("scene files: [[entity.connect]] is not read; a node raises an event instead", .{});
        }
        const block = c.toml_table_in(tbl, key_z) orelse {
            if (entryKey(key)) continue;
            return structural("scene files: entry key '{s}' is not name, parent, scene, type or a component block", .{key});
        };
        const meta = resolveBlock(s, tag, type_name, key) orelse
            return structural("scene files: a node of type '{s}' carries no component '{s}'", .{ type_name, key });
        const meta_fields = meta.fields orelse
            return structural("scene files: component '{s}' has no field table", .{key});
        const p = try pendingFor(s, pending, tag, meta);
        const entries = values.buildEntries(&load.arena, block) orelse continue;
        if (fields_apply.apply(s.ecs, host, p.bytes.ptr, entries.ptr, @intCast(entries.len), meta_fields, meta.field_count)) |refusing| {
            return structural("scene files: field '{s}' of '{s}' cannot hold the value written for it", .{ refusing.name.?, key });
        }
        for (entries) |entry| {
            if (!entry.consumed) return structural("scene files: component '{s}' has no field '{s}'", .{ key, entry.key.? });
        }
    }
}

fn freePending(pending: *std.ArrayList(Pending)) void {
    for (pending.items) |p| heap.gpa.free(p.bytes);
    pending.deinit(heap.gpa);
}

/// The first entry of a file read for a referencing entry takes that entry's name and blocks;
/// every entry without a parent of its own goes under the parent.
const Outer = struct {
    name: ?[*:0]const u8 = null,
    parent: Entity = invalid,
    table: ?*c.toml_table_t = null,
};

fn processEntry(load: *Load, base_dir: []const u8, tbl: *c.toml_table_t, names: *NameMap, outer: Outer) R.Error!Entity {
    const s = load.s;
    const name_d = c.toml_string_in(tbl, "name");
    defer if (name_d.ok != 0) std.c.free(name_d.u.s);
    if (name_d.ok == 0 and outer.name == null) return structural("scene files: an entry has no name", .{});
    const name: [*:0]const u8 = outer.name orelse name_d.u.s;

    var parent = outer.parent;
    const parent_d = c.toml_string_in(tbl, "parent");
    if (parent_d.ok != 0) {
        defer std.c.free(parent_d.u.s);
        parent = switch (names.find(std.mem.span(parent_d.u.s))) {
            .one => |e| e,
            .none => return structural("scene files: parent '{s}' is not an entry declared before it", .{parent_d.u.s}),
            .ambiguous => return structural("scene files: parent '{s}' names more than one entry", .{parent_d.u.s}),
        };
    }

    const type_d = c.toml_string_in(tbl, "type");
    defer if (type_d.ok != 0) std.c.free(type_d.u.s);
    const scene_d = c.toml_string_in(tbl, "scene");
    if (scene_d.ok != 0) {
        defer std.c.free(scene_d.u.s);
        if (type_d.ok != 0) return structural("scene files: '{s}' names both a scene and a type; a node has one type", .{name});
        var path: [std.fs.max_path_bytes]u8 = undefined;
        try resolvePath(s, base_dir, scene_d.u.s, &path);
        const root = try loadFile(load, @ptrCast(&path), .{ .name = name, .parent = parent, .table = tbl });
        if (name_d.ok != 0) names.put(name_d.u.s, root) catch return error.OutOfMemory;
        return root;
    }

    const type_name: []const u8 = if (type_d.ok != 0) std.mem.span(type_d.u.s) else base_type;
    const tag = (lookup(s, "{s}{s}", .{ type_tag_prefix, type_name }) orelse {
        log.warn("scene files: type '{s}' was never registered", .{type_name});
        return error.NotFound;
    }).cid;

    var node: Entity = invalid;
    try R.check(s.nodes.spawn.?(s.nodes, load.commands, tag, name, parent, null, 0, &node));

    var pending: std.ArrayList(Pending) = .empty;
    errdefer freePending(&pending);
    try writeBlocks(load, node, tbl, tag, type_name, &pending);
    if (outer.table) |t| try writeBlocks(load, node, t, tag, type_name, &pending);
    if (name_d.ok != 0) names.put(name_d.u.s, node) catch return error.OutOfMemory;
    const recorded = load.arena.dupeZ(name) orelse return error.OutOfMemory;
    try load.nodes.append(heap.gpa, .{ .entity = node, .name = recorded, .parent = parent, .pending = pending });
    return node;
}

/// Reads the file at `path` and every scene file it nests without spawning anything, so the load
/// that follows finds them all read. Fails as pending while any read goes on; any other failure is
/// left for the load to report.
fn prefetch(load: *Load, path: [*:0]const u8) R.Error!void {
    try load.touch(path);
    const text = load.s.reads.text(load.s.io, path) catch |err| switch (err) {
        error.Pending => return err,
        else => return,
    };
    var errbuf: [200]u8 = undefined;
    const root = c.toml_parse(@constCast(text.ptr), &errbuf, errbuf.len) orelse return;
    defer c.toml_free(root);
    const entries = c.toml_array_in(root, "entity") orelse return;
    const base_dir = pathDirname(std.mem.span(path));
    var i: c_int = 0;
    while (i < c.toml_array_nelem(entries)) : (i += 1) {
        const tbl = c.toml_table_at(entries, i) orelse continue;
        const scene_d = c.toml_string_in(tbl, "scene");
        if (scene_d.ok == 0) continue;
        defer std.c.free(scene_d.u.s);
        var nested: [std.fs.max_path_bytes]u8 = undefined;
        resolvePath(load.s, base_dir, scene_d.u.s, &nested) catch continue;
        try prefetch(load, @ptrCast(&nested));
    }
}

fn loadFile(load: *Load, path: [*:0]const u8, outer: Outer) R.Error!Entity {
    const text = load.s.reads.text(load.s.io, path) catch |err| {
        log.warn("scene files: reading {s} failed: {t}", .{ path, err });
        return err;
    };
    var errbuf: [200]u8 = undefined;
    const root = c.toml_parse(@constCast(text.ptr), &errbuf, errbuf.len) orelse {
        log.warn("scene files: {s} does not parse: {s}", .{ path, std.mem.sliceTo(&errbuf, 0) });
        return error.Io;
    };
    defer c.toml_free(root);
    try checkHeader(root);

    const entries = c.toml_array_in(root, "entity") orelse return invalid;
    var names: NameMap = .{ .arena = &load.arena };
    defer names.deinit();
    const base_dir = pathDirname(std.mem.span(path));
    var first: Entity = invalid;
    var i: c_int = 0;
    while (i < c.toml_array_nelem(entries)) : (i += 1) {
        const tbl = c.toml_table_at(entries, i) orelse continue;
        const node = try processEntry(load, base_dir, tbl, &names, if (i == 0) outer else .{ .parent = outer.parent });
        if (i == 0) first = node;
    }
    return first;
}

/// Slot `open`. Spawns a scene slot at the root holding the path, through the node types.
fn open(self: ?*abi_scene_files.c.ke_scene_files, commands_in: ?*abi_ecs.c.ke_ecs_commands, path_in: ?[*:0]const u8, out_slot: ?*Entity) callconv(.c) abi_result.c.ke_result {
    if (out_slot) |out| out.* = invalid;
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    const commands = commands_in orelse return R.code(error.InvalidArgument);
    const path = std.mem.span(path_in orelse return R.code(error.InvalidArgument));
    var slot = std.mem.zeroes(abi_scene_files.c.ke_scene_slot_component);
    if (path.len >= slot.path.len) {
        log.warn("scene files: scene path {s} is longer than a slot holds", .{path});
        return R.code(error.InvalidArgument);
    }
    @memcpy(slot.path[0..path.len], path);
    var type_cid: Cid = abi_ecs_components.c.KE_COMPONENT_INVALID;
    var slot_cid: Cid = abi_ecs_components.c.KE_COMPONENT_INVALID;
    var rc = s.types.find_type.?(s.types, abi_scene_files.c.KE_PART_NAME_SCENE_SLOT, &type_cid);
    if (rc == R.ok) rc = s.types.find_part.?(s.types, abi_scene_files.c.KE_PART_NAME_SCENE_SLOT, &slot_cid);
    if (rc != R.ok) return rc;
    const given = [_]abi_node_ids.c.ke_node_component{.{ .component = slot_cid, .data = &slot, .size = @sizeOf(abi_scene_files.c.ke_scene_slot_component) }};
    var node: Entity = invalid;
    rc = s.nodes.spawn.?(s.nodes, commands, type_cid, "Scene", invalid, &given, given.len, &node);
    if (out_slot) |out| out.* = node;
    return rc;
}

/// Slot `instantiate`.
fn instantiate(self: ?*abi_scene_files.c.ke_scene_files, path_in: ?[*:0]const u8, parent: Entity, commands_in: ?*abi_ecs.c.ke_ecs_commands, out_root: ?*Entity) callconv(.c) abi_result.c.ke_result {
    if (out_root) |r| r.* = invalid;
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    const path_ref = path_in orelse return R.code(error.InvalidArgument);
    const commands = commands_in orelse return R.code(error.InvalidArgument);
    var load: Load = .{ .s = s, .commands = commands, .arena = .init() };
    defer load.arena.deinit();
    var path: [std.fs.max_path_bytes]u8 = undefined;
    resolvePath(s, ".", path_ref, &path) catch |err| return R.code(err);
    prefetch(&load, @ptrCast(&path)) catch |err| {
        for (load.touched.items) |p| heap.gpa.free(p);
        load.touched.deinit(heap.gpa);
        return R.code(err);
    };
    defer load.forgetTouched();
    defer load.freeNodes();
    const root = loadFile(&load, @ptrCast(&path), .{ .parent = parent }) catch |err| return R.code(err);
    load.finish() catch |err| return R.code(err);
    if (out_root) |r| r.* = root;
    return R.ok;
}

fn commandsFromHandle(ctx: ?*abi_schedule.c.ke_schedule_ctx) callconv(.c) ?*abi_ecs.c.ke_ecs_commands {
    return @ptrCast(@alignCast(ctx.?.handle));
}

/// The system of the first scene hook: on its first run, opens the first scene into the run's
/// commands; on every later run, nothing.
fn openFirst(ctx: ?*abi_schedule.c.ke_schedule_ctx, user_data: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    const s: *State = @ptrCast(@alignCast(user_data orelse return R.code(error.InvalidArgument)));
    if (s.opened) return R.ok;
    s.opened = true;
    const run = ctx orelse return R.code(error.InvalidArgument);
    const opened = open(&s.api, run.commands.?(run), @ptrCast(&s.first_scene), null);
    if (opened != R.ok) log.warn("scene files: opening the first scene {s} failed", .{std.mem.sliceTo(&s.first_scene, 0)});
    return opened;
}

fn vtDestroy(self: ?*abi_scene_files.c.ke_scene_files) callconv(.c) void {
    const s = stateOf(self) orelse return;
    if (s.opener) |id| _ = s.first_schedule.unregister_system.?(s.first_schedule, id);
    s.reads.deinit(s.io);
    heap.gpa.destroy(s);
}

const Slot = abi_scene_files.c.ke_scene_slot_component;

const slot_fields = [_]abi_ecs_components.c.ke_component_field{
    .{ .name = "path", .type = abi_ecs_variant.c.KE_VARIANT_STRING, .offset = @offsetOf(Slot, "path"), .size = @sizeOf(@FieldType(Slot, "path")) },
    std.mem.zeroes(abi_ecs_components.c.ke_component_field),
};

/// Whether every file the scene at `path` reads has been read; false only while a read goes on.
fn prepared(s: *State, path: [*:0]const u8, commands: *abi_ecs.c.ke_ecs_commands) bool {
    var load: Load = .{ .s = s, .commands = commands, .arena = .init() };
    defer load.arena.deinit();
    defer {
        for (load.touched.items) |p| heap.gpa.free(p);
        load.touched.deinit(heap.gpa);
    }
    var resolved: [std.fs.max_path_bytes]u8 = undefined;
    resolvePath(s, ".", path, &resolved) catch return true;
    prefetch(&load, @ptrCast(&resolved)) catch |err| return err != error.Pending;
    return true;
}

/// The update behaviour of the `scene_slot` node type: a slot whose path differs from the one it
/// last instantiated has its children destroyed and the file at its path instantiated under it,
/// once every file it reads has been read: until then the slot is left as it is. A
/// file that cannot be instantiated is reported and not retried until the path changes again.
fn slotUpdate(ctx: ?*abi_node_types.c.ke_node_ctx, user_data: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    const s: *State = @ptrCast(@alignCast(user_data orelse return R.code(error.InvalidArgument)));
    const node = ctx orelse return R.code(error.InvalidArgument);
    const commands = s.nodes.commands.?(s.nodes) orelse return R.code(error.InvalidArgument);
    var cursor: abi_node_types.c.ke_node_cursor = undefined;
    while (node.next.?(node, &cursor)) {
        const slot: *Slot = @ptrCast(@alignCast(cursor.fields orelse continue));
        const path = std.mem.sliceTo(&slot.path, 0);
        if (std.mem.eql(u8, path, std.mem.sliceTo(&slot.loaded, 0))) continue;
        if (path.len != 0 and !prepared(s, @ptrCast(&slot.path), commands)) continue;
        var child = node.first_child.?(node, cursor.self);
        while (child != invalid) {
            const after = node.next_sibling.?(node, child);
            const destroyed = node.destroy.?(node, child);
            if (destroyed != R.ok) return destroyed;
            child = after;
        }
        slot.loaded = slot.path;
        if (path.len == 0) continue;
        const loaded = instantiate(&s.api, @ptrCast(&slot.path), cursor.self, commands, null);
        if (loaded != R.ok) log.warn("scene slot: instantiating {s} failed", .{path});
    }
    return R.ok;
}

/// Factory. It registers the `scene_slot` node type through the node types and, with a first scene
/// in the settings, the system that opens it in `first_scene_set` of `first_scene`. A null ecs, node
/// types, nodes, asset resolver, io, schedule, settings or out handle fails as an invalid argument, as do
/// settings it refuses or a first scene longer than a slot holds; a failed allocation fails as out
/// of memory, and a refused registration with the node types' or the schedule's code; each leaves
/// the handle zeroed.
export fn ke_scene_files_create(
    ecs_in: ?*abi_ecs.c.ke_ecs,
    types_in: ?*abi_node_types.c.ke_node_types,
    nodes_in: ?*abi_nodes.c.ke_nodes,
    assets_in: ?*abi_asset_resolver.c.ke_asset_resolver,
    io_in: ?*abi_io.c.ke_io,
    first_scene_in: ?*abi_schedule.c.ke_schedule,
    first_scene_set: abi_schedule.c.ke_schedule_set_id,
    settings_in: ?*abi_settings.c.ke_settings,
    out_files: ?*abi_scene_files.c.ke_scene_files_handle,
) callconv(.c) abi_result.c.ke_result {
    const out = out_files orelse return R.code(error.InvalidArgument);
    out.* = std.mem.zeroes(abi_scene_files.c.ke_scene_files_handle);
    const ecs = ecs_in orelse return R.code(error.InvalidArgument);
    const types = types_in orelse return R.code(error.InvalidArgument);
    const nodes = nodes_in orelse return R.code(error.InvalidArgument);
    const assets = assets_in orelse return R.code(error.InvalidArgument);
    const io = io_in orelse return R.code(error.InvalidArgument);
    const first = first_scene_in orelse return R.code(error.InvalidArgument);
    const settings = settings_schema.read(Settings, settings_in orelse return R.code(error.InvalidArgument)) catch |err| return R.code(err);
    const s = heap.gpa.create(State) catch return R.code(error.OutOfMemory);
    s.* = .{ .api = .{ .instantiate = &instantiate, .open = &open }, .ecs = ecs, .types = types, .nodes = nodes, .assets = assets, .io = io, .reads = .{ .gpa = heap.gpa }, .first_schedule = first, .first_set = .{first_scene_set} };
    s.api.handle = s;
    if (settings.first_scene) |path| {
        if (path.len >= s.first_scene.len) {
            log.warn("scene files: first scene {s} is longer than a slot holds", .{path});
            heap.gpa.destroy(s);
            return R.code(error.InvalidArgument);
        }
        @memcpy(s.first_scene[0..path.len], path);
        const desc: abi_schedule.c.ke_schedule_system_desc = .{
            .name = "scene.first",
            .user_data = s,
            .execute = openFirst,
            .sets = &s.first_set,
            .set_count = 1,
            .exclusive = true,
        };
        var id: abi_schedule.c.ke_schedule_system_id = 0;
        const hooked = first.register_system.?(first, &desc, &id);
        if (hooked != R.ok) {
            log.warn("scene files: the schedule refused the first scene system", .{});
            heap.gpa.destroy(s);
            return hooked;
        }
        s.opener = id;
    }
    var slot_desc = std.mem.zeroes(abi_node_types.c.ke_node_type_desc);
    slot_desc.name = abi_scene_files.c.KE_PART_NAME_SCENE_SLOT;
    slot_desc.fields_size = @sizeOf(Slot);
    slot_desc.fields_alignment = @alignOf(Slot);
    slot_desc.fields = &slot_fields[0];
    slot_desc.update = slotUpdate;
    slot_desc.user_data = s;
    var tag: Cid = abi_ecs_components.c.KE_COMPONENT_INVALID;
    const registered = types.register_type.?(types, &slot_desc, &tag);
    if (registered != R.ok) {
        vtDestroy(&s.api);
        return registered;
    }
    out.* = .{ .ref = &s.api, .destroy = vtDestroy };
    return R.ok;
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_scene_files_create, .{ .name = "scene_files", .slots = &.{ "ecs", "node_types", "nodes", "assets", "io" }, .hooks = &.{"first_scene"} }),
};

const testing = std.testing;
const zsub = @import("zsub");
const served_files = @import("served_files_test.zig");

const Paddle = extern struct { speed: f32, half: f32 };
const Pose = extern struct { x: f32, y: f32 };

const paddle_fields = [_]abi_ecs_components.c.ke_component_field{
    .{ .name = "speed", .type = abi_ecs_variant.c.KE_VARIANT_FLOAT, .offset = @offsetOf(Paddle, "speed"), .size = 4 },
    .{ .name = "half", .type = abi_ecs_variant.c.KE_VARIANT_FLOAT, .offset = @offsetOf(Paddle, "half"), .size = 4 },
};
const pose_fields = [_]abi_ecs_components.c.ke_component_field{
    .{ .name = "x", .type = abi_ecs_variant.c.KE_VARIANT_FLOAT, .offset = @offsetOf(Pose, "x"), .size = 4 },
    .{ .name = "y", .type = abi_ecs_variant.c.KE_VARIANT_FLOAT, .offset = @offsetOf(Pose, "y"), .size = 4 },
};

const Known = struct { name: []const u8, meta: abi_ecs_components.c.ke_component_meta };
const components = [_]Known{
    .{ .name = "node.node", .meta = .{ .cid = 1 } },
    .{ .name = "node.pong.paddle", .meta = .{ .cid = 2 } },
    .{ .name = "pong.paddle", .meta = .{ .cid = 3, .size = @sizeOf(Paddle), .alignment = 4, .fields = &paddle_fields, .field_count = paddle_fields.len } },
    .{ .name = "pose", .meta = .{ .cid = 4, .size = @sizeOf(Pose), .alignment = 4, .fields = &pose_fields, .field_count = pose_fields.len } },
    .{ .name = "node.marker", .meta = .{ .cid = 5 } },
};

fn lookupKnown(args: zsub.For(abi_ecs.c.ke_ecs).Args(.component_lookup)) bool {
    const name = std.mem.span(args[1].?);
    for (components) |k| if (std.mem.eql(u8, k.name, name)) {
        args[2].?.* = k.meta;
        return true;
    };
    return false;
}

fn writeFloat(args: zsub.For(abi_ecs.c.ke_ecs).Args(.component_field_write)) abi_result.c.ke_result {
    const field = args[2].?;
    const v = args[3].?;
    if (v.type != abi_ecs_variant.c.KE_VARIANT_FLOAT) return R.code(error.InvalidArgument);
    const at: *align(1) f32 = @ptrCast(@as([*]u8, @ptrCast(args[1].?)) + field.offset);
    at.* = @floatCast(v.unnamed_0.f);
    return R.ok;
}

fn carriesKnown(args: zsub.For(abi_nodes.c.ke_nodes).Args(.carries)) bool {
    return args[1] == 2 and (args[2] == 3 or args[2] == 4);
}

const paddle_born: Paddle = .{ .speed = 7, .half = 0 };

fn bornPaddle(args: zsub.For(abi_nodes.c.ke_nodes).Args(.initial)) ?*const anyopaque {
    return if (args[1] == 2 and args[2] == 3) &paddle_born else null;
}

const Spawned = struct { tag: Cid, name: [32]u8, parent: Entity };
var spawned: [8]Spawned = undefined;
var spawned_count: usize = 0;

fn spawnNode(args: zsub.For(abi_nodes.c.ke_nodes).Args(.spawn)) abi_result.c.ke_result {
    var row: Spawned = .{ .tag = args[2], .name = std.mem.zeroes([32]u8), .parent = args[4] };
    const name = std.mem.span(args[3].?);
    @memcpy(row.name[0..name.len], name);
    spawned[spawned_count] = row;
    spawned_count += 1;
    args[7].?.* = 100 + spawned_count;
    return R.ok;
}

const Attached = struct { node: Entity, cid: Cid, bytes: [8]u8 };
var attached: [8]Attached = undefined;
var attached_count: usize = 0;

fn recordAttach(args: zsub.For(abi_ecs.c.ke_ecs_commands).Args(.attach)) abi_result.c.ke_result {
    var row: Attached = .{ .node = args[1], .cid = args[2], .bytes = std.mem.zeroes([8]u8) };
    const data: [*]const u8 = @ptrCast(args[3].?);
    @memcpy(row.bytes[0..args[4]], data[0..args[4]]);
    attached[attached_count] = row;
    attached_count += 1;
    return R.ok;
}

fn resolveRes(args: zsub.For(abi_asset_resolver.c.ke_asset_resolver).Args(.resolve_path)) abi_result.c.ke_result {
    const ref = std.mem.span(args[1].?);
    _ = std.fmt.bufPrintZ(args[2].?[0..args[3]], "/scenes/{s}", .{ref[res_prefix.len..]}) catch return R.code(error.InvalidArgument);
    return R.ok;
}

var slot_type: abi_node_types.c.ke_node_type_desc = undefined;

fn keepSlotType(args: zsub.For(abi_node_types.c.ke_node_types).Args(.register_type)) abi_result.c.ke_result {
    slot_type = args[1].?.*;
    args[2].?.* = 60;
    return R.ok;
}

const FakeSlotCtx = struct {
    var slot: Slot = std.mem.zeroes(Slot);
    var visited = false;
    var destroyed: [4]Entity = undefined;
    var destroyed_count: usize = 0;

    fn next(_: ?*abi_node_types.c.ke_node_ctx, out: ?*abi_node_types.c.ke_node_cursor) callconv(.c) bool {
        if (visited) return false;
        visited = true;
        out.?.self = 10;
        out.?.fields = &slot;
        return true;
    }
    fn firstChild(_: ?*abi_node_types.c.ke_node_ctx, node: Entity) callconv(.c) Entity {
        return if (node == 10) 50 else invalid;
    }
    fn nextSibling(_: ?*abi_node_types.c.ke_node_ctx, node: Entity) callconv(.c) Entity {
        return if (node == 50) 51 else invalid;
    }
    fn destroy(_: ?*abi_node_types.c.ke_node_ctx, node: Entity) callconv(.c) abi_result.c.ke_result {
        destroyed[destroyed_count] = node;
        destroyed_count += 1;
        return R.ok;
    }
    fn run() !void {
        visited = false;
        destroyed_count = 0;
        var ctx = std.mem.zeroes(abi_node_types.c.ke_node_ctx);
        ctx.next = next;
        ctx.first_child = firstChild;
        ctx.next_sibling = nextSibling;
        ctx.destroy = destroy;
        try R.check(slot_type.update.?(&ctx, slot_type.user_data, 0));
    }
};

const Fixture = struct {
    ecs: zsub.For(abi_ecs.c.ke_ecs) = undefined,
    types: zsub.For(abi_node_types.c.ke_node_types) = undefined,
    nodes: zsub.For(abi_nodes.c.ke_nodes) = undefined,
    assets: zsub.For(abi_asset_resolver.c.ke_asset_resolver) = undefined,
    commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined,
    first: zsub.For(abi_schedule.c.ke_schedule) = undefined,
    settings: settings_schema.Fixed = settings_schema.Fixed.init(&.{}),
    files: abi_scene_files.c.ke_scene_files_handle = undefined,

    fn init(f: *Fixture) !void {
        try f.prepare();
        try R.check(ke_scene_files_create(f.ecs.api(), f.types.api(), f.nodes.api(), f.assets.api(), served_files.io(), f.first.api(), 7, &f.settings.api, &f.files));
    }

    fn prepare(f: *Fixture) !void {
        spawned_count = 0;
        attached_count = 0;
        try f.ecs.init();
        try f.types.init();
        try f.nodes.init();
        try f.assets.init();
        try f.commands.init();
        _ = f.ecs.when(.component_lookup).does(lookupKnown);
        _ = f.ecs.when(.component_field_write).does(writeFloat);
        _ = f.nodes.when(.carries).does(carriesKnown);
        _ = f.nodes.when(.initial).does(bornPaddle);
        _ = f.nodes.when(.spawn).does(spawnNode);
        _ = f.nodes.when(.commands).returns(f.commands.api());
        _ = f.types.when(.register_type).does(keepSlotType);
        _ = f.assets.when(.resolve_path).does(resolveRes);
        _ = f.commands.when(.attach).does(recordAttach);
        try f.first.init();
    }

    fn deinit(f: *Fixture) void {
        f.files.destroy.?(f.files.ref);
        f.first.deinit();
        f.commands.deinit();
        f.assets.deinit();
        f.nodes.deinit();
        f.types.deinit();
        f.ecs.deinit();
    }

    fn instantiate(f: *Fixture, path: [*:0]const u8, parent: Entity) abi_result.c.ke_result {
        var root: Entity = invalid;
        return f.files.ref.?.instantiate.?(f.files.ref, path, parent, f.commands.api(), &root);
    }
};

fn floatAt(row: Attached, offset: usize) f32 {
    return std.mem.bytesToValue(f32, row.bytes[offset..][0..4]);
}

test "each entry spawns a node of its type, named, under the parent; an entry without a type is a base node" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    try served_files.put("/scenes/two.scene.toml",
        \\[[entity]]
        \\name = "Paddle"
        \\type = "pong.paddle"
        \\[[entity]]
        \\name = "Group"
        \\parent = "Paddle"
    );
    defer served_files.remove("/scenes/two.scene.toml");
    try R.check(f.instantiate("/scenes/two.scene.toml", 9));
    try testing.expectEqual(@as(usize, 2), spawned_count);
    try testing.expectEqual(@as(Cid, 2), spawned[0].tag);
    try testing.expectEqualStrings("Paddle", std.mem.sliceTo(&spawned[0].name, 0));
    try testing.expectEqual(@as(Entity, 9), spawned[0].parent);
    try testing.expectEqual(@as(Cid, 1), spawned[1].tag);
    try testing.expectEqual(@as(Entity, 101), spawned[1].parent);
}

test "every entry without a parent of its own goes under the parent, not only the first" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    try served_files.put("/scenes/flat.scene.toml",
        \\[[entity]]
        \\name = "Ambient"
        \\[[entity]]
        \\name = "Camera"
        \\[[entity]]
        \\name = "Controller"
    );
    defer served_files.remove("/scenes/flat.scene.toml");
    try R.check(f.instantiate("/scenes/flat.scene.toml", 9));
    try testing.expectEqual(@as(usize, 3), spawned_count);
    for (spawned[0..3]) |node| try testing.expectEqual(@as(Entity, 9), node.parent);
}

test "a slot whose path changed has its children destroyed and the scene instantiated under it, and an unchanged one is left alone" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    try served_files.put("/scenes/menu.scene.toml",
        \\[[entity]]
        \\name = "Menu"
        \\type = "pong.paddle"
    );
    defer served_files.remove("/scenes/menu.scene.toml");
    FakeSlotCtx.slot = std.mem.zeroes(Slot);
    @memcpy(FakeSlotCtx.slot.path[0.."/scenes/menu.scene.toml".len], "/scenes/menu.scene.toml");
    try FakeSlotCtx.run();
    try testing.expectEqual(@as(usize, 2), FakeSlotCtx.destroyed_count);
    try testing.expectEqual(@as(usize, 1), spawned_count);
    try testing.expectEqual(@as(Entity, 10), spawned[0].parent);
    try FakeSlotCtx.run();
    try testing.expectEqual(@as(usize, 0), FakeSlotCtx.destroyed_count);
    try testing.expectEqual(@as(usize, 1), spawned_count);
}

test "an emptied slot only destroys its children" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    FakeSlotCtx.slot = std.mem.zeroes(Slot);
    FakeSlotCtx.slot.loaded[0] = 'x';
    try FakeSlotCtx.run();
    try testing.expectEqual(@as(usize, 2), FakeSlotCtx.destroyed_count);
    try testing.expectEqual(@as(usize, 0), spawned_count);
}

test "a block named in the type's namespace writes over the value the type's nodes are born with, attached once" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    try served_files.put("/scenes/paddle.scene.toml",
        \\[[entity]]
        \\name = "Paddle"
        \\type = "pong.paddle"
        \\[entity.paddle]
        \\half = 0.5
        \\[entity.pose]
        \\x = 2.0
    );
    defer served_files.remove("/scenes/paddle.scene.toml");
    try R.check(f.instantiate("/scenes/paddle.scene.toml", invalid));
    try testing.expectEqual(@as(usize, 2), attached_count);
    try testing.expectEqual(@as(Cid, 3), attached[0].cid);
    try testing.expectEqual(@as(f32, 7), floatAt(attached[0], 0));
    try testing.expectEqual(@as(f32, 0.5), floatAt(attached[0], 4));
    try testing.expectEqual(@as(f32, 2), floatAt(attached[1], 0));
}

test "a referenced scene's first node takes the referencing name, parent and blocks over its own" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    try served_files.put("/scenes/paddle.scene.toml",
        \\[[entity]]
        \\name = "Root"
        \\type = "pong.paddle"
        \\[entity.paddle]
        \\speed = 3.0
        \\half = 0.5
    );
    defer served_files.remove("/scenes/paddle.scene.toml");
    try served_files.put("/scenes/main.scene.toml",
        \\[[entity]]
        \\name = "Left"
        \\scene = "res://paddle.scene.toml"
        \\[entity.paddle]
        \\half = 0.25
    );
    defer served_files.remove("/scenes/main.scene.toml");
    try R.check(f.instantiate("res://main.scene.toml", 4));
    try testing.expectEqual(@as(usize, 1), spawned_count);
    try testing.expectEqualStrings("Left", std.mem.sliceTo(&spawned[0].name, 0));
    try testing.expectEqual(@as(Entity, 4), spawned[0].parent);
    try testing.expectEqual(@as(usize, 1), attached_count);
    try testing.expectEqual(@as(f32, 3), floatAt(attached[0], 0));
    try testing.expectEqual(@as(f32, 0.25), floatAt(attached[0], 4));
}

fn expectRefused(code: R.Error, text: []const u8) !void {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    try served_files.put("/scenes/bad.scene.toml", text);
    defer served_files.remove("/scenes/bad.scene.toml");
    try testing.expectEqual(R.code(code), f.instantiate("/scenes/bad.scene.toml", invalid));
}

test "a block the type does not carry, a field it lacks or a value it cannot hold is refused" {
    try expectRefused(error.InvalidArgument, "[[entity]]\nname = \"M\"\ntype = \"marker\"\n[entity.pose]\nx = 1.0\n");
    try expectRefused(error.InvalidArgument, "[[entity]]\nname = \"P\"\ntype = \"pong.paddle\"\n[entity.paddle]\nwidth = 1.0\n");
    try expectRefused(error.InvalidArgument, "[[entity]]\nname = \"P\"\ntype = \"pong.paddle\"\n[entity.paddle]\nspeed = \"fast\"\n");
}

test "a type never registered is not found" {
    try expectRefused(error.NotFound, "[[entity]]\nname = \"G\"\ntype = \"ghost\"\n");
}

test "a connection, or an entry naming both a scene and a type, is refused" {
    try expectRefused(error.InvalidArgument, "[[entity]]\nname = \"B\"\n[[entity.connect]]\nsignal = \"Goal\"\ntarget = \"B\"\n");
    try expectRefused(error.InvalidArgument, "[[entity]]\nname = \"B\"\ntype = \"pong.paddle\"\nscene = \"other.scene.toml\"\n");
}

test "a missing file is not found and an entry without a name is refused" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    try testing.expectEqual(R.code(error.NotFound), f.instantiate("/scenes/missing.scene.toml", invalid));
    try expectRefused(error.InvalidArgument, "[[entity]]\ntype = \"pong.paddle\"\n");
}

var opened_path: [64]u8 = .{0} ** 64;

fn findSlot(args: zsub.For(abi_node_types.c.ke_node_types).Args(.find_type)) abi_result.c.ke_result {
    args[2].?.* = if (std.mem.eql(u8, std.mem.span(args[1].?), abi_scene_files.c.KE_PART_NAME_SCENE_SLOT)) 70 else abi_ecs_components.c.KE_COMPONENT_INVALID;
    return if (args[2].?.* == 70) R.ok else R.code(error.NotFound);
}

fn findSlotPart(args: zsub.For(abi_node_types.c.ke_node_types).Args(.find_part)) abi_result.c.ke_result {
    args[2].?.* = 71;
    return R.ok;
}

fn recordOpen(args: zsub.For(abi_nodes.c.ke_nodes).Args(.spawn)) abi_result.c.ke_result {
    const given = args[5].?[0];
    const slot: *const abi_scene_files.c.ke_scene_slot_component = @ptrCast(@alignCast(given.data.?));
    @memcpy(&opened_path, slot.path[0..opened_path.len]);
    args[7].?.* = 5;
    return if (args[2] == 70 and args[4] == invalid and given.component == 71 and args[6] == 1) R.ok else R.code(error.InvalidArgument);
}

test "open spawns a scene slot at the root holding the path, and refuses one longer than a slot holds" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    _ = f.types.when(.find_type).does(findSlot);
    _ = f.types.when(.find_part).does(findSlotPart);
    _ = f.nodes.when(.spawn).does(recordOpen);
    var slot: Entity = invalid;
    try R.check(f.files.ref.?.open.?(f.files.ref, f.commands.api(), "res://scenes/Menu.scene.toml", &slot));
    try testing.expectEqual(@as(Entity, 5), slot);
    try testing.expectEqualStrings("res://scenes/Menu.scene.toml", std.mem.sliceTo(&opened_path, 0));
    const long = "x" ** abi_scene_files.c.KE_SCENE_SLOT_MAX_PATH;
    try testing.expectEqual(R.code(error.InvalidArgument), f.files.ref.?.open.?(f.files.ref, f.commands.api(), long, &slot));
}

var first_desc: abi_schedule.c.ke_schedule_system_desc = undefined;

fn keepFirst(args: zsub.For(abi_schedule.c.ke_schedule).Args(.register_system)) abi_result.c.ke_result {
    first_desc = args[1].?.*;
    args[2].?.* = 12;
    return R.ok;
}

test "with a first scene, a system in the hook's set opens it on its first run only, and destroying the scene files unregisters it" {
    var f: Fixture = .{};
    try f.prepare();
    _ = f.first.when(.register_system).does(keepFirst);
    _ = f.types.when(.find_type).does(findSlot);
    _ = f.types.when(.find_part).does(findSlotPart);
    _ = f.nodes.when(.spawn).does(recordOpen);
    const pairs = [_]settings_schema.Pair{.{ .key = "first_scene", .value = .{ .string = "res://scenes/Menu.scene.toml" } }};
    f.settings = settings_schema.Fixed.init(&pairs);
    try R.check(ke_scene_files_create(f.ecs.api(), f.types.api(), f.nodes.api(), f.assets.api(), served_files.io(), f.first.api(), 7, &f.settings.api, &f.files));
    try testing.expectEqual(@as(abi_schedule.c.ke_schedule_set_id, 7), first_desc.sets.?[0]);
    try testing.expect(first_desc.exclusive);
    var ctx = std.mem.zeroes(abi_schedule.c.ke_schedule_ctx);
    ctx.handle = f.commands.api();
    ctx.commands = commandsFromHandle;
    opened_path = std.mem.zeroes(@TypeOf(opened_path));
    try R.check(first_desc.execute.?(&ctx, first_desc.user_data, 0));
    try testing.expectEqualStrings("res://scenes/Menu.scene.toml", std.mem.sliceTo(&opened_path, 0));
    try R.check(first_desc.execute.?(&ctx, first_desc.user_data, 0));
    try f.nodes.received(.spawn).times(1);
    f.deinit();
    try f.first.received(.unregister_system).where(zsub.argIs(1, @as(abi_schedule.c.ke_schedule_system_id, 12))).times(1);
}

test "without a first scene no system is registered, and one longer than a slot holds is refused" {
    var f: Fixture = .{};
    try f.init();
    try f.first.received(.register_system).never();
    const long = "x" ** abi_scene_files.c.KE_SCENE_SLOT_MAX_PATH;
    const pairs = [_]settings_schema.Pair{.{ .key = "first_scene", .value = .{ .string = long } }};
    var too_long = settings_schema.Fixed.init(&pairs);
    var refused: abi_scene_files.c.ke_scene_files_handle = undefined;
    try testing.expectEqual(R.code(error.InvalidArgument), ke_scene_files_create(f.ecs.api(), f.types.api(), f.nodes.api(), f.assets.api(), served_files.io(), f.first.api(), 7, &too_long.api, &refused));
    try testing.expect(refused.ref == null);
    f.deinit();
}

test "the scene files leak nothing" {
    try heap.expectNoLeaks();
}
