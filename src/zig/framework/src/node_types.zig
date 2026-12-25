//! Node types: each behaviour of a registered type runs as one exclusive system of its phase,
//! walking the nodes of the type through a `ke_node_ctx`, and events are entities that live from
//! the tick they are raised in to the next PreUpdate.

const std = @import("std");

const abi_ecs = @import("abi_ecs");
const abi_ecs_components = @import("abi_ecs_components");
const abi_node_ids = @import("abi_node_ids");
const abi_node_types = @import("abi_node_types");
const abi_nodes = @import("abi_nodes");
const abi_framework_components = @import("abi_framework_components");
const abi_completion = @import("abi_completion");
const abi_job = @import("abi_job");
const abi_input_action_states = @import("abi_input_action_states");
const abi_input_actions = @import("abi_input_actions");
const abi_part = @import("abi_part");
const abi_ecs_variant = @import("abi_ecs_variant");
const abi_result = @import("abi_result");
const part = @import("part");
const abi_schedule = @import("abi_schedule");
const abi_scheduler = @import("abi_scheduler");
const abi_scene_tree = @import("abi_scene_tree");
const R = @import("result").Result(.{});
const log = std.log.scoped(.framework);
const heap = @import("heap");
const fields_apply = @import("component_fields_apply.zig");

const Entity = abi_ecs.c.ke_entity;
const Cid = abi_ecs.c.ke_component_id;
const invalid = abi_ecs_components.c.KE_ENTITY_INVALID;
const status_name = "node_status";
const stamp_name = "node_event_stamp";

/// The number of the schedule run an event was raised in, which decides when it expires.
const EventStamp = extern struct { sequence: u64 };
const base_type_name = "node";
const scene_slot_name = "scene_slot";
const scene_slot_path_field = "path";
const prototype_alignment: std.mem.Alignment = .@"16";

const NodeStatus = extern struct { readied: u8, exiting: u8 = 0, exited: u8 = 0, has_exit: u8 = 0 };

const Kind = enum { ready, update, fixed_update, on, exit };

/// The function a behaviour runs, of the signature its kind has.
const Run = union(enum) {
    update: abi_node_types.c.ke_node_update_fn,
    ready: abi_node_types.c.ke_node_ready_fn,
    on: abi_node_types.c.ke_node_on_fn,
};

/// One registered behaviour: the system it runs as, and the query that system reads through. The
/// scheduler keeps its address as the system's user data and reads `terms` while registering it.
const Behaviour = struct {
    owner: *Type,
    kind: Kind,
    run: Run,
    event: ?*Event = null,
    system: abi_schedule.c.ke_schedule_system_id = 0,
    registered: bool = false,
    name: [:0]u8,
    terms: []abi_ecs.c.ke_ecs_query_term,
    event_terms: [3]abi_ecs.c.ke_ecs_query_term = undefined,
    queries: [2]abi_ecs.c.ke_ecs_query_desc = undefined,
};

/// Whose nodes a behaviour visits. A registered node type: its tag, the component ids its nodes carry, the fields first when it
/// has them, with the size and the default-seeded bytes of each, and the behaviours it runs. A
/// behaviour's query reads the tag first, so a component's column is its index plus one. The behaviours
/// registered over a set of parts have a `Type` of their own, with no tag: `columns` are the parts, no
/// node is spawned from it, and a component's column is its index.
const Type = struct {
    state: *State,
    tag: ?Cid,
    has_fields: bool,
    has_exit: bool = false,
    columns: []Cid,
    sizes: []usize,
    prototypes: [][]align(16) u8,
    text_offsets: [][]u32,
    name_offsets: [][]u32,
    proto_texts: std.ArrayList([:0]u8) = .empty,
    user_data: ?*anyopaque,
    behaviours: std.ArrayList(*Behaviour) = .empty,

    fn columnOf(t: *const Type, index: usize) usize {
        return if (t.tag != null) index + 1 else index;
    }
};

/// A registered event type, and the system of the pre-update set that destroys the events of the
/// last tick.
const Event = struct {
    owner: *State,
    addressed: bool,
    cid: Cid,
    size: usize,
    system: abi_schedule.c.ke_schedule_system_id = 0,
    registered: bool = false,
    name: [:0]u8,
    terms: [2]abi_ecs.c.ke_ecs_query_term = undefined,
    queries: [1]abi_ecs.c.ke_ecs_query_desc = undefined,
};

/// A node `add_root` was asked for before the systems module gave the schedule it is recorded in.
const Root = struct {
    type_cid: Cid,
    name: [:0]u8,
    fields: ?[]align(16) u8,
};

/// Created by `ke_node_types_create` and freed by `vtDestroy`, which detaches first. It owns the
/// types, the behaviours by parts in `over_parts`, and the events, whose addresses the schedules hold as user data. While `attached`, a ready,
/// exit and event-clearing system runs in `first`, a fixed update in `fixed`, an update in `main`,
/// and an event and reaping system in `post`, each in the set of its hook; `loop` takes the
/// requests to exit. The systems module the second factory creates is this state's.
const State = struct {
    api: abi_node_types.c.ke_node_types,
    nodes: abi_nodes.c.ke_nodes,
    running: ?*abi_schedule.c.ke_schedule_ctx = null,
    roots: std.ArrayList(Root) = .empty,
    loop: *abi_scheduler.c.ke_scheduler,
    attached: bool = false,
    first: *abi_schedule.c.ke_schedule = undefined,
    fixed: *abi_schedule.c.ke_schedule = undefined,
    main: *abi_schedule.c.ke_schedule = undefined,
    post: *abi_schedule.c.ke_schedule = undefined,
    pre_update: [1]abi_schedule.c.ke_schedule_set_id = .{0},
    update: [1]abi_schedule.c.ke_schedule_set_id = .{0},
    fixed_update: [1]abi_schedule.c.ke_schedule_set_id = .{0},
    post_update: [1]abi_schedule.c.ke_schedule_set_id = .{0},
    ecs: *abi_ecs.c.ke_ecs,
    tree: *abi_scene_tree.c.ke_scene_tree,
    jobs: *abi_job.c.ke_job_system,
    actions: ?*abi_input_actions.c.ke_input_actions,
    action_states: ?*abi_input_action_states.c.ke_input_action_states,
    status_cid: Cid,
    stamp_cid: Cid,
    target_cid: Cid,
    name_cid: Cid,
    types: std.ArrayList(*Type) = .empty,
    over_parts: std.ArrayList(*Type) = .empty,
    events: std.ArrayList(*Event) = .empty,
    action_ids: std.StringHashMapUnmanaged(i32) = .empty,
    missing_actions: std.StringHashMapUnmanaged(void) = .empty,
    names: std.StringHashMapUnmanaged(void) = .empty,
    texts: std.AutoHashMapUnmanaged(usize, usize) = .empty,
    reap: abi_schedule.c.ke_schedule_system_id = 0,
    reap_terms: [1]abi_ecs.c.ke_ecs_query_term = undefined,
    reap_queries: [1]abi_ecs.c.ke_ecs_query_desc = undefined,
};

fn stateOf(self: ?*abi_node_types.c.ke_node_types) ?*State {
    const api = self orelse return null;
    return @ptrCast(@alignCast(api.handle orelse return null));
}

fn stateOfNodes(self: ?*abi_nodes.c.ke_nodes) ?*State {
    const nodes = self orelse return null;
    return @ptrCast(@alignCast(nodes.handle orelse return null));
}

/// The part's `provided`: the instance's `ke_node_types`, then its `ke_nodes`.
fn provided(instance: ?*anyopaque, index: usize) callconv(.c) ?*anyopaque {
    const s = stateOf(@ptrCast(@alignCast(instance))) orelse return null;
    return if (index == 0) &s.api else &s.nodes;
}

fn findType(s: *State, cid: Cid) ?*Type {
    for (s.types.items) |t| if (t.tag == cid) return t;
    return null;
}

fn findEvent(s: *State, cid: Cid) ?*Event {
    for (s.events.items) |e| if (e.cid == cid) return e;
    return null;
}

fn findEventNamed(s: *State, name: []const u8) ?*Event {
    for (s.events.items) |e| if (std.mem.eql(u8, e.name, name)) return e;
    return null;
}

/// The cursor a behaviour's `ke_node_ctx` walks: the segments of the type's query, and for an on
/// handler the segments of the event query, which the walk takes as the outer loop.
const Walk = struct {
    api: abi_node_types.c.ke_node_ctx,
    sys: ?*abi_schedule.c.ke_schedule_ctx,
    self: Entity = invalid,
    behaviour: *Behaviour,
    dt: f32 = 0,
    segs: []const abi_ecs.c.ke_ecs_segment,
    seg: usize = 0,
    row: usize = 0,
    started: bool = false,
    events: []const abi_ecs.c.ke_ecs_segment = &.{},
    ev_seg: usize = 0,
    ev_row: usize = 0,
};

fn walkOf(ctx: ?*abi_node_types.c.ke_node_ctx) ?*Walk {
    const api = ctx orelse return null;
    return @ptrCast(@alignCast(api.handle orelse return null));
}

fn cellOf(seg: *const abi_ecs.c.ke_ecs_segment, row: usize, index: usize, size: usize) ?*anyopaque {
    const base: [*]u8 = @ptrCast(seg.columns.?[index] orelse return null);
    return base + row * size;
}

fn column(w: *Walk, index: usize, size: usize) ?*anyopaque {
    return cellOf(&w.segs[w.seg], w.row, index, size);
}

fn advanceNode(w: *Walk) bool {
    if (w.started) w.row += 1 else w.started = true;
    while (w.seg < w.segs.len and w.row >= w.segs[w.seg].count) {
        w.seg += 1;
        w.row = 0;
    }
    return w.seg < w.segs.len;
}

fn advanceEvent(w: *Walk) bool {
    w.ev_row += 1;
    while (w.ev_seg < w.events.len and w.ev_row >= w.events[w.ev_seg].count) {
        w.ev_seg += 1;
        w.ev_row = 0;
    }
    return w.ev_seg < w.events.len;
}

fn eventAt(w: *Walk) ?*const anyopaque {
    const seg = w.events[w.ev_seg];
    const base: [*]const u8 = @ptrCast(seg.columns.?[0] orelse return null);
    return base + w.ev_row * w.behaviour.event.?.size;
}

/// Whether the event the walk stands at is for the node it stands at: addressed to it, or to every node.
fn addressedTo(w: *Walk) bool {
    const seg = w.events[w.ev_seg];
    const targets: [*]const abi_framework_components.c.ke_event_target = @ptrCast(@alignCast(seg.columns.?[1] orelse return true));
    const node = targets[w.ev_row].node;
    return node == invalid or node == w.segs[w.seg].entities.?[w.row];
}

/// Whether the event the walk stands at was raised by a run before the one executing: an event is
/// read by every `on` handler in the first run after the one that raised it, whatever the order of
/// the handlers inside a run.
fn raisedBefore(w: *Walk) bool {
    const seg = w.events[w.ev_seg];
    const stamps: [*]const EventStamp = @ptrCast(@alignCast(seg.columns.?[2] orelse return true));
    const s = w.behaviour.owner.state;
    return stamps[w.ev_row].sequence < s.loop.sequence.?(s.loop);
}

/// Slot `next`. Moves to the next node of the type, past the nodes leaving the tree; a ready
/// behaviour skips the nodes already readied and marks each one it moves to, an exit behaviour
/// moves only to the nodes leaving and marks each; an on handler moves through every node for one
/// event, then to the next event.
fn next(ctx: ?*abi_node_types.c.ke_node_ctx, out_cursor: ?*abi_node_types.c.ke_node_cursor) callconv(.c) bool {
    const w = walkOf(ctx) orelse return false;
    const out = out_cursor orelse return false;
    out.* = .{ .self = invalid, .fields = null, .event = null, .event_type = abi_ecs_components.c.KE_COMPONENT_INVALID };
    while (true) {
        if (w.behaviour.kind == .on) {
            if (w.ev_seg >= w.events.len) return false;
            if (!advanceNode(w)) {
                if (!advanceEvent(w)) return false;
                w.seg = 0;
                w.row = 0;
                w.started = false;
                continue;
            }
            if (!raisedBefore(w) or !addressedTo(w)) continue;
            out.event = eventAt(w);
            out.event_type = w.behaviour.event.?.cid;
        } else if (!advanceNode(w)) {
            w.self = invalid;
            return false;
        }
        const status: *NodeStatus = @ptrCast(column(w, w.behaviour.owner.columnOf(w.behaviour.owner.columns.len), @sizeOf(NodeStatus)) orelse continue);
        switch (w.behaviour.kind) {
            .exit => {
                if (status.exiting == 0 or status.exited != 0) continue;
                status.exited = 1;
            },
            .ready => {
                if (status.exiting != 0 or status.readied != 0) continue;
                status.readied = 1;
            },
            else => if (status.exiting != 0) continue,
        }
        w.self = w.segs[w.seg].entities.?[w.row];
        out.self = w.self;
        const t = w.behaviour.owner;
        out.fields = if (t.has_fields) column(w, t.columnOf(0), t.sizes[0]) else null;
        return true;
    }
}

/// The node one call of a `parallel_for` is for, behind its `ke_node_each_ctx`.
const Each = struct {
    api: abi_node_types.c.ke_node_each_ctx,
    owner: *const Type,
    seg: *const abi_ecs.c.ke_ecs_segment,
    row: usize = 0,
};

/// Slot `part` of a `ke_node_each_ctx`. Reads the column of the behaviour's query, never the ecs.
fn eachPart(ctx: ?*abi_node_types.c.ke_node_each_ctx, cid: Cid, size: usize) callconv(.c) ?*anyopaque {
    const api = ctx orelse return null;
    const each: *Each = @ptrCast(@alignCast(api.handle orelse return null));
    const at = std.mem.indexOfScalar(Cid, each.owner.columns, cid) orelse {
        log.warn("node types: a parallel_for asks for part {d}, which its behaviour does not declare", .{cid});
        return null;
    };
    if (each.owner.sizes[at] != size) {
        log.warn("node types: part {d} is {d} bytes, asked for as {d}", .{ cid, each.owner.sizes[at], size });
        return null;
    }
    return cellOf(each.seg, each.row, each.owner.columnOf(at), size);
}

/// What the ranges of one `parallel_for` share.
const EachRun = struct {
    walk: *const Walk,
    call: *const fn (?*abi_node_types.c.ke_node_each_ctx, ?*anyopaque, ?*const anyopaque, f32) callconv(.c) void,
    shared: ?*const anyopaque,
};

/// One range of a `parallel_for`, counted over the rows of every segment, the nodes leaving the tree
/// among them and skipped.
fn eachRange(data: ?*anyopaque, start: u32, end: u32, _: u32) callconv(.c) abi_result.c.ke_result {
    const run: *const EachRun = @ptrCast(@alignCast(data.?));
    const t = run.walk.behaviour.owner;
    var first: usize = 0;
    for (run.walk.segs) |*seg| {
        defer first += seg.count;
        if (first >= end) break;
        if (first + seg.count <= start) continue;
        var each: Each = .{ .api = .{ .part = &eachPart }, .owner = t, .seg = seg };
        each.api.handle = &each;
        for (@max(start, first) - first..@min(end, first + seg.count) - first) |row| {
            const status: *const NodeStatus = @ptrCast(cellOf(seg, row, t.columnOf(t.columns.len), @sizeOf(NodeStatus)) orelse continue);
            if (status.exiting != 0) continue;
            each.row = row;
            run.call(&each.api, if (t.has_fields) cellOf(seg, row, t.columnOf(0), t.sizes[0]) else null, run.shared, run.walk.dt);
        }
    }
    return R.ok;
}

/// Slot `parallel_for`. Hands the rows of the walk to the job system and waits for its ranges, which a
/// job of that system may.
fn parallelFor(ctx: ?*abi_node_types.c.ke_node_ctx, call: abi_node_types.c.ke_node_each_fn, shared: ?*const anyopaque, min_range: u32) callconv(.c) abi_result.c.ke_result {
    const w = walkOf(ctx) orelse return R.code(error.InvalidArgument);
    const b = w.behaviour;
    if (b.kind != .update and b.kind != .fixed_update) {
        log.warn("node types: {s} is neither an update nor a fixed update, and has no parallel_for", .{b.name});
        return R.code(error.NotSupported);
    }
    if (w.started) {
        log.warn("node types: {s} calls parallel_for after next", .{b.name});
        return R.code(error.InvalidArgument);
    }
    var run: EachRun = .{ .walk = w, .call = call orelse return R.code(error.InvalidArgument), .shared = shared };
    var count: usize = 0;
    for (w.segs) |seg| count += seg.count;
    if (count == 0) return R.ok;
    const jobs = b.owner.state.jobs;
    var completion: ?*abi_completion.c.ke_completion = null;
    const started = jobs.parallel_for.?(jobs, b.name.ptr, &eachRange, null, &run, @intCast(count), min_range, null, 0, &completion);
    if (started != R.ok) return started;
    const done = completion.?;
    defer done.release.?(done);
    return done.wait.?(done);
}

fn commandsOf(ctx: ?*abi_node_types.c.ke_node_ctx) ?*abi_ecs.c.ke_ecs_commands {
    const w = walkOf(ctx) orelse return null;
    const sys = w.sys orelse return null;
    return sys.commands.?(sys);
}

/// Slot `part`. Asks the ecs for the component, once the size asked for is the component's.
fn partOfNode(ctx: ?*abi_node_types.c.ke_node_ctx, node: Entity, cid: Cid, size: usize) callconv(.c) ?*anyopaque {
    const w = walkOf(ctx) orelse return null;
    if (node == invalid) return null;
    const s = w.behaviour.owner.state;
    var meta = std.mem.zeroes(abi_ecs_components.c.ke_component_meta);
    if (!s.ecs.component_meta.?(s.ecs, cid, &meta)) {
        log.warn("node types: asking for a part never registered ({d})", .{cid});
        return null;
    }
    if (meta.size != size) {
        log.warn("node types: part {d} is {d} bytes, asked for as {d}", .{ cid, meta.size, size });
        return null;
    }
    return s.ecs.component_get.?(s.ecs, node, cid);
}

/// Slot `parent`. Asks the scene tree.
fn parent(ctx: ?*abi_node_types.c.ke_node_ctx, node: Entity) callconv(.c) Entity {
    const w = walkOf(ctx) orelse return invalid;
    const s = w.behaviour.owner.state;
    return s.tree.parent.?(s.tree, node);
}

/// Slot `child`. Walks the children of `node` in the scene tree and compares their name component.
fn child(ctx: ?*abi_node_types.c.ke_node_ctx, node: Entity, name: ?[*:0]const u8) callconv(.c) Entity {
    const w = walkOf(ctx) orelse return invalid;
    const wanted = std.mem.span(name orelse return invalid);
    const s = w.behaviour.owner.state;
    var c = s.tree.first_child.?(s.tree, node);
    while (c != invalid) : (c = s.tree.next_sibling.?(s.tree, c)) {
        const n: *const abi_framework_components.c.ke_node_name = @ptrCast(@alignCast(s.ecs.component_get.?(s.ecs, c, s.name_cid) orelse continue));
        if (std.mem.eql(u8, std.mem.span(n.name orelse continue), wanted)) return c;
    }
    return invalid;
}

/// Slot `first_child`. Asks the scene tree.
fn firstChild(ctx: ?*abi_node_types.c.ke_node_ctx, node: Entity) callconv(.c) Entity {
    const w = walkOf(ctx) orelse return invalid;
    const s = w.behaviour.owner.state;
    return s.tree.first_child.?(s.tree, node);
}

/// Slot `next_sibling`. Asks the scene tree.
fn nextSibling(ctx: ?*abi_node_types.c.ke_node_ctx, node: Entity) callconv(.c) Entity {
    const w = walkOf(ctx) orelse return invalid;
    const s = w.behaviour.owner.state;
    return s.tree.next_sibling.?(s.tree, node);
}

/// Slot `ancestor`. Walks the parents in the scene tree and asks the ecs for the component.
fn ancestor(ctx: ?*abi_node_types.c.ke_node_ctx, node: Entity, held: Cid) callconv(.c) Entity {
    const w = walkOf(ctx) orelse return invalid;
    const s = w.behaviour.owner.state;
    var at = s.tree.parent.?(s.tree, node);
    while (at != invalid) : (at = s.tree.parent.?(s.tree, at)) {
        if (s.ecs.component_get.?(s.ecs, at, held) != null) return at;
    }
    return invalid;
}

/// Slot `axis`. Asks the input actions, 0 without them or for a name no map holds.
fn axis(ctx: ?*abi_node_types.c.ke_node_ctx, action: ?*const abi_node_types.c.ke_action_ref) callconv(.c) f32 {
    const w = walkOf(ctx) orelse return 0;
    const s = w.behaviour.owner.state;
    const id = actionNamed(s, (action orelse return 0).name) orelse return 0;
    return s.action_states.?.get_axis1d.?(s.action_states.?, id);
}

/// Slot `pressed`. Asks the input actions, false without them or for a name no map holds.
fn pressed(ctx: ?*abi_node_types.c.ke_node_ctx, action: ?*const abi_node_types.c.ke_action_ref) callconv(.c) bool {
    const w = walkOf(ctx) orelse return false;
    const s = w.behaviour.owner.state;
    const id = actionNamed(s, (action orelse return false).name) orelse return false;
    return s.action_states.?.was_action_pressed.?(s.action_states.?, id);
}

fn internName(s: *State, text: []const u8) ?[*:0]const u8 {
    if (s.names.getKey(text)) |known| return @ptrCast(known.ptr);
    const owned = heap.gpa.dupeZ(u8, text) catch return null;
    s.names.put(heap.gpa, owned[0..text.len], {}) catch {
        heap.gpa.free(owned);
        return null;
    };
    return owned.ptr;
}

fn freeText(s: *State, text: [*:0]const u8) void {
    const entry = s.texts.fetchRemove(@intFromPtr(text)) orelse return;
    heap.gpa.free(text[0 .. entry.value + 1]);
}

fn setText(s: *State, field: *?[*:0]const u8, text: [*:0]const u8) R.Error!void {
    const bytes = std.mem.span(text);
    const owned = heap.gpa.dupeZ(u8, bytes) catch return error.OutOfMemory;
    s.texts.put(heap.gpa, @intFromPtr(owned.ptr), bytes.len) catch {
        heap.gpa.free(owned);
        return error.OutOfMemory;
    };
    if (field.*) |old| freeText(s, old);
    field.* = owned.ptr;
}

fn offsetsOf(kind: abi_ecs_variant.c.ke_variant_type, table: ?[*]const abi_ecs_components.c.ke_component_field, count: u32) R.Error![]u32 {
    const fields = table orelse return heap.gpa.alloc(u32, 0) catch error.OutOfMemory;
    var n: usize = 0;
    for (fields[0..count]) |f| n += @intFromBool(f.type == kind);
    const offsets = heap.gpa.alloc(u32, n) catch return error.OutOfMemory;
    var at: usize = 0;
    for (fields[0..count]) |f| {
        if (f.type != kind) continue;
        offsets[at] = f.offset;
        at += 1;
    }
    return offsets;
}

fn spawnNode(s: *State, commands: *abi_ecs.c.ke_ecs_commands, type_cid: Cid, name: ?[*:0]const u8, under: Entity, components_in: ?[*]const abi_node_ids.c.ke_node_part, count: u32, out: *Entity) abi_result.c.ke_result {
    const t = findType(s, type_cid) orelse {
        log.warn("node types: spawning a type never registered ({d})", .{type_cid});
        return R.code(error.NotFound);
    };
    const components: []const abi_node_ids.c.ke_node_part = if (count == 0) &.{} else (components_in orelse return R.code(error.InvalidArgument))[0..count];
    for (components) |given| {
        const at = std.mem.indexOfScalar(Cid, t.columns, given.part) orelse {
            log.warn("node types: a spawn gives part {d}, which its type does not carry", .{given.part});
            return R.code(error.InvalidArgument);
        };
        if (given.data == null or given.size != t.sizes[at]) {
            log.warn("node types: a spawn gives part {d} {d} bytes, not its {d}", .{ given.part, given.size, t.sizes[at] });
            return R.code(error.InvalidArgument);
        }
    }
    var node: Entity = invalid;
    const kept = if (name) |given| internName(s, std.mem.span(given)) orelse return R.code(error.OutOfMemory) else null;
    var rc = s.tree.create_node_deferred.?(s.tree, kept, under, commands, &node);
    if (rc != R.ok) return rc;
    rc = commands.attach.?(commands, node, t.tag.?, null, 0);
    if (rc != R.ok) return rc;
    for (t.columns, t.prototypes, t.text_offsets, t.name_offsets) |c, proto, texts, names| {
        var data: ?*const anyopaque = proto.ptr;
        var copy: ?[]align(16) u8 = null;
        defer if (copy) |bytes| heap.gpa.free(bytes);
        for (components) |given| {
            if (given.part != c) continue;
            data = given.data;
            if (texts.len == 0 and names.len == 0) continue;
            const bytes = heap.gpa.alignedAlloc(u8, prototype_alignment, proto.len) catch return R.code(error.OutOfMemory);
            copy = bytes;
            @memcpy(bytes, @as([*]const u8, @ptrCast(given.data.?))[0..proto.len]);
            for (texts) |offset| {
                const slot: *?[*:0]const u8 = @ptrCast(@alignCast(bytes.ptr + offset));
                const given_text = slot.* orelse continue;
                slot.* = null;
                setText(s, slot, given_text) catch |err| return R.code(err);
            }
            for (names) |offset| {
                const slot: *?[*:0]const u8 = @ptrCast(@alignCast(bytes.ptr + offset));
                const given_name = slot.* orelse continue;
                slot.* = internName(s, std.mem.span(given_name)) orelse return R.code(error.OutOfMemory);
            }
            data = bytes.ptr;
        }
        rc = commands.attach.?(commands, node, c, data, proto.len);
        if (rc != R.ok) return rc;
    }
    const status: NodeStatus = .{ .readied = 0, .has_exit = @intFromBool(t.has_exit) };
    rc = commands.attach.?(commands, node, s.status_cid, &status, @sizeOf(NodeStatus));
    if (rc != R.ok) return rc;
    out.* = node;
    return R.ok;
}

fn lookupMeta(s: *State, name: [*:0]const u8) ?abi_ecs_components.c.ke_component_meta {
    var meta = std.mem.zeroes(abi_ecs_components.c.ke_component_meta);
    return if (s.ecs.component_lookup.?(s.ecs, name, &meta)) meta else null;
}

fn writeNamed(s: *State, memory: *anyopaque, meta: abi_ecs_components.c.ke_component_meta, field: [*:0]const u8, value: abi_ecs_variant.c.ke_variant) bool {
    const table = meta.fields orelse return false;
    var entry = [1]abi_ecs_variant.c.ke_variant_table_entry{.{ .key = field, .value = value, .consumed = false }};
    if (fields_apply.apply(s.ecs, .{ .nodes = &s.nodes }, memory, &entry, 1, @ptrCast(table), meta.field_count) != null) return false;
    return entry[0].consumed;
}

/// Slot `change_scene`. Finds the nearest ancestor holding a scene slot and writes the path
/// through the slot's field table.
fn changeScene(ctx: ?*abi_node_types.c.ke_node_ctx, path_in: ?[*:0]const u8) callconv(.c) abi_result.c.ke_result {
    const w = walkOf(ctx) orelse return R.code(error.InvalidArgument);
    const path = path_in orelse return R.code(error.InvalidArgument);
    const s = w.behaviour.owner.state;
    const meta = lookupMeta(s, scene_slot_name) orelse {
        log.warn("node types: changing scene with no scene slot registered", .{});
        return R.code(error.NotFound);
    };
    const holder = ancestor(ctx, w.self, meta.cid);
    if (holder == invalid) {
        log.warn("node types: changing scene from a node no scene slot holds", .{});
        return R.code(error.NotFound);
    }
    const slot = s.ecs.component_get.?(s.ecs, holder, meta.cid) orelse return R.code(error.NotFound);
    const value: abi_ecs_variant.c.ke_variant = .{ .type = abi_ecs_variant.c.KE_VARIANT_STRING, .unnamed_0 = .{ .s = path } };
    return if (writeNamed(s, slot, meta, scene_slot_path_field, value)) R.ok else R.code(error.InvalidArgument);
}

/// Slot `spawn` of the ctx: the node types' spawn with the behaviour's commands.
fn spawn(ctx: ?*abi_node_types.c.ke_node_ctx, type_cid: Cid, name: ?[*:0]const u8, under: Entity, components: ?[*]const abi_node_ids.c.ke_node_part, count: u32, out_node: ?*Entity) callconv(.c) abi_result.c.ke_result {
    const w = walkOf(ctx) orelse return R.code(error.InvalidArgument);
    const out = out_node orelse return R.code(error.InvalidArgument);
    const commands = commandsOf(ctx) orelse return R.code(error.InvalidArgument);
    return spawnNode(w.behaviour.owner.state, commands, type_cid, name, under, components, count, out);
}

/// Slot `destroy`. Records the destruction through the scene tree.
fn destroy(ctx: ?*abi_node_types.c.ke_node_ctx, node: Entity) callconv(.c) abi_result.c.ke_result {
    const w = walkOf(ctx) orelse return R.code(error.InvalidArgument);
    const s = w.behaviour.owner.state;
    if (statusOf(s, node) == null) return s.tree.destroy_node_deferred.?(s.tree, node, commandsOf(ctx));
    markLeaving(s, node);
    return R.ok;
}

fn statusOf(s: *State, node: Entity) ?*NodeStatus {
    return @ptrCast(@alignCast(s.ecs.component_get.?(s.ecs, node, s.status_cid) orelse return null));
}

fn markLeaving(s: *State, node: Entity) void {
    if (statusOf(s, node)) |status| status.exiting = 1;
    var at = s.tree.first_child.?(s.tree, node);
    while (at != invalid) : (at = s.tree.next_sibling.?(s.tree, at)) markLeaving(s, at);
}

fn leavingDone(s: *State, node: Entity) bool {
    if (statusOf(s, node)) |status| {
        if (status.exiting == 0 or (status.has_exit != 0 and status.exited == 0)) return false;
    }
    var at = s.tree.first_child.?(s.tree, node);
    while (at != invalid) : (at = s.tree.next_sibling.?(s.tree, at)) if (!leavingDone(s, at)) return false;
    return true;
}

/// Frees the texts the nodes of the subtree of `node` own.
fn freeTexts(s: *State, node: Entity) void {
    for (s.types.items) |t| {
        if (s.ecs.component_get.?(s.ecs, node, t.tag.?) == null) continue;
        for (t.columns, t.text_offsets) |cid, offsets| {
            if (offsets.len == 0) continue;
            const base: [*]u8 = @ptrCast(s.ecs.component_get.?(s.ecs, node, cid) orelse continue);
            for (offsets) |offset| {
                const slot: *?[*:0]const u8 = @ptrCast(@alignCast(base + offset));
                if (slot.*) |text| freeText(s, text);
                slot.* = null;
            }
        }
        break;
    }
    var at = s.tree.first_child.?(s.tree, node);
    while (at != invalid) : (at = s.tree.next_sibling.?(s.tree, at)) freeTexts(s, at);
}

/// The PostUpdate system that removes the nodes left: it records the destruction of each node
/// leaving the tree whose parent is not leaving, once every node of its subtree has run its exit.
fn reapLeaving(sys: ?*abi_schedule.c.ke_schedule_ctx, user: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    const s: *State = @ptrCast(@alignCast(user orelse return R.ok));
    for (viewOf(sys, 0)) |seg| {
        const statuses: [*]const NodeStatus = @ptrCast(@alignCast(seg.columns.?[0] orelse continue));
        for (seg.entities.?[0..seg.count], statuses[0..seg.count]) |node, status| {
            if (status.exiting == 0) continue;
            const up = s.tree.parent.?(s.tree, node);
            if (up != invalid) if (statusOf(s, up)) |above| if (above.exiting != 0) continue;
            if (!leavingDone(s, node)) continue;
            freeTexts(s, node);
            const rc = s.tree.destroy_node_deferred.?(s.tree, node, sys.?.commands.?(sys));
            if (rc != R.ok) return rc;
        }
    }
    return R.ok;
}

/// Slot `find_type` of the ctx: the node types' find_type.
fn ctxFindType(ctx: ?*abi_node_types.c.ke_node_ctx, name: ?[*:0]const u8, out_type: ?*Cid) callconv(.c) abi_result.c.ke_result {
    const w = walkOf(ctx) orelse return R.code(error.InvalidArgument);
    return vtFindType(&w.behaviour.owner.state.api, name, out_type);
}

/// The id of the action a name stands for. An id found is kept, since maps only add actions; a name no
/// map holds is asked again on every read, so a map added later is seen, and is logged once.
fn actionNamed(s: *State, name: ?[*:0]const u8) ?i32 {
    const actions = s.actions orelse return null;
    if (s.action_states == null) return null;
    const text = name orelse return null;
    const key = std.mem.span(text);
    if (s.action_ids.get(key)) |id| return id;
    const id = actions.get_action_id.?(actions, text);
    if (id < 0) {
        if (!s.missing_actions.contains(key)) {
            const owned = heap.gpa.dupe(u8, key) catch return null;
            s.missing_actions.put(heap.gpa, owned, {}) catch heap.gpa.free(owned);
            log.warn("node types: no input action is named {s}", .{key});
        }
        return null;
    }
    const owned = heap.gpa.dupe(u8, key) catch return id;
    s.action_ids.put(heap.gpa, owned, id) catch heap.gpa.free(owned);
    return id;
}

/// Slot `set_text` of the ctx: the nodes' set_text.
fn ctxSetText(ctx: ?*abi_node_types.c.ke_node_ctx, field: ?*?[*:0]const u8, text: ?[*:0]const u8) callconv(.c) abi_result.c.ke_result {
    const w = walkOf(ctx) orelse return R.code(error.InvalidArgument);
    return vtSetText(&w.behaviour.owner.state.nodes, field, text);
}

/// Slot `name` of the ctx: the nodes' name.
fn ctxName(ctx: ?*abi_node_types.c.ke_node_ctx, text: ?[*:0]const u8) callconv(.c) ?[*:0]const u8 {
    const w = walkOf(ctx) orelse return null;
    return vtName(&w.behaviour.owner.state.nodes, text);
}

/// Slot `set_text` of the nodes. Copies the text and frees the copy it replaces.
fn vtSetText(self: ?*abi_nodes.c.ke_nodes, field: ?*?[*:0]const u8, text: ?[*:0]const u8) callconv(.c) abi_result.c.ke_result {
    const s = stateOfNodes(self) orelse return R.code(error.InvalidArgument);
    const slot = field orelse return R.code(error.InvalidArgument);
    setText(s, slot, text orelse return R.code(error.InvalidArgument)) catch |err| return R.code(err);
    return R.ok;
}

/// Slot `name` of the nodes. Answers the one pointer every call with the same characters gets.
fn vtName(self: ?*abi_nodes.c.ke_nodes, text: ?[*:0]const u8) callconv(.c) ?[*:0]const u8 {
    const s = stateOfNodes(self) orelse return null;
    return internName(s, std.mem.span(text orelse return null));
}

/// Slot `exit`. Forwards the request to the scheduler.
fn exit(ctx: ?*abi_node_types.c.ke_node_ctx) callconv(.c) void {
    const w = walkOf(ctx) orelse return;
    const loop = w.behaviour.owner.state.loop;
    loop.request_exit.?(loop);
}

/// Slot `raise`. Records an entity carrying a copy of `data` as a broadcast event, read by every node whose type handles it.
fn raise(ctx: ?*abi_node_types.c.ke_node_ctx, event_cid: Cid, data: ?*const anyopaque, size: usize) callconv(.c) abi_result.c.ke_result {
    return raiseTo(ctx, event_cid, invalid, data, size);
}

/// Slot `raise_to`. As `raise`, for an addressed event, read by that node alone.
fn raiseTo(ctx: ?*abi_node_types.c.ke_node_ctx, event_cid: Cid, target: Entity, data: ?*const anyopaque, size: usize) callconv(.c) abi_result.c.ke_result {
    const w = walkOf(ctx) orelse return R.code(error.InvalidArgument);
    return record(w.behaviour.owner.state, commandsOf(ctx), event_cid, target, data, size);
}

/// Slot `raise` of the node types.
fn vtRaise(self: ?*abi_nodes.c.ke_nodes, commands: ?*abi_ecs.c.ke_ecs_commands, event_cid: Cid, target: Entity, data: ?*const anyopaque, size: usize) callconv(.c) abi_result.c.ke_result {
    const s = stateOfNodes(self) orelse return R.code(error.InvalidArgument);
    return record(s, commands, event_cid, target, data, size);
}

fn record(s: *State, commands: ?*abi_ecs.c.ke_ecs_commands, event_cid: Cid, target: Entity, data: ?*const anyopaque, size: usize) abi_result.c.ke_result {
    if (commands == null) return R.code(error.InvalidArgument);
    const e = findEvent(s, event_cid) orelse {
        log.warn("node types: raising an event never registered ({d})", .{event_cid});
        return R.code(error.NotFound);
    };
    if (size != e.size or (data == null and size != 0)) {
        log.warn("node types: event {s} is {d} bytes, raised with {d}", .{ e.name, e.size, size });
        return R.code(error.InvalidArgument);
    }
    if (e.addressed == (target == invalid)) {
        log.warn("node types: event {s} is {s}, raised {s}", .{ e.name, if (e.addressed) "addressed" else "broadcast", if (target == invalid) "to no node" else "to a node" });
        return R.code(error.InvalidArgument);
    }
    var entity: Entity = invalid;
    var rc = commands.?.spawn.?(commands, &entity);
    if (rc != R.ok) return rc;
    rc = commands.?.attach.?(commands, entity, e.cid, data, size);
    if (rc != R.ok) return rc;
    const addressee: abi_framework_components.c.ke_event_target = .{ .node = target };
    rc = commands.?.attach.?(commands, entity, s.target_cid, &addressee, @sizeOf(abi_framework_components.c.ke_event_target));
    if (rc != R.ok) return rc;
    const stamp: EventStamp = .{ .sequence = s.loop.sequence.?(s.loop) };
    return commands.?.attach.?(commands, entity, s.stamp_cid, &stamp, @sizeOf(EventStamp));
}

fn viewOf(sys: ?*abi_schedule.c.ke_schedule_ctx, query: u32) []const abi_ecs.c.ke_ecs_segment {
    var count: usize = 0;
    const segs = sys.?.view.?(sys, query, &count) orelse return &.{};
    return segs[0..count];
}

/// The body of every behaviour system: builds the walk over the system's queries and hands it to
/// the behaviour once.
fn behaviourSystem(sys: ?*abi_schedule.c.ke_schedule_ctx, user: ?*anyopaque, dt: f32) callconv(.c) abi_result.c.ke_result {
    const b: *Behaviour = @ptrCast(@alignCast(user orelse return R.ok));
    var w: Walk = .{
        .api = .{
            .next = &next,
            .part = &partOfNode,
            .set_text = &ctxSetText,
            .name = &ctxName,
            .parent = &parent,
            .child = &child,
            .first_child = &firstChild,
            .next_sibling = &nextSibling,
            .axis = &axis,
            .pressed = &pressed,
            .spawn = &spawn,
            .change_scene = &changeScene,
            .destroy = &destroy,
            .raise = &raise,
            .raise_to = &raiseTo,
            .exit = &exit,
            .find_type = &ctxFindType,
            .parallel_for = &parallelFor,
        },
        .sys = sys,
        .behaviour = b,
        .dt = dt,
        .segs = &.{},
    };
    w.api.handle = &w;
    if (b.kind == .on) {
        w.events = viewOf(sys, 0);
        w.segs = viewOf(sys, 1);
        while (w.ev_seg < w.events.len and w.events[w.ev_seg].count == 0) w.ev_seg += 1;
        if (w.ev_seg >= w.events.len or w.segs.len == 0) return R.ok;
    } else {
        w.segs = viewOf(sys, 0);
    }
    const s = b.owner.state;
    s.running = sys;
    defer s.running = null;
    return switch (b.run) {
        .update => |run| run.?(&w.api, b.owner.user_data, dt),
        .ready => |run| run.?(&w.api, b.owner.user_data),
        .on => |run| run.?(&w.api, b.owner.user_data),
    };
}

/// The PreUpdate system of an event type: records the destruction of every event of the type.
/// The body of an event's clearing system: despawns the events of its type that every schedule
/// reading the type has seen.
fn clearEvents(sys: ?*abi_schedule.c.ke_schedule_ctx, user: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    const e: *Event = @ptrCast(@alignCast(user orelse return R.ok));
    const commands = sys.?.commands.?(sys);
    for (viewOf(sys, 0)) |seg| {
        const stamps: [*]const EventStamp = @ptrCast(@alignCast(seg.columns.?[1].?));
        for (seg.entities.?[0..seg.count], stamps[0..seg.count]) |entity, stamp| {
            if (!seenByEveryReader(e.owner, e.cid, stamp.sequence)) continue;
            const rc = commands.?.despawn.?(commands, entity);
            if (rc != R.ok) return rc;
        }
    }
    return R.ok;
}

/// Whether every schedule of the node types that reads `cid` completed a run numbered `stamp` or
/// later, each schedule being the user its executable was added to the scheduler with.
fn seenByEveryReader(s: *State, cid: Cid, stamp: u64) bool {
    if (!s.attached) return true;
    for ([_]*abi_schedule.c.ke_schedule{ s.first, s.fixed, s.main, s.post }) |schedule| {
        if (!schedule.reads.?(schedule, cid)) continue;
        if (!s.loop.completed_since.?(s.loop, schedule, stamp + 1)) return false;
    }
    return true;
}

fn scheduleOf(s: *State, kind: Kind) *abi_schedule.c.ke_schedule {
    return switch (kind) {
        .ready, .exit => s.first,
        .fixed_update => s.fixed,
        .update => s.main,
        .on => s.post,
    };
}

fn setOf(s: *State, kind: Kind) *const [1]abi_schedule.c.ke_schedule_set_id {
    return switch (kind) {
        .ready, .exit => &s.pre_update,
        .update => &s.update,
        .fixed_update => &s.fixed_update,
        .on => &s.post_update,
    };
}

fn freeBehaviour(b: *Behaviour) void {
    heap.gpa.free(b.name);
    heap.gpa.free(b.terms);
    heap.gpa.destroy(b);
}

fn unregisterBehaviour(s: *State, b: *Behaviour) void {
    if (!b.registered) return;
    const schedule = scheduleOf(s, b.kind);
    _ = schedule.unregister_system.?(schedule, b.system);
    b.registered = false;
}

fn freeType(s: *State, t: *Type) void {
    for (t.behaviours.items) |b| {
        unregisterBehaviour(s, b);
        freeBehaviour(b);
    }
    t.behaviours.deinit(heap.gpa);
    for (t.proto_texts.items) |text| heap.gpa.free(text);
    t.proto_texts.deinit(heap.gpa);
    for (t.text_offsets) |offsets| heap.gpa.free(offsets);
    heap.gpa.free(t.text_offsets);
    for (t.name_offsets) |offsets| heap.gpa.free(offsets);
    heap.gpa.free(t.name_offsets);
    for (t.prototypes) |p| heap.gpa.free(p);
    heap.gpa.free(t.prototypes);
    heap.gpa.free(t.sizes);
    heap.gpa.free(t.columns);
    heap.gpa.destroy(t);
}

fn addBehaviour(s: *State, t: *Type, kind: Kind, run: Run, event: ?*Event, type_name: []const u8) R.Error!void {
    const suffix = switch (kind) {
        .ready => "ready",
        .update => "update",
        .fixed_update => "fixed_update",
        .on => "on",
        .exit => "exit",
    };
    const name = std.fmt.allocPrintSentinel(heap.gpa, "{s}.{s}{s}{s}", .{ type_name, suffix, if (event) |_| "." else "", if (event) |e| e.name else "" }, 0) catch return error.OutOfMemory;
    errdefer heap.gpa.free(name);
    const status = t.columnOf(t.columns.len);
    const terms = heap.gpa.alloc(abi_ecs.c.ke_ecs_query_term, status + 1) catch return error.OutOfMemory;
    errdefer heap.gpa.free(terms);
    if (t.tag) |tag| terms[0] = .{ .component = tag, .access = abi_ecs.c.KE_ECS_ACCESS_READ };
    for (t.columns, 0..) |c, i| terms[t.columnOf(i)] = .{ .component = c, .access = abi_ecs.c.KE_ECS_ACCESS_WRITE };
    terms[status] = .{ .component = s.status_cid, .access = if (kind == .ready or kind == .exit) abi_ecs.c.KE_ECS_ACCESS_WRITE else abi_ecs.c.KE_ECS_ACCESS_READ };

    const b = heap.gpa.create(Behaviour) catch return error.OutOfMemory;
    errdefer heap.gpa.destroy(b);
    b.* = .{ .owner = t, .kind = kind, .run = run, .event = event, .name = name, .terms = terms };
    if (event) |e| {
        b.event_terms = .{ .{ .component = e.cid, .access = abi_ecs.c.KE_ECS_ACCESS_READ }, .{ .component = s.target_cid, .access = abi_ecs.c.KE_ECS_ACCESS_READ }, .{ .component = s.stamp_cid, .access = abi_ecs.c.KE_ECS_ACCESS_READ } };
        b.queries = .{
            .{ .terms = &b.event_terms, .term_count = 3 },
            .{ .terms = terms.ptr, .term_count = @intCast(terms.len) },
        };
    } else {
        b.queries[0] = .{ .terms = terms.ptr, .term_count = @intCast(terms.len) };
    }
    t.behaviours.append(heap.gpa, b) catch return error.OutOfMemory;
    errdefer _ = t.behaviours.pop();
    if (s.attached) try registerBehaviour(s, b);
}

fn registerBehaviour(s: *State, b: *Behaviour) R.Error!void {
    var params = std.mem.zeroes(abi_schedule.c.ke_schedule_system_desc);
    params.name = b.name.ptr;
    params.sets = setOf(s, b.kind);
    params.set_count = 1;
    params.user_data = b;
    params.execute = behaviourSystem;
    params.exclusive = true;
    params.query_count = if (b.event != null) 2 else 1;
    params.queries = &b.queries;
    const schedule = scheduleOf(s, b.kind);
    try R.check(schedule.register_system.?(schedule, &params, &b.system));
    b.registered = true;
}

/// The entries before the zeroed one that ends a table, found by the field `key` that is null in it.
fn tableOf(comptime T: type, table: ?*const T, comptime key: []const u8) []const T {
    const entries: [*]const T = @ptrCast(table orelse return &.{});
    return entries[0..tableLength(T, table, key)];
}

fn tableLength(comptime T: type, table: ?*const T, comptime key: []const u8) u32 {
    const entries: [*]const T = @ptrCast(table orelse return 0);
    var n: u32 = 0;
    while (@field(entries[n], key) != null) n += 1;
    return n;
}

fn prototypeOf(t: *Type, size: usize, initial: ?*const anyopaque, offsets: []const u32, names: []const u32) R.Error![]align(16) u8 {
    const p = heap.gpa.alignedAlloc(u8, prototype_alignment, size) catch return error.OutOfMemory;
    errdefer heap.gpa.free(p);
    if (initial) |bytes| @memcpy(p, @as([*]const u8, @ptrCast(bytes))[0..size]) else @memset(p, 0);
    for (offsets) |offset| {
        const slot: *?[*:0]const u8 = @ptrCast(@alignCast(p.ptr + offset));
        const text = slot.* orelse continue;
        const owned = heap.gpa.dupeZ(u8, std.mem.span(text)) catch return error.OutOfMemory;
        t.proto_texts.append(heap.gpa, owned) catch {
            heap.gpa.free(owned);
            return error.OutOfMemory;
        };
        slot.* = owned.ptr;
    }
    for (names) |offset| {
        const slot: *?[*:0]const u8 = @ptrCast(@alignCast(p.ptr + offset));
        const text = slot.* orelse continue;
        slot.* = internName(t.state, std.mem.span(text)) orelse return error.OutOfMemory;
    }
    return p;
}

/// The event each handler of a table names, checked against the function and the size it gives. The
/// caller frees the slice.
fn eventsOf(s: *State, name: []const u8, handlers: []const abi_node_types.c.ke_node_handler) R.Error![]*Event {
    const handled = heap.gpa.alloc(*Event, handlers.len) catch return error.OutOfMemory;
    errdefer heap.gpa.free(handled);
    for (handlers, handled) |handler, *event| {
        const event_name = handler.event.?;
        if (handler.on == null) {
            log.warn("node types: {s} has no function for the handler of {s}", .{ name, event_name });
            return error.InvalidArgument;
        }
        event.* = findEventNamed(s, std.mem.span(event_name)) orelse {
            log.warn("node types: {s} handles {s}, an event never registered", .{ name, event_name });
            return error.NotFound;
        };
        if (handler.size != event.*.size) {
            log.warn("node types: {s} reads {s} as {d} bytes, not its {d}", .{ name, event_name, handler.size, event.*.size });
            return error.InvalidArgument;
        }
    }
    return handled;
}

fn registerType(s: *State, desc: *const abi_node_types.c.ke_node_type_desc) R.Error!Cid {
    const name = desc.name orelse return error.InvalidArgument;
    if (desc.fields_size == 0 and (desc.fields != null or desc.initial != null)) {
        log.warn("node types: type {s} has a field table or initial bytes but no fields", .{name});
        return error.InvalidArgument;
    }
    const field_count = tableLength(abi_ecs_components.c.ke_component_field, desc.fields, "name");
    const field_table: ?[*]const abi_ecs_components.c.ke_component_field = @ptrCast(desc.fields);
    const with = tableOf(abi_node_types.c.ke_node_with, desc.with, "component");
    const handlers = tableOf(abi_node_types.c.ke_node_handler, desc.handlers, "event");
    const handled = try eventsOf(s, std.mem.span(name), handlers);
    defer heap.gpa.free(handled);

    const own: usize = if (desc.fields_size != 0) 1 else 0;
    const count = own + with.len;
    const t = heap.gpa.create(Type) catch return error.OutOfMemory;
    t.* = .{ .state = s, .tag = null, .has_fields = own == 1, .columns = &.{}, .sizes = &.{}, .prototypes = &.{}, .text_offsets = &.{}, .name_offsets = &.{}, .user_data = desc.user_data };
    errdefer freeType(s, t);
    t.columns = heap.gpa.alloc(Cid, count) catch return error.OutOfMemory;
    t.sizes = heap.gpa.alloc(usize, count) catch return error.OutOfMemory;
    t.prototypes = heap.gpa.alloc([]align(16) u8, count) catch return error.OutOfMemory;
    for (t.prototypes) |*p| p.* = &.{};
    t.text_offsets = heap.gpa.alloc([]u32, count) catch return error.OutOfMemory;
    for (t.text_offsets) |*o| o.* = &.{};
    t.name_offsets = heap.gpa.alloc([]u32, count) catch return error.OutOfMemory;
    for (t.name_offsets) |*o| o.* = &.{};

    for (with, 0..) |entry, i| {
        const carried = entry.component.?;
        R.check(s.ecs.component_register.?(s.ecs, carried, &t.columns[own + i])) catch |err| {
            log.warn("node types: type {s} carries {s}, which the ecs refused", .{ name, std.mem.span(carried.*.name.?) });
            return err;
        };
        t.sizes[own + i] = carried.*.size;
        t.text_offsets[own + i] = try offsetsOf(abi_ecs_variant.c.KE_VARIANT_TEXT, @ptrCast(carried.*.fields), tableLength(abi_ecs_components.c.ke_component_field, carried.*.fields, "name"));
        t.name_offsets[own + i] = try offsetsOf(abi_ecs_variant.c.KE_VARIANT_NAME, @ptrCast(carried.*.fields), tableLength(abi_ecs_components.c.ke_component_field, carried.*.fields, "name"));
        t.prototypes[own + i] = try prototypeOf(t, carried.*.size, entry.initial, t.text_offsets[own + i], t.name_offsets[own + i]);
    }
    const tag_name = std.fmt.allocPrintSentinel(heap.gpa, "node.{s}", .{name}, 0) catch return error.OutOfMemory;
    defer heap.gpa.free(tag_name);
    const tag: abi_ecs_components.c.ke_component_desc = .{ .name = tag_name.ptr, .size = 0, .alignment = 0 };
    var tag_cid: Cid = 0;
    try R.check(s.ecs.component_register.?(s.ecs, &tag, &tag_cid));
    t.tag = tag_cid;
    if (desc.fields_size != 0) {
        const fields: abi_ecs_components.c.ke_component_desc = .{ .name = name, .size = desc.fields_size, .alignment = desc.fields_alignment, .fields = desc.fields };
        try R.check(s.ecs.component_register.?(s.ecs, &fields, &t.columns[0]));
        t.sizes[0] = desc.fields_size;
        t.text_offsets[0] = try offsetsOf(abi_ecs_variant.c.KE_VARIANT_TEXT, field_table, field_count);
        t.name_offsets[0] = try offsetsOf(abi_ecs_variant.c.KE_VARIANT_NAME, field_table, field_count);
        t.prototypes[0] = try prototypeOf(t, desc.fields_size, desc.initial, t.text_offsets[0], t.name_offsets[0]);
    }

    const type_name = std.mem.span(name);
    if (desc.ready != null) try addBehaviour(s, t, .ready, .{ .ready = desc.ready }, null, type_name);
    if (desc.update != null) try addBehaviour(s, t, .update, .{ .update = desc.update }, null, type_name);
    if (desc.fixed_update != null) try addBehaviour(s, t, .fixed_update, .{ .update = desc.fixed_update }, null, type_name);
    if (desc.exit != null) try addBehaviour(s, t, .exit, .{ .ready = desc.exit }, null, type_name);
    t.has_exit = desc.exit != null;
    for (handlers, handled) |handler, event| try addBehaviour(s, t, .on, .{ .on = handler.on }, event, type_name);

    s.types.append(heap.gpa, t) catch return error.OutOfMemory;
    return tag_cid;
}

fn registerOverParts(s: *State, desc: *const abi_node_types.c.ke_node_behaviour_desc) R.Error!void {
    const name = std.mem.span(desc.name orelse return error.InvalidArgument);
    const names: [*]const ?[*:0]const u8 = @ptrCast(desc.parts orelse return error.InvalidArgument);
    var count: usize = 0;
    while (names[count] != null) count += 1;
    const handlers = tableOf(abi_node_types.c.ke_node_handler, desc.handlers, "event");
    if (count == 0 or (desc.update == null and desc.fixed_update == null and handlers.len == 0)) {
        log.warn("node types: the behaviour {s} names no part or gives no function", .{name});
        return error.InvalidArgument;
    }
    const handled = try eventsOf(s, name, handlers);
    defer heap.gpa.free(handled);

    const t = heap.gpa.create(Type) catch return error.OutOfMemory;
    t.* = .{ .state = s, .tag = null, .has_fields = false, .columns = &.{}, .sizes = &.{}, .prototypes = &.{}, .text_offsets = &.{}, .name_offsets = &.{}, .user_data = desc.user_data };
    errdefer freeType(s, t);
    t.columns = heap.gpa.alloc(Cid, count) catch return error.OutOfMemory;
    t.sizes = heap.gpa.alloc(usize, count) catch return error.OutOfMemory;
    for (names[0..count], 0..) |part_name, i| {
        const meta = lookupMeta(s, part_name.?) orelse {
            log.warn("node types: the behaviour {s} is over {s}, a part never registered", .{ name, part_name.? });
            return error.NotFound;
        };
        if (std.mem.indexOfScalar(Cid, t.columns[0..i], meta.cid) != null) {
            log.warn("node types: the behaviour {s} names the part {s} twice", .{ name, part_name.? });
            return error.InvalidArgument;
        }
        t.columns[i] = meta.cid;
        t.sizes[i] = meta.size;
    }
    if (desc.update != null) try addBehaviour(s, t, .update, .{ .update = desc.update }, null, name);
    if (desc.fixed_update != null) try addBehaviour(s, t, .fixed_update, .{ .update = desc.fixed_update }, null, name);
    for (handlers, handled) |handler, event| try addBehaviour(s, t, .on, .{ .on = handler.on }, event, name);
    s.over_parts.append(heap.gpa, t) catch return error.OutOfMemory;
}

/// Slot `register_behaviour`.
fn vtRegisterBehaviour(self: ?*abi_node_types.c.ke_node_types, desc_in: ?*const abi_node_types.c.ke_node_behaviour_desc) callconv(.c) abi_result.c.ke_result {
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    registerOverParts(s, desc_in orelse return R.code(error.InvalidArgument)) catch |err| return R.code(err);
    return R.ok;
}

/// Slot `register_type`.
fn vtRegisterType(self: ?*abi_node_types.c.ke_node_types, desc_in: ?*const abi_node_types.c.ke_node_type_desc, out_type: ?*Cid) callconv(.c) abi_result.c.ke_result {
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    const desc = desc_in orelse return R.code(error.InvalidArgument);
    const out = out_type orelse return R.code(error.InvalidArgument);
    out.* = registerType(s, desc) catch |err| return R.code(err);
    return R.ok;
}

fn registerEvent(s: *State, params: *const abi_node_types.c.ke_event_desc) R.Error!Cid {
    const name = params.name orelse return error.InvalidArgument;
    const addressed = switch (params.form) {
        abi_node_types.c.KE_EVENT_ADDRESSED => true,
        abi_node_types.c.KE_EVENT_BROADCAST => false,
        else => {
            log.warn("node types: event {s} has a form that is neither addressed nor broadcast ({d})", .{ std.mem.span(name), params.form });
            return error.InvalidArgument;
        },
    };
    const e = heap.gpa.create(Event) catch return error.OutOfMemory;
    errdefer heap.gpa.destroy(e);
    e.* = .{ .owner = s, .addressed = addressed, .cid = 0, .size = params.size, .name = heap.gpa.dupeZ(u8, std.mem.span(name)) catch return error.OutOfMemory };
    errdefer heap.gpa.free(e.name);
    const component: abi_ecs_components.c.ke_component_desc = .{ .name = name, .size = params.size, .alignment = params.alignment };
    try R.check(s.ecs.component_register.?(s.ecs, &component, &e.cid));
    e.terms = .{ .{ .component = e.cid, .access = abi_ecs.c.KE_ECS_ACCESS_WRITE }, .{ .component = s.stamp_cid, .access = abi_ecs.c.KE_ECS_ACCESS_READ } };
    e.queries = .{.{ .terms = &e.terms, .term_count = 2 }};
    s.events.append(heap.gpa, e) catch return error.OutOfMemory;
    errdefer _ = s.events.pop();
    if (s.attached) try registerClear(s, e);
    return e.cid;
}

fn registerClear(s: *State, e: *Event) R.Error!void {
    const system_name = std.fmt.allocPrintSentinel(heap.gpa, "{s}.clear", .{e.name}, 0) catch return error.OutOfMemory;
    defer heap.gpa.free(system_name);
    var p = std.mem.zeroes(abi_schedule.c.ke_schedule_system_desc);
    p.name = system_name.ptr;
    p.sets = &s.pre_update;
    p.set_count = 1;
    p.user_data = e;
    p.execute = clearEvents;
    p.queries = &e.queries;
    p.query_count = 1;
    try R.check(s.first.register_system.?(s.first, &p, &e.system));
    e.registered = true;
}

/// Slot `register_event`.
fn vtRegisterEvent(self: ?*abi_node_types.c.ke_node_types, params_in: ?*const abi_node_types.c.ke_event_desc, out_event: ?*Cid) callconv(.c) abi_result.c.ke_result {
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    const params = params_in orelse return R.code(error.InvalidArgument);
    const out = out_event orelse return R.code(error.InvalidArgument);
    out.* = registerEvent(s, params) catch |err| return R.code(err);
    return R.ok;
}

/// The destroy of the handle. Unregisters every system and frees the types, the events and the
/// `State`.
/// Slot `spawn`. Records the node through the scene tree, then its type's components, each a copy
/// of its prototype, and a status not yet readied.
fn vtSpawn(self: ?*abi_nodes.c.ke_nodes, commands_in: ?*abi_ecs.c.ke_ecs_commands, type_cid: Cid, name: ?[*:0]const u8, under: Entity, components: ?[*]const abi_node_ids.c.ke_node_part, count: u32, out_node: ?*Entity) callconv(.c) abi_result.c.ke_result {
    const s = stateOfNodes(self) orelse return R.code(error.InvalidArgument);
    const commands = commands_in orelse return R.code(error.InvalidArgument);
    const out = out_node orelse return R.code(error.InvalidArgument);
    return spawnNode(s, commands, type_cid, name, under, components, count, out);
}

/// Slot `find_type`. Looks up the tag the type was registered under in the ecs.
fn vtFindType(self: ?*abi_node_types.c.ke_node_types, name_in: ?[*:0]const u8, out_type: ?*Cid) callconv(.c) abi_result.c.ke_result {
    const out = out_type orelse return R.code(error.InvalidArgument);
    out.* = abi_ecs_components.c.KE_COMPONENT_INVALID;
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    const name = name_in orelse return R.code(error.InvalidArgument);
    const tag_name = std.fmt.allocPrintSentinel(heap.gpa, "node.{s}", .{name}, 0) catch return R.code(error.OutOfMemory);
    defer heap.gpa.free(tag_name);
    var meta = std.mem.zeroes(abi_ecs_components.c.ke_component_meta);
    if (!s.ecs.component_lookup.?(s.ecs, tag_name.ptr, &meta) or findType(s, meta.cid) == null) {
        log.warn("node types: no type is registered as {s}", .{name});
        return R.code(error.NotFound);
    }
    out.* = meta.cid;
    return R.ok;
}

/// Slot `find_part`. Asks the ecs for the part registered under the name.
fn vtFindPart(self: ?*abi_node_types.c.ke_node_types, name_in: ?[*:0]const u8, out_part: ?*Cid) callconv(.c) abi_result.c.ke_result {
    const out = out_part orelse return R.code(error.InvalidArgument);
    out.* = abi_ecs_components.c.KE_COMPONENT_INVALID;
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    const name = name_in orelse return R.code(error.InvalidArgument);
    var meta = std.mem.zeroes(abi_ecs_components.c.ke_component_meta);
    if (!s.ecs.component_lookup.?(s.ecs, name, &meta)) {
        log.warn("node types: no part is registered as {s}", .{name});
        return R.code(error.NotFound);
    }
    out.* = meta.cid;
    return R.ok;
}

/// Slot `initial`. The prototype the type copies into each node it spawns.
fn vtInitial(self: ?*abi_nodes.c.ke_nodes, type_cid: Cid, carried: Cid) callconv(.c) ?*const anyopaque {
    const s = stateOfNodes(self) orelse return null;
    const t = findType(s, type_cid) orelse return null;
    for (t.columns, t.prototypes) |c, proto| {
        if (c == carried) return proto.ptr;
    }
    return null;
}

/// Slot `carries`.
fn vtCarries(self: ?*abi_nodes.c.ke_nodes, type_cid: Cid, cid: Cid) callconv(.c) bool {
    const s = stateOfNodes(self) orelse return false;
    const t = findType(s, type_cid) orelse return false;
    return std.mem.indexOfScalar(Cid, t.columns, cid) != null;
}

fn handlesEvent(t: *const Type, event_cid: Cid) bool {
    for (t.behaviours.items) |b| if (b.kind == .on and b.event.?.cid == event_cid) return true;
    return false;
}

fn carriesAll(s: *State, node: Entity, cids: []const Cid) bool {
    for (cids) |cid| if (s.ecs.component_get.?(s.ecs, node, cid) == null) return false;
    return true;
}

/// Slot `handles`. A handler of the type whose tag the node carries, or one over parts the node carries all of.
fn vtHandles(self: ?*abi_nodes.c.ke_nodes, node: Entity, event_cid: Cid) callconv(.c) bool {
    const s = stateOfNodes(self) orelse return false;
    for (s.types.items) |t| if (handlesEvent(t, event_cid) and carriesAll(s, node, &.{t.tag.?})) return true;
    for (s.over_parts.items) |t| if (handlesEvent(t, event_cid) and carriesAll(s, node, t.columns)) return true;
    return false;
}

fn vtDestroy(self_in: ?*abi_node_types.c.ke_node_types) callconv(.c) void {
    const s = stateOf(self_in) orelse return;
    detachFrom(s);
    for (s.roots.items) |root| freeRoot(root);
    s.roots.deinit(heap.gpa);
    for (s.types.items) |t| freeType(s, t);
    s.types.deinit(heap.gpa);
    for (s.over_parts.items) |t| freeType(s, t);
    s.over_parts.deinit(heap.gpa);
    for (s.events.items) |e| {
        heap.gpa.free(e.name);
        heap.gpa.destroy(e);
    }
    s.events.deinit(heap.gpa);
    var keys = s.action_ids.keyIterator();
    while (keys.next()) |k| heap.gpa.free(k.*);
    s.action_ids.deinit(heap.gpa);
    var missing = s.missing_actions.keyIterator();
    while (missing.next()) |k| heap.gpa.free(k.*);
    s.missing_actions.deinit(heap.gpa);
    var interned = s.names.keyIterator();
    while (interned.next()) |k| heap.gpa.free(k.ptr[0 .. k.len + 1]);
    s.names.deinit(heap.gpa);
    var owned = s.texts.iterator();
    while (owned.next()) |entry| heap.gpa.free(@as([*]const u8, @ptrFromInt(entry.key_ptr.*))[0 .. entry.value_ptr.* + 1]);
    s.texts.deinit(heap.gpa);
    heap.gpa.destroy(s);
}

fn detachFrom(s: *State) void {
    if (!s.attached) return;
    for ([_][]const *Type{ s.types.items, s.over_parts.items }) |owners| for (owners) |t| for (t.behaviours.items) |b| unregisterBehaviour(s, b);
    for (s.events.items) |e| if (e.registered) {
        _ = s.first.unregister_system.?(s.first, e.system);
        e.registered = false;
    };
    _ = s.post.unregister_system.?(s.post, s.reap);
    s.attached = false;
}

/// Slot `commands` of the nodes. The queue of the system the running behaviour is the body of.
fn vtCommands(self: ?*abi_nodes.c.ke_nodes) callconv(.c) ?*abi_ecs.c.ke_ecs_commands {
    const s = stateOfNodes(self) orelse return null;
    const sys = s.running orelse return null;
    return sys.commands.?(sys);
}

fn freeRoot(root: Root) void {
    heap.gpa.free(root.name);
    if (root.fields) |bytes| heap.gpa.free(bytes);
}

/// Records the root into the queue the pre-update schedule applies when its next run starts.
fn recordRoot(s: *State, type_cid: Cid, name: [*:0]const u8, fields: ?*const anyopaque, size: usize) R.Error!void {
    const commands = s.first.commands.?(s.first) orelse return error.General;
    var node: Entity = invalid;
    if (fields == null) return R.check(spawnNode(s, commands, type_cid, name, invalid, null, 0, &node));
    const t = findType(s, type_cid) orelse return error.NotFound;
    const given = [_]abi_node_ids.c.ke_node_part{.{ .part = t.columns[0], .data = fields, .size = size }};
    return R.check(spawnNode(s, commands, type_cid, name, invalid, &given, given.len, &node));
}

/// Keeps a root until the systems module is created, its fields copied with the texts and names they hold.
fn keepRoot(s: *State, t: *Type, name: [*:0]const u8, fields: ?*const anyopaque, size: usize) R.Error!void {
    const owned = heap.gpa.dupeZ(u8, std.mem.span(name)) catch return error.OutOfMemory;
    errdefer heap.gpa.free(owned);
    var copy: ?[]align(16) u8 = null;
    errdefer if (copy) |bytes| heap.gpa.free(bytes);
    if (fields) |given| {
        const bytes = heap.gpa.alignedAlloc(u8, prototype_alignment, size) catch return error.OutOfMemory;
        copy = bytes;
        @memcpy(bytes, @as([*]const u8, @ptrCast(given))[0..size]);
        for ([_][]const u32{ t.text_offsets[0], t.name_offsets[0] }) |offsets| for (offsets) |offset| {
            const slot: *?[*:0]const u8 = @ptrCast(@alignCast(bytes.ptr + offset));
            const text = slot.* orelse continue;
            slot.* = internName(s, std.mem.span(text)) orelse return error.OutOfMemory;
        };
    }
    s.roots.append(heap.gpa, .{ .type_cid = t.tag.?, .name = owned, .fields = copy }) catch return error.OutOfMemory;
}

/// Slot `add_root`. Records the root at once when the systems module exists, and keeps it for the module otherwise.
fn vtAddRoot(self: ?*abi_node_types.c.ke_node_types, type_cid: Cid, name_in: ?[*:0]const u8, fields: ?*const anyopaque, size: usize) callconv(.c) abi_result.c.ke_result {
    const s = stateOf(self) orelse return R.code(error.InvalidArgument);
    const name = name_in orelse return R.code(error.InvalidArgument);
    if (s.loop.sequence.?(s.loop) != 0) {
        log.warn("node types: the root {s} is added after the first tick started", .{name});
        return R.code(error.NotSupported);
    }
    const t = findType(s, type_cid) orelse {
        log.warn("node types: the root {s} is of a type never registered ({d})", .{ name, type_cid });
        return R.code(error.NotFound);
    };
    const expected = if (fields == null) 0 else if (t.has_fields) t.sizes[0] else 0;
    if (size != expected or (fields != null and !t.has_fields)) {
        log.warn("node types: the root {s} gives {d} bytes of fields, not its type's", .{ name, size });
        return R.code(error.InvalidArgument);
    }
    const made = if (s.attached) recordRoot(s, type_cid, name, fields, size) else keepRoot(s, t, name, fields, size);
    made catch |err| return R.code(err);
    return R.ok;
}

const Hooks = struct {
    first: *abi_schedule.c.ke_schedule,
    first_set: abi_schedule.c.ke_schedule_set_id,
    fixed: *abi_schedule.c.ke_schedule,
    fixed_set: abi_schedule.c.ke_schedule_set_id,
    main: *abi_schedule.c.ke_schedule,
    main_set: abi_schedule.c.ke_schedule_set_id,
    post: *abi_schedule.c.ke_schedule,
    post_set: abi_schedule.c.ke_schedule_set_id,
};

/// Registers the reaping system, then the systems of every event and type registered so far, and records the roots kept; a
/// failure leaves none registered.
fn attachTo(s: *State, hooks: Hooks) R.Error!void {
    if (s.attached) return error.AlreadyExists;
    s.first = hooks.first;
    s.fixed = hooks.fixed;
    s.main = hooks.main;
    s.post = hooks.post;
    s.pre_update = .{hooks.first_set};
    s.fixed_update = .{hooks.fixed_set};
    s.update = .{hooks.main_set};
    s.post_update = .{hooks.post_set};
    var reap = std.mem.zeroes(abi_schedule.c.ke_schedule_system_desc);
    reap.name = "nodes.reap";
    reap.sets = &s.post_update;
    reap.set_count = 1;
    reap.user_data = s;
    reap.execute = reapLeaving;
    reap.queries = &s.reap_queries;
    reap.query_count = 1;
    reap.exclusive = true;
    try R.check(s.post.register_system.?(s.post, &reap, &s.reap));
    s.attached = true;
    errdefer detachFrom(s);
    for (s.events.items) |e| try registerClear(s, e);
    for ([_][]const *Type{ s.types.items, s.over_parts.items }) |owners| for (owners) |t| for (t.behaviours.items) |b| try registerBehaviour(s, b);
    while (s.roots.items.len > 0) {
        const root = s.roots.items[0];
        const bytes = root.fields orelse &.{};
        try recordRoot(s, root.type_cid, root.name.ptr, if (root.fields) |f| f.ptr else null, bytes.len);
        freeRoot(s.roots.orderedRemove(0));
    }
}

/// The owner's destroy: unregisters every system the node types registered; the types, the events
/// and the state stay with the node types.
fn moduleDestroy(ref: ?*anyopaque) callconv(.c) void {
    detachFrom(@ptrCast(@alignCast(ref orelse return)));
}

/// Factory of the module that registers the systems of node types this library created, in the set
/// of each hook. The module lives in the node types' state and must be destroyed before them; a
/// second one over the same node types while the first lives is not supported.
export fn ke_node_types_systems_create(
    types_in: ?*abi_node_types.c.ke_node_types,
    pre_update: ?*abi_schedule.c.ke_schedule,
    pre_update_set: abi_schedule.c.ke_schedule_set_id,
    fixed_update: ?*abi_schedule.c.ke_schedule,
    fixed_update_set: abi_schedule.c.ke_schedule_set_id,
    update: ?*abi_schedule.c.ke_schedule,
    update_set: abi_schedule.c.ke_schedule_set_id,
    post_update: ?*abi_schedule.c.ke_schedule,
    post_update_set: abi_schedule.c.ke_schedule_set_id,
    out_module: ?*abi_part.c.ke_owner,
) callconv(.c) abi_result.c.ke_result {
    const out = out_module orelse return R.code(error.InvalidArgument);
    out.* = std.mem.zeroes(abi_part.c.ke_owner);
    const types = types_in orelse return R.code(error.InvalidArgument);
    if (types.register_type != &vtRegisterType) {
        log.warn("node types module: the node types were not created by this library", .{});
        return R.code(error.InvalidArgument);
    }
    const s = stateOf(types) orelse return R.code(error.InvalidArgument);
    attachTo(s, .{
        .first = pre_update orelse return R.code(error.InvalidArgument),
        .first_set = pre_update_set,
        .fixed = fixed_update orelse return R.code(error.InvalidArgument),
        .fixed_set = fixed_update_set,
        .main = update orelse return R.code(error.InvalidArgument),
        .main_set = update_set,
        .post = post_update orelse return R.code(error.InvalidArgument),
        .post_set = post_update_set,
    }) catch |err| {
        log.warn("creating the node types systems failed: {t}", .{err});
        return R.code(err);
    };
    out.* = .{ .ref = s, .destroy = moduleDestroy };
    return R.ok;
}

fn create(loop: *abi_scheduler.c.ke_scheduler, ecs: *abi_ecs.c.ke_ecs, tree: *abi_scene_tree.c.ke_scene_tree, jobs: *abi_job.c.ke_job_system, actions: ?*abi_input_actions.c.ke_input_actions, action_states: ?*abi_input_action_states.c.ke_input_action_states) R.Error!abi_node_types.c.ke_node_types_handle {
    var name_component: Cid = 0;
    try R.check(ecs.component_register.?(ecs, &abi_framework_components.c.ke_node_name_desc, &name_component));
    var status_cid: Cid = 0;
    var status_meta = std.mem.zeroes(abi_ecs_components.c.ke_component_meta);
    if (ecs.component_lookup.?(ecs, status_name, &status_meta)) {
        status_cid = status_meta.cid;
    } else {
        const params: abi_ecs_components.c.ke_component_desc = .{ .name = status_name, .size = @sizeOf(NodeStatus), .alignment = @alignOf(NodeStatus) };
        try R.check(ecs.component_register.?(ecs, &params, &status_cid));
    }
    var target_cid: Cid = 0;
    try R.check(ecs.component_register.?(ecs, &abi_framework_components.c.ke_event_target_desc, &target_cid));
    var stamp_cid: Cid = 0;
    var stamp_meta = std.mem.zeroes(abi_ecs_components.c.ke_component_meta);
    if (ecs.component_lookup.?(ecs, stamp_name, &stamp_meta)) {
        stamp_cid = stamp_meta.cid;
    } else {
        const params: abi_ecs_components.c.ke_component_desc = .{ .name = stamp_name, .size = @sizeOf(EventStamp), .alignment = @alignOf(EventStamp) };
        try R.check(ecs.component_register.?(ecs, &params, &stamp_cid));
    }

    const s = heap.gpa.create(State) catch return error.OutOfMemory;
    s.* = .{
        .api = .{ .register_type = &vtRegisterType, .register_behaviour = &vtRegisterBehaviour, .register_event = &vtRegisterEvent, .find_type = &vtFindType, .find_part = &vtFindPart, .add_root = &vtAddRoot },
        .nodes = .{ .commands = &vtCommands, .spawn = &vtSpawn, .carries = &vtCarries, .initial = &vtInitial, .raise = &vtRaise, .handles = &vtHandles, .set_text = &vtSetText, .name = &vtName },
        .loop = loop,
        .ecs = ecs,
        .tree = tree,
        .jobs = jobs,
        .actions = actions,
        .action_states = action_states,
        .status_cid = status_cid,
        .stamp_cid = stamp_cid,
        .target_cid = target_cid,
        .name_cid = name_component,
    };
    s.api.handle = s;
    s.nodes.handle = s;
    errdefer vtDestroy(&s.api);
    s.reap_terms = .{.{ .component = status_cid, .access = abi_ecs.c.KE_ECS_ACCESS_WRITE }};
    s.reap_queries = .{.{ .terms = &s.reap_terms, .term_count = 1 }};
    var base = std.mem.zeroes(abi_node_types.c.ke_node_type_desc);
    base.name = base_type_name;
    _ = try registerType(s, &base);
    return .{ .ref = &s.api, .destroy = vtDestroy };
}

/// Factory. A null scheduler, ecs, scene tree, job system or out handle fails as an invalid argument; a refused
/// registration fails with the ecs's code. Each leaves the handle zeroed.
export fn ke_node_types_create(
    loop_in: ?*abi_scheduler.c.ke_scheduler,
    ecs_in: ?*abi_ecs.c.ke_ecs,
    tree_in: ?*abi_scene_tree.c.ke_scene_tree,
    jobs_in: ?*abi_job.c.ke_job_system,
    actions: ?*abi_input_actions.c.ke_input_actions,
    action_states: ?*abi_input_action_states.c.ke_input_action_states,
    out_types: ?*abi_node_types.c.ke_node_types_handle,
) callconv(.c) abi_result.c.ke_result {
    const out = out_types orelse return R.code(error.InvalidArgument);
    out.* = std.mem.zeroes(abi_node_types.c.ke_node_types_handle);
    const loop = loop_in orelse return R.code(error.InvalidArgument);
    const ecs = ecs_in orelse return R.code(error.InvalidArgument);
    const tree = tree_in orelse return R.code(error.InvalidArgument);
    const jobs = jobs_in orelse return R.code(error.InvalidArgument);
    out.* = create(loop, ecs, tree, jobs, actions, action_states) catch |err| return R.code(err);
    return R.ok;
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_node_types_create, .{ .name = "node_types", .slots = &.{ "scheduler", "ecs", "scene_tree", "job_system", "input_actions", "input_action_states" }, .optional = &.{ "input_actions", "input_action_states" }, .also = &.{"ke_nodes"}, .provided = provided }),
    part.of(ke_node_types_systems_create, .{ .name = "node_types_systems", .slots = &.{"types"}, .hooks = &.{
        "pre_update",
        "fixed_update",
        "update",
        "post_update",
    } }),
};

const testing = std.testing;
const zsub = @import("zsub");

const Paddle = extern struct { speed: f32, visits: u32 };
const Goal = extern struct { left: u8 };
const transform2d_cid: Cid = 50;
const name_cid: Cid = 40;

var label_text: [8]u8 = .{0} ** 8;

const test_sets = .{ .pre_update = 11, .update = 12, .fixed_update = 13, .post_update = 14 };

fn createAttached(f: *Fixture, actions: ?*abi_input_actions.c.ke_input_actions, states: ?*abi_input_action_states.c.ke_input_action_states, out: *abi_node_types.c.ke_node_types_handle) !void {
    try R.check(ke_node_types_create(f.loop.api(), f.ecs.api(), f.tree.api(), f.jobs.api(), actions, states, out));
    var module: abi_part.c.ke_owner = undefined;
    const rt = f.rt.api();
    try R.check(ke_node_types_systems_create(out.ref, rt, test_sets.pre_update, rt, test_sets.fixed_update, rt, test_sets.update, rt, test_sets.post_update, &module));
}

var registered: [8]abi_schedule.c.ke_schedule_system_desc = undefined;
var registered_count: usize = 0;
var reap_params: abi_schedule.c.ke_schedule_system_desc = undefined;

fn recordSystem(args: zsub.For(abi_schedule.c.ke_schedule).Args(.register_system)) abi_result.c.ke_result {
    registered[registered_count] = args[1].?.*;
    registered_count += 1;
    args[2].?.* = registered_count;
    return R.ok;
}

var next_cid: Cid = 100;

var tag_names: [16][32]u8 = undefined;
var tag_cids: [16]Cid = undefined;
var tag_count: usize = 0;

fn registerComponent(args: zsub.For(abi_ecs.c.ke_ecs).Args(.component_register)) abi_result.c.ke_result {
    const name = std.mem.span(args[1].?.name.?);
    if (std.mem.eql(u8, name, "transform2d")) {
        args[2].?.* = transform2d_cid;
        return R.ok;
    }
    args[2].?.* = next_cid;
    if (tag_count < tag_names.len and name.len < tag_names[0].len) {
        @memset(&tag_names[tag_count], 0);
        @memcpy(tag_names[tag_count][0..name.len], name);
        tag_cids[tag_count] = next_cid;
        tag_count += 1;
    }
    next_cid += 1;
    return R.ok;
}

var rows_in_use: ?*Rows = null;

fn metaOf(args: zsub.For(abi_ecs.c.ke_ecs).Args(.component_meta)) bool {
    const meta = args[2].?;
    meta.* = std.mem.zeroes(abi_ecs_components.c.ke_component_meta);
    meta.cid = args[1];
    meta.size = switch (args[1]) {
        transform2d_cid, label_cid => 8,
        else => return false,
    };
    return true;
}

fn partOfRows(args: zsub.For(abi_ecs.c.ke_ecs).Args(.component_get)) ?*anyopaque {
    if (args[2] == label_cid) return if (args[1] == label_node) &label_text else null;
    const r = rows_in_use orelse return null;
    if (args[2] != transform2d_cid) return null;
    for (r.entities, 0..) |e, i| if (e == args[1]) return &r.transforms[i];
    return null;
}

fn lookupComponent(args: zsub.For(abi_ecs.c.ke_ecs).Args(.component_lookup)) bool {
    const name = std.mem.span(args[1].?);
    const meta = args[2].?;
    meta.* = std.mem.zeroes(abi_ecs_components.c.ke_component_meta);
    if (std.mem.eql(u8, name, "name")) {
        meta.cid = name_cid;
    } else if (std.mem.eql(u8, name, "transform2d")) {
        meta.cid = transform2d_cid;
        meta.size = 8;
    } else {
        for (tag_names[0..tag_count], tag_cids[0..tag_count]) |*n, cid| {
            if (std.mem.eql(u8, std.mem.sliceTo(n, 0), name)) {
                meta.cid = cid;
                return true;
            }
        }
        return false;
    }
    return true;
}

fn neverPolled(_: ?*abi_completion.c.ke_completion, _: ?*abi_result.c.ke_result) callconv(.c) bool {
    return true;
}

fn alreadyDone(_: ?*abi_completion.c.ke_completion) callconv(.c) abi_result.c.ke_result {
    return R.ok;
}

fn countRelease(_: ?*abi_completion.c.ke_completion) callconv(.c) void {
    releases += 1;
}

var releases: u32 = 0;
var done_completion: abi_completion.c.ke_completion = .{ .handle = null, .poll = &neverPolled, .wait = &alreadyDone, .release = &countRelease };

fn inTwoRanges(args: zsub.For(abi_job.c.ke_job_system).Args(.parallel_for)) abi_result.c.ke_result {
    const half = args[5] / 2;
    _ = args[2].?(args[4], half, args[5], 1);
    _ = args[2].?(args[4], 0, half, 0);
    args[9].?.* = &done_completion;
    return R.ok;
}

const Fixture = struct {
    ecs: zsub.For(abi_ecs.c.ke_ecs) = undefined,
    rt: zsub.For(abi_schedule.c.ke_schedule) = undefined,
    loop: zsub.For(abi_scheduler.c.ke_scheduler) = undefined,
    tree: zsub.For(abi_scene_tree.c.ke_scene_tree) = undefined,
    jobs: zsub.For(abi_job.c.ke_job_system) = undefined,
    types: abi_node_types.c.ke_node_types_handle = undefined,

    fn init(f: *Fixture) !void {
        registered_count = 0;
        tag_count = 0;
        try f.ecs.init();
        try f.rt.init();
        try f.loop.init();
        try f.tree.init();
        try f.jobs.init();
        _ = f.jobs.when(.parallel_for).does(inTwoRanges);
        _ = f.ecs.when(.component_lookup).does(lookupComponent);
        _ = f.ecs.when(.component_register).does(registerComponent);
        _ = f.ecs.when(.component_meta).does(metaOf);
        _ = f.ecs.when(.component_get).does(partOfRows);
        _ = f.rt.when(.register_system).does(recordSystem);
        _ = f.loop.when(.sequence).returns(@as(u64, 10));
        try createAttached(f, null, null, &f.types);
        reap_params = registered[0];
        registered_count = 0;
    }

    fn nodes(f: *Fixture) *abi_nodes.c.ke_nodes {
        return @ptrCast(@alignCast(provided(f.types.ref, 1).?));
    }

    fn deinit(f: *Fixture) void {
        f.types.destroy.?(f.types.ref);
        f.jobs.deinit();
        f.tree.deinit();
        f.loop.deinit();
        f.rt.deinit();
        f.ecs.deinit();
    }
};

const transform2d_desc: abi_ecs_components.c.ke_component_desc = .{ .name = "transform2d", .size = 8, .alignment = 4 };
const with_transform = [_]abi_node_types.c.ke_node_with{ .{ .component = &transform2d_desc, .initial = null }, .{ .component = null, .initial = null } };

fn paddleDesc() abi_node_types.c.ke_node_type_desc {
    var d = std.mem.zeroes(abi_node_types.c.ke_node_type_desc);
    d.name = "paddle";
    d.fields_size = @sizeOf(Paddle);
    d.fields_alignment = @alignOf(Paddle);
    d.with = &with_transform[0];
    return d;
}

const Rows = struct {
    entities: [3]Entity = .{ 7, 8, 9 },
    paddles: [3]Paddle = .{ .{ .speed = 1, .visits = 0 }, .{ .speed = 2, .visits = 0 }, .{ .speed = 3, .visits = 0 } },
    transforms: [3][2]f32 = .{ .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } },
    status: [3]NodeStatus = .{ .{ .readied = 0 }, .{ .readied = 1 }, .{ .readied = 0 } },
    goals: [2]Goal = .{ .{ .left = 1 }, .{ .left = 0 } },
    goal_entities: [2]Entity = .{ 20, 21 },
    columns: [4]?*anyopaque = undefined,
    goal_targets: [2]abi_framework_components.c.ke_event_target = .{ .{ .node = invalid }, .{ .node = invalid } },
    goal_stamps: [2]EventStamp = .{ .{ .sequence = 4 }, .{ .sequence = 4 } },
    goal_columns: [3]?*anyopaque = undefined,
    segs: [2]abi_ecs.c.ke_ecs_segment = undefined,
    goal_segs: [1]abi_ecs.c.ke_ecs_segment = undefined,
    sys: abi_schedule.c.ke_schedule_ctx = undefined,
    with_events: bool = false,
    commands: ?*abi_ecs.c.ke_ecs_commands = null,

    fn build(r: *Rows) void {
        rows_in_use = r;
        r.columns = .{ null, &r.paddles, &r.transforms, &r.status };
        r.goal_columns = .{ &r.goals, &r.goal_targets, &r.goal_stamps };
        r.segs = .{
            .{ .entities = &r.entities, .count = 2, .columns = &r.columns, .column_count = 4 },
            .{ .entities = r.entities[2..].ptr, .count = 1, .columns = undefined, .column_count = 4 },
        };
        r.goal_segs = .{.{ .entities = &r.goal_entities, .count = 2, .columns = &r.goal_columns, .column_count = 3 }};
        r.sys = .{ .handle = r, .commands = &queueOf, .view = &view };
    }

    var second_columns: [4]?*anyopaque = undefined;

    fn queueOf(sys: ?*abi_schedule.c.ke_schedule_ctx) callconv(.c) ?*abi_ecs.c.ke_ecs_commands {
        const r: *Rows = @ptrCast(@alignCast(sys.?.handle));
        return r.commands;
    }

    fn view(sys: ?*abi_schedule.c.ke_schedule_ctx, query: u32, out_count: ?*usize) callconv(.c) ?[*]const abi_ecs.c.ke_ecs_segment {
        const r: *Rows = @ptrCast(@alignCast(sys.?.handle));
        second_columns = .{ null, @ptrCast(&r.paddles[2]), @ptrCast(&r.transforms[2]), @ptrCast(&r.status[2]) };
        r.segs[1].columns = &second_columns;
        if (r.with_events and query == 0) {
            out_count.?.* = 1;
            return &r.goal_segs;
        }
        out_count.?.* = 2;
        return &r.segs;
    }
};

fn runSystem(params: abi_schedule.c.ke_schedule_system_desc, rows: *Rows) !void {
    try R.check(params.execute.?(&rows.sys, params.user_data, 0.5));
}

fn visit(ctx: ?*abi_node_types.c.ke_node_ctx, dt: f32) abi_result.c.ke_result {
    var cursor: abi_node_types.c.ke_node_cursor = undefined;
    KE_FOR_EACH_NODE: while (ctx.?.next.?(ctx, &cursor)) {
        const p: *Paddle = @ptrCast(@alignCast(cursor.fields.?));
        const t: *[2]f32 = @ptrCast(@alignCast(ctx.?.part.?(ctx, cursor.self, transform2d_cid, 8).?));
        p.visits += 1;
        t[1] = p.speed * dt;
        continue :KE_FOR_EACH_NODE;
    }
    return R.ok;
}

fn countVisits(ctx: ?*abi_node_types.c.ke_node_ctx, _: ?*anyopaque, dt: f32) callconv(.c) abi_result.c.ke_result {
    return visit(ctx, dt);
}

fn countVisitsReady(ctx: ?*abi_node_types.c.ke_node_ctx, _: ?*anyopaque) callconv(.c) abi_result.c.ke_result {
    return visit(ctx, 0.5);
}

test "registering a node type registers one exclusive system per behaviour in its phase" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var d = paddleDesc();
    d.ready = countVisitsReady;
    d.update = countVisits;
    d.fixed_update = countVisits;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    try testing.expect(cid != 0);
    try testing.expectEqual(@as(usize, 3), registered_count);
    try testing.expectEqual(test_sets.pre_update, registered[0].sets.?[0]);
    try testing.expectEqual(test_sets.update, registered[1].sets.?[0]);
    try testing.expectEqual(test_sets.fixed_update, registered[2].sets.?[0]);
    for (registered[0..3]) |p| try testing.expect(p.exclusive);
}

test "a type registered before the systems module gets its systems when the module is created, and destroying the module removes them while the type stays" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var detached: abi_node_types.c.ke_node_types_handle = undefined;
    try R.check(ke_node_types_create(f.loop.api(), f.ecs.api(), f.tree.api(), f.jobs.api(), null, null, &detached));
    defer detached.destroy.?(detached.ref);
    var d = paddleDesc();
    d.update = countVisits;
    var cid: Cid = 0;
    try R.check(detached.ref.?.register_type.?(detached.ref, &d, &cid));
    try testing.expectEqual(@as(usize, 0), registered_count);
    var module: abi_part.c.ke_owner = undefined;
    const rt = f.rt.api();
    try R.check(ke_node_types_systems_create(detached.ref, rt, 0, rt, 0, rt, test_sets.update, rt, 0, &module));
    try testing.expectEqual(@as(usize, 2), registered_count);
    try testing.expectEqual(test_sets.update, registered[1].sets.?[0]);
    module.destroy.?(module.ref);
    try f.rt.received(.unregister_system).times(2);
    var found: Cid = 0;
    try R.check(detached.ref.?.find_type.?(detached.ref, "paddle", &found));
}

test "the systems module refuses node types this library did not create" {
    var foreign = std.mem.zeroes(abi_node_types.c.ke_node_types);
    var module: abi_part.c.ke_owner = undefined;
    var rt: zsub.For(abi_schedule.c.ke_schedule) = undefined;
    try rt.init();
    defer rt.deinit();
    try testing.expectEqual(R.code(error.InvalidArgument), ke_node_types_systems_create(&foreign, rt.api(), 0, rt.api(), 0, rt.api(), 0, rt.api(), 0, &module));
    try testing.expect(module.ref == null);
}

test "an update behaviour visits every node of its type with its fields and its with components" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var d = paddleDesc();
    d.update = countVisits;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var rows: Rows = .{};
    rows.build();
    try runSystem(registered[0], &rows);
    for (rows.paddles, rows.transforms) |p, t| {
        try testing.expectEqual(@as(u32, 1), p.visits);
        try testing.expectEqual(p.speed * 0.5, t[1]);
    }
}

const label_cid: Cid = 60;
const label_node: Entity = 30;

fn labelOf(args: zsub.For(abi_ecs.c.ke_ecs).Args(.component_get)) ?*anyopaque {
    return if (args[1] == label_node and args[2] == label_cid) &label_text else null;
}

fn writeLabel(ctx: ?*abi_node_types.c.ke_node_ctx, _: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    var cursor: abi_node_types.c.ke_node_cursor = undefined;
    while (ctx.?.next.?(ctx, &cursor)) {
        const text: *[8]u8 = @ptrCast(ctx.?.part.?(ctx, label_node, label_cid, 8) orelse return R.code(error.NotFound));
        text[0] += 1;
        if (ctx.?.part.?(ctx, cursor.self, label_cid, 8) != null) return R.code(error.InvalidArgument);
    }
    return R.ok;
}

var launch_ref = std.mem.zeroes(abi_node_types.c.ke_action_ref);
var launch_presses: u32 = 0;

fn actionIdOf(args: zsub.For(abi_input_actions.c.ke_input_actions).Args(.get_action_id)) i32 {
    return if (std.mem.eql(u8, std.mem.span(args[1].?), "Launch")) 0 else -1;
}

fn readLaunch(ctx: ?*abi_node_types.c.ke_node_ctx, _: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    var cursor: abi_node_types.c.ke_node_cursor = undefined;
    while (ctx.?.next.?(ctx, &cursor)) {
        if (ctx.?.pressed.?(ctx, &launch_ref)) launch_presses += 1;
    }
    return R.ok;
}

test "an action reference is looked up by name on its first read, action 0 among them, and kept" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var actions: zsub.For(abi_input_actions.c.ke_input_actions) = undefined;
    try actions.init();
    defer actions.deinit();
    _ = actions.when(.get_action_id).does(actionIdOf);
    var states: zsub.For(abi_input_action_states.c.ke_input_action_states) = undefined;
    try states.init();
    defer states.deinit();
    _ = states.when(.was_action_pressed).returns(true);
    var with_actions: abi_node_types.c.ke_node_types_handle = undefined;
    registered_count = 0;
    try createAttached(&f, actions.api(), states.api(), &with_actions);
    defer with_actions.destroy.?(with_actions.ref);
    var d = paddleDesc();
    d.update = readLaunch;
    var cid: Cid = 0;
    try R.check(with_actions.ref.?.register_type.?(with_actions.ref, &d, &cid));
    launch_ref = std.mem.zeroes(abi_node_types.c.ke_action_ref);
    launch_ref.name = "Launch";
    launch_presses = 0;
    var rows: Rows = .{};
    rows.build();
    try runSystem(registered[registered_count - 1], &rows);
    try testing.expectEqual(@as(u32, 3), launch_presses);
    try actions.received(.get_action_id).times(1);
}

test "a node leaving the tree is skipped by update and visited once by exit" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var d = paddleDesc();
    d.update = countVisits;
    d.exit = countVisitsReady;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var rows: Rows = .{};
    rows.build();
    rows.status[1].exiting = 1;
    try runSystem(registered[0], &rows);
    try testing.expectEqual(@as(u32, 1), rows.paddles[0].visits);
    try testing.expectEqual(@as(u32, 0), rows.paddles[1].visits);
    try testing.expectEqual(test_sets.pre_update, registered[1].sets.?[0]);
    try runSystem(registered[1], &rows);
    try runSystem(registered[1], &rows);
    try testing.expectEqual(@as(u32, 1), rows.paddles[1].visits);
    try testing.expectEqual(@as(u8, 1), rows.status[1].exited);
}

var leaving_status = [_]NodeStatus{.{ .readied = 1, .exiting = 1, .has_exit = 1 }};
var leaving_entities = [_]Entity{12};
var leaving_columns: [1]?*anyopaque = undefined;
var leaving_segs: [1]abi_ecs.c.ke_ecs_segment = undefined;

fn leavingView(_: ?*abi_schedule.c.ke_schedule_ctx, _: u32, out_count: ?*usize) callconv(.c) ?[*]const abi_ecs.c.ke_ecs_segment {
    leaving_columns = .{&leaving_status};
    leaving_segs = .{.{ .entities = &leaving_entities, .count = 1, .columns = &leaving_columns, .column_count = 1 }};
    out_count.?.* = 1;
    return &leaving_segs;
}

fn leavingStatusOf(args: zsub.For(abi_ecs.c.ke_ecs).Args(.component_get)) ?*anyopaque {
    return if (args[1] == 12) &leaving_status[0] else null;
}

fn noCommands(_: ?*abi_schedule.c.ke_schedule_ctx) callconv(.c) ?*abi_ecs.c.ke_ecs_commands {
    return null;
}

test "the reap removes a node leaving the tree only once its exit ran" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    _ = f.ecs.when(.component_get).does(leavingStatusOf);
    _ = f.tree.when(.parent).returns(invalid);
    _ = f.tree.when(.first_child).returns(invalid);
    _ = f.tree.when(.destroy_node_deferred).returns(R.ok);
    var sys: abi_schedule.c.ke_schedule_ctx = .{ .commands = &noCommands, .view = &leavingView };
    leaving_status[0].exited = 0;
    try R.check(reap_params.execute.?(&sys, reap_params.user_data, 0));
    try f.tree.received(.destroy_node_deferred).times(0);
    leaving_status[0].exited = 1;
    try R.check(reap_params.execute.?(&sys, reap_params.user_data, 0));
    try f.tree.received(.destroy_node_deferred).times(1);
}

fn askExit(ctx: ?*abi_node_types.c.ke_node_ctx, _: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    ctx.?.exit.?(ctx);
    return R.ok;
}

test "exit forwards the request to the scheduler" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var d = paddleDesc();
    d.update = askExit;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var rows: Rows = .{};
    rows.build();
    try runSystem(registered[0], &rows);
    try f.loop.received(.request_exit).times(1);
}

test "component reaches another node's component and is null for one the node does not carry" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    _ = f.ecs.when(.component_get).does(labelOf);
    var d = paddleDesc();
    d.update = writeLabel;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var rows: Rows = .{};
    rows.build();
    label_text[0] = 0;
    try runSystem(registered[0], &rows);
    try testing.expectEqual(@as(u8, 3), label_text[0]);
}

test "ready visits only the nodes not yet readied and marks them" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var d = paddleDesc();
    d.ready = countVisitsReady;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var rows: Rows = .{};
    rows.build();
    try runSystem(registered[0], &rows);
    try runSystem(registered[0], &rows);
    try testing.expectEqual(@as(u32, 1), rows.paddles[0].visits);
    try testing.expectEqual(@as(u32, 0), rows.paddles[1].visits);
    try testing.expectEqual(@as(u32, 1), rows.paddles[2].visits);
    for (rows.status) |st| try testing.expectEqual(@as(u8, 1), st.readied);
}

var lefts: u32 = 0;
var pairs: u32 = 0;

fn countGoals(ctx: ?*abi_node_types.c.ke_node_ctx, _: ?*anyopaque) callconv(.c) abi_result.c.ke_result {
    var cursor: abi_node_types.c.ke_node_cursor = undefined;
    while (ctx.?.next.?(ctx, &cursor)) {
        const g: *const Goal = @ptrCast(cursor.event.?);
        if (cursor.event_type == 0) return R.code(error.General);
        pairs += 1;
        lefts += g.left;
    }
    return R.ok;
}

test "an on handler visits each pair of a node and an event raised this tick" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const goal: abi_node_types.c.ke_event_desc = .{ .name = "pong.goal", .size = @sizeOf(Goal), .alignment = 1, .form = abi_node_types.c.KE_EVENT_BROADCAST };
    var goal_cid: Cid = 0;
    try R.check(f.types.ref.?.register_event.?(f.types.ref, &goal, &goal_cid));
    const handlers = [_]abi_node_types.c.ke_node_handler{ .{ .event = "pong.goal", .on = countGoals, .size = @sizeOf(Goal) }, .{ .event = null, .on = null, .size = 0 } };
    var d = paddleDesc();
    d.handlers = &handlers[0];
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    try testing.expectEqual(test_sets.pre_update, registered[0].sets.?[0]);
    try testing.expectEqual(test_sets.post_update, registered[1].sets.?[0]);
    var rows: Rows = .{ .with_events = true };
    rows.build();
    pairs = 0;
    lefts = 0;
    try runSystem(registered[1], &rows);
    try testing.expectEqual(@as(u32, 6), pairs);
    try testing.expectEqual(@as(u32, 3), lefts);
}

test "an event raised by the run executing is read by no handler, and by every handler in the next run" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const goal: abi_node_types.c.ke_event_desc = .{ .name = "pong.goal", .size = @sizeOf(Goal), .alignment = 1, .form = abi_node_types.c.KE_EVENT_BROADCAST };
    var goal_cid: Cid = 0;
    try R.check(f.types.ref.?.register_event.?(f.types.ref, &goal, &goal_cid));
    const handlers = [_]abi_node_types.c.ke_node_handler{ .{ .event = "pong.goal", .on = countGoals, .size = @sizeOf(Goal) }, .{ .event = null, .on = null, .size = 0 } };
    var d = paddleDesc();
    d.handlers = &handlers[0];
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var rows: Rows = .{ .with_events = true };
    rows.goal_stamps = .{ .{ .sequence = 10 }, .{ .sequence = 10 } };
    rows.build();
    pairs = 0;
    try runSystem(registered[1], &rows);
    try testing.expectEqual(@as(u32, 0), pairs);
    rows.goal_stamps = .{ .{ .sequence = 9 }, .{ .sequence = 10 } };
    try runSystem(registered[1], &rows);
    try testing.expectEqual(@as(u32, 3), pairs);
}

var chained_to: Cid = 0;

fn answerWithChained(ctx: ?*abi_node_types.c.ke_node_ctx, _: ?*anyopaque) callconv(.c) abi_result.c.ke_result {
    var cursor: abi_node_types.c.ke_node_cursor = undefined;
    while (ctx.?.next.?(ctx, &cursor)) {
        const reply: Goal = .{ .left = 1 };
        const rc = ctx.?.raise.?(ctx, chained_to, &reply, @sizeOf(Goal));
        if (rc != R.ok) return rc;
    }
    return R.ok;
}

test "an event raised by an on handler reaches a second on handler that has no order with the first" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const first: abi_node_types.c.ke_event_desc = .{ .name = "pong.goal", .size = @sizeOf(Goal), .alignment = 1, .form = abi_node_types.c.KE_EVENT_BROADCAST };
    const second: abi_node_types.c.ke_event_desc = .{ .name = "pong.reply", .size = @sizeOf(Goal), .alignment = 1, .form = abi_node_types.c.KE_EVENT_BROADCAST };
    var goal_cid: Cid = 0;
    try R.check(f.types.ref.?.register_event.?(f.types.ref, &first, &goal_cid));
    try R.check(f.types.ref.?.register_event.?(f.types.ref, &second, &chained_to));

    const goal_handlers = [_]abi_node_types.c.ke_node_handler{ .{ .event = "pong.goal", .on = answerWithChained, .size = @sizeOf(Goal) }, .{ .event = null, .on = null, .size = 0 } };
    var answering = paddleDesc();
    answering.name = "answering";
    answering.handlers = &goal_handlers[0];
    var answering_cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &answering, &answering_cid));
    const answering_system = registered[2];

    const reply_handlers = [_]abi_node_types.c.ke_node_handler{ .{ .event = "pong.reply", .on = countGoals, .size = @sizeOf(Goal) }, .{ .event = null, .on = null, .size = 0 } };
    var counting = paddleDesc();
    counting.name = "counting";
    counting.handlers = &reply_handlers[0];
    var counting_cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &counting, &counting_cid));
    const counting_system = registered[3];

    var commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined;
    try commands.init();
    defer commands.deinit();
    _ = commands.when(.spawn).writes(1, 31);
    var rows: Rows = .{ .with_events = true };
    rows.goal_stamps = .{ .{ .sequence = 9 }, .{ .sequence = 9 } };
    rows.commands = commands.api();
    rows.build();
    try runSystem(answering_system, &rows);
    try commands.received(.attach).where(zsub.argIs(1, @as(Entity, 31))).times(6 * 3);

    pairs = 0;
    rows.goal_stamps = .{ .{ .sequence = 10 }, .{ .sequence = 10 } };
    try runSystem(counting_system, &rows);
    try testing.expectEqual(@as(u32, 0), pairs);
    _ = f.loop.when(.sequence).returns(@as(u64, 11));
    try runSystem(counting_system, &rows);
    try testing.expectEqual(@as(u32, 6), pairs);
}

test "an event whose form is neither addressed nor broadcast is refused" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const goal: abi_node_types.c.ke_event_desc = .{ .name = "pong.goal", .size = @sizeOf(Goal), .alignment = 1, .form = abi_node_types.c.KE_EVENT_BROADCAST + 1 };
    var goal_cid: Cid = 0;
    try testing.expectError(error.InvalidArgument, R.check(f.types.ref.?.register_event.?(f.types.ref, &goal, &goal_cid)));
}

fn raiseGoal(ctx: ?*abi_node_types.c.ke_node_ctx, user: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    const cid: *const Cid = @ptrCast(@alignCast(user.?));
    const g: Goal = .{ .left = 1 };
    if (ctx.?.raise.?(ctx, cid.*, &g, @sizeOf(Goal) + 1) != abi_result.c.KE_RESULT_INVALID_ARGUMENT) return R.code(error.General);
    return ctx.?.raise.?(ctx, cid.*, &g, @sizeOf(Goal));
}

test "an event addressed to a node is delivered to that node alone" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const goal: abi_node_types.c.ke_event_desc = .{ .name = "pong.goal", .size = @sizeOf(Goal), .alignment = 1, .form = abi_node_types.c.KE_EVENT_BROADCAST };
    var goal_cid: Cid = 0;
    try R.check(f.types.ref.?.register_event.?(f.types.ref, &goal, &goal_cid));
    const handlers = [_]abi_node_types.c.ke_node_handler{ .{ .event = "pong.goal", .on = countGoals, .size = @sizeOf(Goal) }, .{ .event = null, .on = null, .size = 0 } };
    var d = paddleDesc();
    d.handlers = &handlers[0];
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var rows: Rows = .{ .with_events = true };
    rows.goal_targets[0].node = 8;
    rows.build();
    pairs = 0;
    lefts = 0;
    try runSystem(registered[1], &rows);
    try testing.expectEqual(@as(u32, 4), pairs);
    try testing.expectEqual(@as(u32, 1), lefts);
}

test "raise_to records the addressee beside the event" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const goal: abi_node_types.c.ke_event_desc = .{ .name = "pong.goal", .size = @sizeOf(Goal), .alignment = 1, .form = abi_node_types.c.KE_EVENT_ADDRESSED };
    var goal_cid: Cid = 0;
    try R.check(f.types.ref.?.register_event.?(f.types.ref, &goal, &goal_cid));
    var commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined;
    try commands.init();
    defer commands.deinit();
    _ = commands.when(.spawn).writes(1, 31);
    const one: Goal = .{ .left = 1 };
    try R.check(f.nodes().raise.?(f.nodes(), commands.api(), goal_cid, 8, &one, @sizeOf(Goal)));
    try commands.received(.attach).where(zsub.argIs(1, @as(Entity, 31))).times(3);
    try testing.expectEqual(R.code(error.InvalidArgument), f.nodes().raise.?(f.nodes(), null, goal_cid, 8, &one, @sizeOf(Goal)));
}

test "raise records an entity carrying the event and refuses a size that is not the event's" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const goal: abi_node_types.c.ke_event_desc = .{ .name = "pong.goal", .size = @sizeOf(Goal), .alignment = 1, .form = abi_node_types.c.KE_EVENT_BROADCAST };
    var goal_cid: Cid = 0;
    try R.check(f.types.ref.?.register_event.?(f.types.ref, &goal, &goal_cid));
    var d = paddleDesc();
    d.update = raiseGoal;
    d.user_data = &goal_cid;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined;
    try commands.init();
    defer commands.deinit();
    _ = commands.when(.spawn).writes(1, 30);
    var rows: Rows = .{};
    rows.build();
    rows.commands = commands.api();
    try runSystem(registered[1], &rows);
    try commands.received(.spawn).times(1);
    try commands.received(.attach).where(zsub.argIs(1, @as(Entity, 30))).times(3);
    try f.loop.received(.sequence).times(1);
}

fn completedBelowFive(args: zsub.For(abi_scheduler.c.ke_scheduler).Args(.completed_since)) bool {
    return args[2] < 5;
}

const EventRows = struct {
    entities: [2]Entity = .{ 40, 41 },
    goals: [2]Goal = .{ .{ .left = 1 }, .{ .left = 0 } },
    stamps: [2]EventStamp = .{ .{ .sequence = 3 }, .{ .sequence = 6 } },
    columns: [2]?*anyopaque = undefined,
    segs: [1]abi_ecs.c.ke_ecs_segment = undefined,
    sys: abi_schedule.c.ke_schedule_ctx = undefined,
    commands: ?*abi_ecs.c.ke_ecs_commands = null,

    fn queueOf(sys: ?*abi_schedule.c.ke_schedule_ctx) callconv(.c) ?*abi_ecs.c.ke_ecs_commands {
        const r: *EventRows = @ptrCast(@alignCast(sys.?.handle));
        return r.commands;
    }

    fn build(r: *EventRows) void {
        r.columns = .{ &r.goals, &r.stamps };
        r.segs = .{.{ .entities = &r.entities, .count = 2, .columns = &r.columns, .column_count = 2 }};
        r.sys = .{ .handle = r, .commands = &queueOf, .view = &view };
    }

    fn view(sys: ?*abi_schedule.c.ke_schedule_ctx, _: u32, out_count: ?*usize) callconv(.c) ?[*]const abi_ecs.c.ke_ecs_segment {
        const r: *EventRows = @ptrCast(@alignCast(sys.?.handle));
        out_count.?.* = 1;
        return &r.segs;
    }
};

test "clearing despawns only the events every reading schedule has seen" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    _ = f.loop.when(.completed_since).does(&completedBelowFive);
    _ = f.rt.when(.reads).returns(true);
    const goal: abi_node_types.c.ke_event_desc = .{ .name = "pong.goal", .size = @sizeOf(Goal), .alignment = 1, .form = abi_node_types.c.KE_EVENT_BROADCAST };
    var goal_cid: Cid = 0;
    try R.check(f.types.ref.?.register_event.?(f.types.ref, &goal, &goal_cid));
    const clear = registered[0];
    try testing.expectEqual(2, clear.queries.?[0].term_count);
    var commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined;
    try commands.init();
    defer commands.deinit();
    var rows: EventRows = .{};
    rows.build();
    rows.commands = commands.api();
    try R.check(clear.execute.?(&rows.sys, clear.user_data, 0));
    try commands.received(.despawn).times(1);
    try commands.received(.despawn).where(zsub.argIs(1, @as(Entity, 40))).times(1);
}

fn spawnPaddle(ctx: ?*abi_node_types.c.ke_node_ctx, user: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    const cid: *const Cid = @ptrCast(@alignCast(user.?));
    var node: Entity = invalid;
    return ctx.?.spawn.?(ctx, cid.*, "Paddle", invalid, null, 0, &node);
}

fn parentOf(args: zsub.For(abi_scene_tree.c.ke_scene_tree).Args(.parent)) Entity {
    return switch (args[1]) {
        7 => 31,
        31 => 40,
        else => invalid,
    };
}

test "spawn records a node through the scene tree with each component of its type and its status" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var cid: Cid = 0;
    var d = paddleDesc();
    d.update = spawnPaddle;
    d.user_data = &cid;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    _ = f.tree.when(.create_node_deferred).writes(4, 31);
    var commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined;
    try commands.init();
    defer commands.deinit();
    var rows: Rows = .{};
    rows.build();
    rows.commands = commands.api();
    try runSystem(registered[0], &rows);
    try f.tree.received(.create_node_deferred).times(1);
    try commands.received(.attach).where(zsub.argIs(1, @as(Entity, 31))).times(4);
}

test "spawn outside a behaviour records into the given commands and refuses a type never registered" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var cid: Cid = 0;
    const d = paddleDesc();
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    _ = f.tree.when(.create_node_deferred).writes(4, 32);
    var commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined;
    try commands.init();
    defer commands.deinit();
    var node: Entity = invalid;
    try R.check(f.nodes().spawn.?(f.nodes(), commands.api(), cid, "Paddle", invalid, null, 0, &node));
    try testing.expectEqual(@as(Entity, 32), node);
    try commands.received(.attach).where(zsub.argIs(1, @as(Entity, 32))).times(4);
    try testing.expectEqual(R.code(error.NotFound), f.nodes().spawn.?(f.nodes(), commands.api(), cid + 99, "X", invalid, null, 0, &node));
}

fn countBare(ctx: ?*abi_node_types.c.ke_node_ctx, user: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    const seen: *u32 = @ptrCast(@alignCast(user.?));
    var cursor: abi_node_types.c.ke_node_cursor = undefined;
    while (ctx.?.next.?(ctx, &cursor)) {
        if (cursor.fields != null or ctx.?.part.?(ctx, cursor.self, transform2d_cid, 8) == null) return R.code(error.InvalidArgument);
        seen.* += 1;
    }
    return R.ok;
}

test "a node type without fields carries its tag and its with components, and fields are null" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var seen: u32 = 0;
    var d = paddleDesc();
    d.fields_size = 0;
    d.update = countBare;
    d.user_data = &seen;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    try testing.expectEqual(@as(u32, 3), registered[0].queries.?[0].term_count);
    var rows: Rows = .{};
    rows.build();
    rows.columns = .{ null, &rows.transforms, null, null };
    try R.check(registered[0].execute.?(&rows.sys, registered[0].user_data, 0.5));
    try testing.expect(seen > 0);
}

test "carries answers for the fields and the with components of a registered type only" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var cid: Cid = 0;
    const d = paddleDesc();
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    try testing.expect(f.nodes().carries.?(f.nodes(), cid, transform2d_cid));
    try testing.expect(!f.nodes().carries.?(f.nodes(), cid, name_cid));
    try testing.expect(!f.nodes().carries.?(f.nodes(), cid + 99, transform2d_cid));
}

test "find_type answers the id of a type by its registered name, the base type among them" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var d = paddleDesc();
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var found: Cid = 0;
    try R.check(f.types.ref.?.find_type.?(f.types.ref, "paddle", &found));
    try testing.expectEqual(cid, found);
    try R.check(f.types.ref.?.find_type.?(f.types.ref, "node", &found));
    try testing.expect(found != 0 and found != cid);
    try testing.expectError(error.NotFound, R.check(f.types.ref.?.find_type.?(f.types.ref, "transform2d", &found)));
    try testing.expectEqual(@as(Cid, 0), found);
}

test "find_part answers the id of a registered component and refuses an unknown name" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var found: Cid = 0;
    try R.check(f.types.ref.?.find_part.?(f.types.ref, "transform2d", &found));
    try testing.expectEqual(transform2d_cid, found);
    try testing.expectError(error.NotFound, R.check(f.types.ref.?.find_part.?(f.types.ref, "absent", &found)));
    try testing.expectEqual(@as(Cid, 0), found);
}

test "a nameless node type, or a field table without fields, is refused" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var cid: Cid = 0;
    var d = paddleDesc();
    d.name = null;
    try testing.expectEqual(abi_result.c.KE_RESULT_INVALID_ARGUMENT, f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    const table = [_]abi_ecs_components.c.ke_component_field{ .{ .name = "speed", .offset = 0, .size = 4 }, std.mem.zeroes(abi_ecs_components.c.ke_component_field) };
    d = paddleDesc();
    d.fields_size = 0;
    d.fields = &table[0];
    try testing.expectEqual(abi_result.c.KE_RESULT_INVALID_ARGUMENT, f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    try testing.expectEqual(@as(usize, 0), registered_count);
}

test "a node type registers the components it carries, so none has to be registered before it" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var d = paddleDesc();
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    try f.ecs.received(.component_register).where(zsub.argIs(1, @as(?*const abi_ecs_components.c.ke_component_desc, &transform2d_desc))).times(1);
}

test "destroying the node types unregisters every system they registered" {
    var f: Fixture = .{};
    try f.init();
    const goal: abi_node_types.c.ke_event_desc = .{ .name = "pong.goal", .size = @sizeOf(Goal), .alignment = 1, .form = abi_node_types.c.KE_EVENT_BROADCAST };
    var goal_cid: Cid = 0;
    try R.check(f.types.ref.?.register_event.?(f.types.ref, &goal, &goal_cid));
    var d = paddleDesc();
    d.update = countVisits;
    d.fixed_update = countVisits;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    f.types.destroy.?(f.types.ref);
    try f.rt.received(.unregister_system).times(4);
    f.tree.deinit();
    f.rt.deinit();
    f.ecs.deinit();
}

var attached_paddle: Paddle = .{ .speed = 0, .visits = 0 };
var paddle_column: Cid = 0;

fn capturePaddle(args: zsub.For(abi_ecs.c.ke_ecs_commands).Args(.attach)) abi_result.c.ke_result {
    if (args[2] == paddle_column) attached_paddle = @as(*const Paddle, @ptrCast(@alignCast(args[3].?))).*;
    return R.ok;
}

test "a type's initial bytes are the fields each spawned node starts with" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const initial: Paddle = .{ .speed = 7, .visits = 2 };
    var d = paddleDesc();
    d.initial = &initial;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    paddle_column = findType(stateOf(f.types.ref).?, cid).?.columns[0];
    var commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined;
    try commands.init();
    defer commands.deinit();
    _ = commands.when(.attach).does(capturePaddle);
    var node: Entity = invalid;
    try R.check(f.nodes().spawn.?(f.nodes(), commands.api(), cid, "Paddle", invalid, null, 0, &node));
    try testing.expectEqual(initial, attached_paddle);
}

test "a component given to the spawn replaces its type's initial value, and one the type does not carry is refused" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const initial: Paddle = .{ .speed = 7, .visits = 2 };
    var d = paddleDesc();
    d.initial = &initial;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    paddle_column = findType(stateOf(f.types.ref).?, cid).?.columns[0];
    var commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined;
    try commands.init();
    defer commands.deinit();
    _ = commands.when(.attach).does(capturePaddle);
    const given: Paddle = .{ .speed = 3, .visits = 9 };
    const components = [_]abi_node_ids.c.ke_node_part{.{ .part = paddle_column, .data = &given, .size = @sizeOf(Paddle) }};
    var node: Entity = invalid;
    try R.check(f.nodes().spawn.?(f.nodes(), commands.api(), cid, "Paddle", invalid, &components, 1, &node));
    try testing.expectEqual(given, attached_paddle);
    const foreign = [_]abi_node_ids.c.ke_node_part{.{ .part = 999, .data = &given, .size = @sizeOf(Paddle) }};
    try testing.expectEqual(R.code(error.InvalidArgument), f.nodes().spawn.?(f.nodes(), commands.api(), cid, "Paddle", invalid, &foreign, 1, &node));
    const short = [_]abi_node_ids.c.ke_node_part{.{ .part = paddle_column, .data = &given, .size = @sizeOf(Paddle) - 1 }};
    try testing.expectEqual(R.code(error.InvalidArgument), f.nodes().spawn.?(f.nodes(), commands.api(), cid, "Paddle", invalid, &short, 1, &node));
}

const paddle_table = [_]abi_ecs_components.c.ke_component_field{
    .{ .name = "speed", .type = abi_ecs_variant.c.KE_VARIANT_FLOAT, .offset = @offsetOf(Paddle, "speed"), .size = 4 },
    .{ .name = "visits", .type = abi_ecs_variant.c.KE_VARIANT_INT, .offset = @offsetOf(Paddle, "visits"), .size = 4 },
    .{},
};
const slot_cid: Cid = 60;
const Slot = extern struct { path: ?[*:0]const u8 };
const slot_table = [_]abi_ecs_components.c.ke_component_field{ .{ .name = "path", .type = abi_ecs_variant.c.KE_VARIANT_NAME, .offset = 0, .size = @sizeOf(Slot) }, .{} };
var slot_at_40: Slot = .{ .path = null };

fn lookupWithTables(args: zsub.For(abi_ecs.c.ke_ecs).Args(.component_lookup)) bool {
    const name = std.mem.span(args[1].?);
    if (std.mem.eql(u8, name, scene_slot_name)) {
        args[2].?.* = .{ .cid = slot_cid, .size = @sizeOf(Slot), .fields = &slot_table, .field_count = slot_table.len - 1 };
        return true;
    }
    if (!lookupComponent(args)) return false;
    if (std.mem.eql(u8, name, "paddle")) {
        args[2].?.fields = &paddle_table;
        args[2].?.field_count = paddle_table.len - 1;
    }
    return true;
}

fn writeByTable(args: zsub.For(abi_ecs.c.ke_ecs).Args(.component_field_write)) abi_result.c.ke_result {
    const at: [*]u8 = @as([*]u8, @ptrCast(args[1].?)) + args[2].?.offset;
    const v = args[3].?;
    switch (args[2].?.type) {
        abi_ecs_variant.c.KE_VARIANT_FLOAT => {
            if (v.type != abi_ecs_variant.c.KE_VARIANT_FLOAT) return R.code(error.InvalidArgument);
            @as(*align(1) f32, @ptrCast(at)).* = @floatCast(v.unnamed_0.f);
        },
        abi_ecs_variant.c.KE_VARIANT_STRING => {
            if (v.type != abi_ecs_variant.c.KE_VARIANT_STRING) return R.code(error.InvalidArgument);
            const text = std.mem.span(v.unnamed_0.s.?);
            @memset(at[0..args[2].?.size], 0);
            @memcpy(at[0..text.len], text);
        },
        else => return R.code(error.InvalidArgument),
    }
    return R.ok;
}

fn slotAt40(args: zsub.For(abi_ecs.c.ke_ecs).Args(.component_get)) ?*anyopaque {
    return if (args[1] == 40 and args[2] == slot_cid) &slot_at_40 else null;
}

var change_result: abi_result.c.ke_result = R.ok;

fn changeToMenu(ctx: ?*abi_node_types.c.ke_node_ctx, _: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    var cursor: abi_node_types.c.ke_node_cursor = undefined;
    if (ctx.?.next.?(ctx, &cursor)) change_result = ctx.?.change_scene.?(ctx, "res://menu");
    return R.ok;
}

test "change_scene writes the path into the nearest ancestor's scene slot" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    _ = f.ecs.when(.component_lookup).does(lookupWithTables);
    _ = f.ecs.when(.component_field_write).does(writeByTable);
    _ = f.ecs.when(.component_get).does(slotAt40);
    _ = f.tree.when(.parent).does(parentOf);
    slot_at_40 = .{ .path = null };
    var d = paddleDesc();
    d.update = changeToMenu;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var rows: Rows = .{};
    rows.build();
    try runSystem(registered[0], &rows);
    try R.check(change_result);
    try testing.expectEqualStrings("res://menu", std.mem.span(slot_at_40.path.?));
}

test "initial answers the bytes a type's nodes are born with in a component it carries, and null otherwise" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const born: Paddle = .{ .speed = 7, .visits = 2 };
    var d = paddleDesc();
    d.initial = &born;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    const fields_cid = findType(stateOf(f.types.ref).?, cid).?.columns[0];
    const bytes: *const Paddle = @ptrCast(@alignCast(f.nodes().initial.?(f.nodes(), cid, fields_cid).?));
    try testing.expectEqual(born, bytes.*);
    try testing.expect(f.nodes().initial.?(f.nodes(), cid, 999) == null);
}

test "initial bytes without fields are refused" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const initial: Paddle = .{ .speed = 7, .visits = 2 };
    var d = paddleDesc();
    d.fields_size = 0;
    d.initial = &initial;
    var cid: Cid = 0;
    try testing.expectEqual(R.code(error.InvalidArgument), f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
}

test "a name is interned: the same characters answer the same pointer, and different ones another" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const nodes = f.nodes();
    var first_buffer = "Paddle".*;
    const first = nodes.name.?(nodes, @ptrCast(&first_buffer)).?;
    const second = nodes.name.?(nodes, "Paddle").?;
    try testing.expect(first == second);
    try testing.expect(first != nodes.name.?(nodes, "Ball").?);
    try testing.expect(nodes.name.?(nodes, null) == null);
}

test "set_text copies the text, frees the copy it replaces, and refuses a null" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const nodes = f.nodes();
    var field: ?[*:0]const u8 = null;
    var source = "Score 0".*;
    try R.check(nodes.set_text.?(nodes, &field, @ptrCast(&source)));
    try testing.expect(field.? != @as([*:0]const u8, @ptrCast(&source)));
    try testing.expectEqualStrings("Score 0", std.mem.span(field.?));
    try R.check(nodes.set_text.?(nodes, &field, "Score 10"));
    try testing.expectEqualStrings("Score 10", std.mem.span(field.?));
    try testing.expectEqual(@as(u32, 1), stateOfNodes(nodes).?.texts.count());
    try testing.expectEqual(R.code(error.InvalidArgument), nodes.set_text.?(nodes, &field, null));
    try testing.expectEqual(R.code(error.InvalidArgument), nodes.set_text.?(nodes, null, "x"));
}

fn visitPart(ctx: ?*abi_node_types.c.ke_node_ctx, _: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    var cursor: abi_node_types.c.ke_node_cursor = undefined;
    while (ctx.?.next.?(ctx, &cursor)) {
        if (ctx.?.part.?(ctx, cursor.self, transform2d_cid, 8) == null) return R.code(error.NotFound);
        if (ctx.?.part.?(ctx, cursor.self, transform2d_cid, 4) != null) return R.code(error.InvalidArgument);
        if (ctx.?.part.?(ctx, invalid, transform2d_cid, 8) != null) return R.code(error.InvalidArgument);
        if (ctx.?.part.?(ctx, cursor.self, 999, 8) != null) return R.code(error.InvalidArgument);
    }
    return R.ok;
}

test "part answers the memory of a part asked for at its size, and null for another size, an invalid node or an unknown part" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var d = paddleDesc();
    d.update = visitPart;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var rows: Rows = .{};
    rows.build();
    try runSystem(registered[0], &rows);
}

test "a handler for an event never registered is not found, and one of another size than the event's is refused" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const goal: abi_node_types.c.ke_event_desc = .{ .name = "pong.goal", .size = @sizeOf(Goal), .alignment = 1, .form = abi_node_types.c.KE_EVENT_BROADCAST };
    var goal_cid: Cid = 0;
    try R.check(f.types.ref.?.register_event.?(f.types.ref, &goal, &goal_cid));
    var unknown = [_]abi_node_types.c.ke_node_handler{ .{ .event = "pong.absent", .on = countGoals, .size = @sizeOf(Goal) }, .{ .event = null, .on = null, .size = 0 } };
    var d = paddleDesc();
    d.handlers = &unknown[0];
    var cid: Cid = 0;
    try testing.expectEqual(R.code(error.NotFound), f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var wrong = [_]abi_node_types.c.ke_node_handler{ .{ .event = "pong.goal", .on = countGoals, .size = 0 }, .{ .event = null, .on = null, .size = 0 } };
    d.handlers = &wrong[0];
    try testing.expectEqual(R.code(error.InvalidArgument), f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
}

test "an event without data is registered with size 0 and raised with null" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const signal: abi_node_types.c.ke_event_desc = .{ .name = "pong.serve", .size = 0, .alignment = 0, .form = abi_node_types.c.KE_EVENT_BROADCAST };
    var signal_cid: Cid = 0;
    try R.check(f.types.ref.?.register_event.?(f.types.ref, &signal, &signal_cid));
    var commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined;
    try commands.init();
    defer commands.deinit();
    _ = commands.when(.spawn).writes(1, 31);
    try R.check(f.nodes().raise.?(f.nodes(), commands.api(), signal_cid, invalid, null, 0));
    const one: u8 = 1;
    try testing.expectEqual(R.code(error.InvalidArgument), f.nodes().raise.?(f.nodes(), commands.api(), signal_cid, invalid, &one, 1));
}

test "the part provides the node types and the nodes of one instance" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    try testing.expectEqual(@as(?*anyopaque, f.types.ref), provided(f.types.ref, 0));
    try testing.expectEqual(stateOf(f.types.ref), stateOfNodes(f.nodes()));
    try testing.expectEqualStrings("ke_nodes", std.mem.span(@as([*]const ?[*:0]const u8, @ptrCast(parts[0].provides.?))[1].?));
}

var queue_seen: ?*abi_ecs.c.ke_ecs_commands = null;

fn seeQueue(_: ?*abi_node_types.c.ke_node_ctx, user: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    const nodes: *abi_nodes.c.ke_nodes = @ptrCast(@alignCast(user.?));
    queue_seen = nodes.commands.?(nodes);
    return R.ok;
}

test "the nodes answer the queue of the behaviour running, and none outside one" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var cid: Cid = 0;
    var d = paddleDesc();
    d.update = seeQueue;
    d.user_data = f.nodes();
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined;
    try commands.init();
    defer commands.deinit();
    var rows: Rows = .{};
    rows.build();
    rows.commands = commands.api();
    try testing.expect(f.nodes().commands.?(f.nodes()) == null);
    try runSystem(registered[0], &rows);
    try testing.expectEqual(@as(?*abi_ecs.c.ke_ecs_commands, commands.api()), queue_seen);
    try testing.expect(f.nodes().commands.?(f.nodes()) == null);
}

test "a root added before the first tick is recorded with its fields, and one added after it is refused" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined;
    try commands.init();
    defer commands.deinit();
    _ = f.rt.when(.commands).returns(commands.api());
    _ = f.tree.when(.create_node_deferred).writes(4, 33);
    _ = commands.when(.attach).does(capturePaddle);
    const types = f.types.ref.?;
    var cid: Cid = 0;
    const d = paddleDesc();
    try R.check(types.register_type.?(types, &d, &cid));
    paddle_column = findType(stateOf(types).?, cid).?.columns[0];
    const given: Paddle = .{ .speed = 5, .visits = 1 };
    try testing.expectEqual(R.code(error.NotSupported), types.add_root.?(types, cid, "Paddle", &given, @sizeOf(Paddle)));
    _ = f.loop.when(.sequence).returns(@as(u64, 0));
    try testing.expectEqual(R.code(error.NotFound), types.add_root.?(types, cid + 99, "Paddle", null, 0));
    try testing.expectEqual(R.code(error.InvalidArgument), types.add_root.?(types, cid, "Paddle", &given, 1));
    try testing.expectEqual(R.code(error.InvalidArgument), types.add_root.?(types, cid, null, null, 0));
    try R.check(types.add_root.?(types, cid, "Paddle", &given, @sizeOf(Paddle)));
    try testing.expectEqual(given, attached_paddle);
    try f.tree.received(.create_node_deferred).times(1);
}

test "a root added before the systems module exists is recorded when the module is created" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    _ = f.loop.when(.sequence).returns(@as(u64, 0));
    var commands: zsub.For(abi_ecs.c.ke_ecs_commands) = undefined;
    try commands.init();
    defer commands.deinit();
    _ = f.rt.when(.commands).returns(commands.api());
    _ = f.tree.when(.create_node_deferred).writes(4, 34);
    _ = commands.when(.attach).does(capturePaddle);
    detachFrom(stateOf(f.types.ref).?);
    const types = f.types.ref.?;
    var cid: Cid = 0;
    const d = paddleDesc();
    try R.check(types.register_type.?(types, &d, &cid));
    paddle_column = findType(stateOf(types).?, cid).?.columns[0];
    var given: Paddle = .{ .speed = 6, .visits = 2 };
    try R.check(types.add_root.?(types, cid, "Paddle", &given, @sizeOf(Paddle)));
    try f.tree.received(.create_node_deferred).times(0);
    given.speed = 0;
    var module: abi_part.c.ke_owner = undefined;
    const rt = f.rt.api();
    try R.check(ke_node_types_systems_create(types, rt, test_sets.pre_update, rt, test_sets.fixed_update, rt, test_sets.update, rt, test_sets.post_update, &module));
    try f.tree.received(.create_node_deferred).times(1);
    try testing.expectEqual(Paddle{ .speed = 6, .visits = 2 }, attached_paddle);
}

fn pushOne(node: ?*abi_node_types.c.ke_node_each_ctx, fields: ?*anyopaque, shared: ?*const anyopaque, dt: f32) callconv(.c) void {
    const by: *const f32 = @ptrCast(@alignCast(shared.?));
    const t: *[2]f32 = @ptrCast(@alignCast(node.?.part.?(node, transform2d_cid, 8).?));
    t[0] += by.* * dt;
    if (node.?.part.?(node, label_cid, 8) != null or node.?.part.?(node, transform2d_cid, 4) != null) t[0] = -1;
    const p: *Paddle = @ptrCast(@alignCast(fields orelse return));
    p.visits += 1;
}

const push_by: f32 = 4;
var refused_after_next: abi_result.c.ke_result = R.ok;

fn pushAll(ctx: ?*abi_node_types.c.ke_node_ctx, _: ?*anyopaque, _: f32) callconv(.c) abi_result.c.ke_result {
    const pushed = ctx.?.parallel_for.?(ctx, &pushOne, &push_by, 1);
    if (pushed != R.ok) return pushed;
    var cursor: abi_node_types.c.ke_node_cursor = undefined;
    walked = 0;
    while (ctx.?.next.?(ctx, &cursor)) walked += 1;
    refused_after_next = ctx.?.parallel_for.?(ctx, &pushOne, &push_by, 1);
    return R.ok;
}

var walked: u32 = 0;

test "a parallel_for calls its function once per node with its fields and declared parts, then next walks them all, and after next it is refused" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var d = paddleDesc();
    d.update = pushAll;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var rows: Rows = .{};
    rows.build();
    releases = 0;
    try runSystem(registered[0], &rows);
    for (rows.paddles, rows.transforms) |p, t| {
        try testing.expectEqual(@as(u32, 1), p.visits);
        try testing.expectEqual(@as(f32, 2), t[0]);
    }
    try testing.expectEqual(@as(u32, 1), releases);
    try testing.expectEqual(@as(u32, 3), walked);
    try testing.expectEqual(R.code(error.InvalidArgument), refused_after_next);
}

test "a parallel_for skips the nodes leaving the tree" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var d = paddleDesc();
    d.update = pushAll;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var rows: Rows = .{};
    rows.status[1].exiting = 1;
    rows.build();
    try runSystem(registered[0], &rows);
    try testing.expectEqual(@as(u32, 1), rows.paddles[0].visits);
    try testing.expectEqual(@as(u32, 0), rows.paddles[1].visits);
    try testing.expectEqual(@as(u32, 1), rows.paddles[2].visits);
}

fn pushOnReady(ctx: ?*abi_node_types.c.ke_node_ctx, _: ?*anyopaque) callconv(.c) abi_result.c.ke_result {
    return ctx.?.parallel_for.?(ctx, &pushOne, &push_by, 1);
}

test "a parallel_for is not supported in ready, and the job system's refusal is the call's" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var d = paddleDesc();
    d.ready = pushOnReady;
    d.update = pushAll;
    var cid: Cid = 0;
    try R.check(f.types.ref.?.register_type.?(f.types.ref, &d, &cid));
    var rows: Rows = .{};
    rows.build();
    try testing.expectEqual(R.code(error.NotSupported), registered[0].execute.?(&rows.sys, registered[0].user_data, 0.5));
    _ = f.jobs.when(.parallel_for).returns(R.code(error.OutOfMemory));
    try testing.expectEqual(R.code(error.OutOfMemory), registered[1].execute.?(&rows.sys, registered[1].user_data, 0.5));
    try testing.expectEqual(@as(u32, 0), rows.paddles[0].visits);
}

const over_transform = [_]?[*:0]const u8{ "transform2d", null };

fn behaviourOver(parts_named: [*]const ?[*:0]const u8) abi_node_types.c.ke_node_behaviour_desc {
    var d = std.mem.zeroes(abi_node_types.c.ke_node_behaviour_desc);
    d.name = "push";
    d.parts = @ptrCast(parts_named);
    return d;
}

test "a behaviour over parts queries the parts and no type, and its cursor has no fields" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    var d = behaviourOver(&over_transform);
    d.update = pushAll;
    try R.check(f.types.ref.?.register_behaviour.?(f.types.ref, &d));
    try testing.expectEqual(@as(usize, 1), registered_count);
    try testing.expectEqual(test_sets.update, registered[0].sets.?[0]);
    try testing.expect(registered[0].exclusive);
    const terms = registered[0].queries.?[0];
    try testing.expectEqual(@as(u32, 2), terms.term_count);
    try testing.expectEqual(transform2d_cid, terms.terms.?[0].component);
    var transforms: [2][2]f32 = .{ .{ 0, 0 }, .{ 0, 0 } };
    var status: [2]NodeStatus = .{ .{ .readied = 1 }, .{ .readied = 1 } };
    var columns = [_]?*anyopaque{ &transforms, &status };
    var rows: Rows = .{};
    rows.build();
    var segs = [_]abi_ecs.c.ke_ecs_segment{.{ .entities = &rows.entities, .count = 2, .columns = &columns, .column_count = 2 }};
    part_segs = &segs;
    rows.sys.view = &viewParts;
    try runSystem(registered[0], &rows);
    for (transforms) |t| try testing.expectEqual(@as(f32, 2), t[0]);
    try testing.expectEqual(@as(u32, 2), walked);
}

var part_segs: []const abi_ecs.c.ke_ecs_segment = &.{};

fn viewParts(_: ?*abi_schedule.c.ke_schedule_ctx, _: u32, out_count: ?*usize) callconv(.c) ?[*]const abi_ecs.c.ke_ecs_segment {
    out_count.?.* = part_segs.len;
    return part_segs.ptr;
}

test "a behaviour over parts is refused without a part or a function, over a part twice and over one never registered" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const types = f.types.ref.?;
    const none = [_]?[*:0]const u8{null};
    const twice = [_]?[*:0]const u8{ "transform2d", "transform2d", null };
    const unknown = [_]?[*:0]const u8{ "transform2d", "wings", null };
    var d = behaviourOver(&over_transform);
    try testing.expectEqual(R.code(error.InvalidArgument), types.register_behaviour.?(types, &d));
    d = behaviourOver(&none);
    d.update = pushAll;
    try testing.expectEqual(R.code(error.InvalidArgument), types.register_behaviour.?(types, &d));
    d.parts = @ptrCast(&twice);
    try testing.expectEqual(R.code(error.InvalidArgument), types.register_behaviour.?(types, &d));
    d.parts = @ptrCast(&unknown);
    try testing.expectEqual(R.code(error.NotFound), types.register_behaviour.?(types, &d));
    try testing.expectEqual(@as(usize, 0), registered_count);
}

fn ignoreEvent(_: ?*abi_node_types.c.ke_node_ctx, _: ?*anyopaque) callconv(.c) abi_result.c.ke_result {
    return R.ok;
}

test "a node handles an event through a behaviour over parts it carries, and one without them does not" {
    var f: Fixture = .{};
    try f.init();
    defer f.deinit();
    const goal: abi_node_types.c.ke_event_desc = .{ .name = "goal", .size = @sizeOf(Goal), .alignment = @alignOf(Goal), .form = abi_node_types.c.KE_EVENT_BROADCAST };
    var event: Cid = 0;
    try R.check(f.types.ref.?.register_event.?(f.types.ref, &goal, &event));
    var rows: Rows = .{};
    rows.build();
    try testing.expect(!f.nodes().handles.?(f.nodes(), 7, event));
    const handlers = [_]abi_node_types.c.ke_node_handler{ .{ .event = "goal", .on = ignoreEvent, .size = @sizeOf(Goal) }, std.mem.zeroes(abi_node_types.c.ke_node_handler) };
    var d = behaviourOver(&over_transform);
    d.handlers = &handlers[0];
    try R.check(f.types.ref.?.register_behaviour.?(f.types.ref, &d));
    try testing.expect(f.nodes().handles.?(f.nodes(), 7, event));
    try testing.expect(!f.nodes().handles.?(f.nodes(), 30, event));
}

test "the node types leak nothing" {
    try heap.expectNoLeaks();
}
