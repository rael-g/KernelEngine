//! The `ke_job_system` contract on enkiTS: each job a task set started once its dependencies
//! finished, ranges split by enkiTS, and work waiting on other origins started by the drain.

const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_job_system_enki").logFn };

pub const _DllMainCRTStartup = @import("dll_entry")._DllMainCRTStartup;

const c = @import("c");
const abi_completion = @import("abi_completion");
const abi_job = @import("abi_job");
const abi_part = @import("abi_part");
const part = @import("part");
const abi_profiler = @import("abi_profiler");
const abi_result = @import("abi_result");
const completion_graph = @import("completion_graph");
const heap = @import("heap");

const abi_settings = @import("abi_settings");
const settings_schema = @import("settings_schema");
const R = @import("result").Result(.{});
const log = std.log.scoped(.job_system_enki);

const j = abi_job.c;
const Completion = abi_completion.c.ke_completion;
const Result = abi_result.c.ke_result;
const Profiler = abi_profiler.c.ke_profiler;

const unlabeled = "job";

/// What a node of this system runs: one body, or a body per range of `item_count` items, where
/// `remaining` counts the items not yet done and `failure` keeps the first failure of a range.
/// `after` is told the end of the ranges, and `status` why none runs. `set` is the enkiTS task set, made
/// with the node, and `started` whether enkiTS was given it.
const JobPayload = struct {
    body: j.ke_job_fn = null,
    range: j.ke_job_range_fn = null,
    after: j.ke_job_after_fn = null,
    data: ?*anyopaque = null,
    item_count: u32 = 0,
    min_range: u32 = 0,
    remaining: std.atomic.Value(u32) = .init(0),
    failure: std.atomic.Value(Result) = .init(abi_result.c.KE_OK),
    status: Result = abi_result.c.KE_OK,
    set: *c.enkiTaskSet,
    started: std.atomic.Value(bool) = .init(false),
    label: [:0]const u8 = "",

    fn runsRanges(p: *const JobPayload) bool {
        return p.range != null and p.status == R.ok and p.item_count > 0;
    }
};

const Graph = completion_graph.Graph(State);
const Node = Graph.Node;

/// The state behind the handle, whose `api.handle` points back at it. `host` is the thread that
/// created the system; `zero_workers` makes the drain run every queued job on it.
const State = struct {
    pub const Payload = JobPayload;

    api: j.ke_job_system,
    profiler: *Profiler,
    ets: *c.enkiTaskScheduler,
    host: std.Thread.Id,
    zero_workers: bool,
    graph: Graph,

    pub fn start(self: *State, node: *Node) void {
        const p = &node.payload;
        p.status = self.graph.status();
        p.remaining.store(p.item_count, .release);
        p.started.store(true, .release);
        if (p.runsRanges()) {
            c.enkiAddTaskSetMinRange(self.ets, p.set, node, p.item_count, @max(p.min_range, 1));
        } else c.enkiAddTaskSetArgs(self.ets, p.set, node, 1);
    }

    pub fn wait(self: *State, node: *Node) Result {
        const on_host = self.isHost();
        if (!on_host and current != self) {
            log.warn("wait refused: the calling thread is neither the creating thread nor a job of this system", .{});
            return R.code(error.NotSupported);
        }
        while (!node.finished.load(.acquire)) {
            if (on_host) self.graph.drain();
            if (node.payload.started.load(.acquire)) c.enkiWaitForTaskSet(self.ets, node.payload.set) else {
                c.enkiWaitForTaskSet(self.ets, null);
                std.Thread.yield() catch {};
            }
        }
        return node.result;
    }

    pub fn canFree(self: *State, node: *Node) bool {
        return c.enkiIsTaskSetComplete(self.ets, node.payload.set) != 0;
    }

    pub fn deinitPayload(self: *State, node: *Node) void {
        c.enkiDeleteTaskSet(self.ets, node.payload.set);
        heap.gpa.free(node.payload.label);
    }

    fn isHost(self: *State) bool {
        return std.Thread.getCurrentId() == self.host;
    }
};

threadlocal var current: ?*State = null;

fn stateOf(self: *j.ke_job_system) *State {
    return @ptrCast(@alignCast(self.handle));
}

/// Whether the profiler opened a zone of the work's label on the calling thread. It is closed before the node is
/// finished, after which nothing holds the profiler alive for a worker.
fn openZone(self: *State, payload: *const JobPayload) bool {
    return self.profiler.zone_begin.?(self.profiler, payload.label.ptr) == R.ok;
}

fn closeZone(self: *State) void {
    _ = self.profiler.zone_end.?(self.profiler);
}

/// The enkiTS entry of every task set: runs the node's body, or one range of it, as a job of the
/// system, tells `after` once the last item is done or when none will be, and finishes the node.
fn execute(start: u32, end: u32, threadnum: u32, args: ?*anyopaque) callconv(.c) void {
    const node: *Node = @ptrCast(@alignCast(args.?));
    const self = node.graph.backend;
    const previous = current;
    current = self;
    defer current = previous;
    const p = &node.payload;
    if (p.body) |body| {
        const runs = p.status == R.ok;
        const ctx: j.ke_job_ctx = if (runs) .{ .dep_results = node.dep_results.ptr, .dep_count = @intCast(node.dep_results.len) } else std.mem.zeroes(j.ke_job_ctx);
        const opened = openZone(self, p);
        const result = body(p.data, p.status, &ctx);
        if (opened) closeZone(self);
        self.graph.finish(node, if (runs) result else p.status);
        return;
    }
    if (!p.runsRanges()) return conclude(self, node, p.status);
    const opened = openZone(self, p);
    const r = p.range.?(p.data, start, end, threadnum);
    if (opened) closeZone(self);
    if (r != abi_result.c.KE_OK) _ = p.failure.cmpxchgStrong(abi_result.c.KE_OK, r, .acq_rel, .acquire);
    const count = end - start;
    if (p.remaining.fetchSub(count, .acq_rel) == count) conclude(self, node, p.failure.load(.acquire));
}

fn conclude(self: *State, node: *Node, result: Result) void {
    if (node.payload.after) |after| after(node.payload.data, result);
    self.graph.finish(node, result);
}

fn admit(self: *State, deps: ?[*]const ?*Completion, dep_count: u32) R.Error![]const ?*Completion {
    const list: []const ?*Completion = if (dep_count == 0) &.{} else (deps orelse return error.InvalidArgument)[0..dep_count];
    for (list) |d| if (d == null) return error.InvalidArgument;
    if (!self.isHost() and current != self) {
        log.warn("dispatch refused: the calling thread is neither the creating thread nor a job of this system", .{});
        return error.NotSupported;
    }
    return list;
}

/// What a slot was asked to run.
const Work = struct {
    body: j.ke_job_fn = null,
    range: j.ke_job_range_fn = null,
    after: j.ke_job_after_fn = null,
    data: ?*anyopaque,
    item_count: u32 = 0,
    min_range: u32 = 0,
};

fn enqueue(self: *State, label: ?[*:0]const u8, deps: []const ?*Completion, work: Work, out: *?*Completion) R.Error!void {
    const text = heap.gpa.dupeZ(u8, if (label) |l| std.mem.span(l) else unlabeled) catch return error.OutOfMemory;
    errdefer heap.gpa.free(text);
    const set = c.enkiCreateTaskSet(self.ets, execute) orelse return error.OutOfMemory;
    errdefer c.enkiDeleteTaskSet(self.ets, set);
    const p: JobPayload = .{ .body = work.body, .range = work.range, .after = work.after, .data = work.data, .item_count = work.item_count, .min_range = work.min_range, .label = text, .set = set };
    const node = self.graph.alloc(deps, p) catch return error.OutOfMemory;
    out.* = &node.api;
    self.graph.link(node);
}

/// Slot `dispatch`.
fn dispatch(self_in: ?*j.ke_job_system, label: ?[*:0]const u8, body: j.ke_job_fn, data: ?*anyopaque, deps: ?[*]const ?*Completion, dep_count: u32, out_completion: ?*?*Completion) callconv(.c) Result {
    const out = out_completion orelse return R.code(error.InvalidArgument);
    out.* = null;
    const self = stateOf(self_in orelse return R.code(error.InvalidArgument));
    if (body == null) return R.code(error.InvalidArgument);
    const list = admit(self, deps, dep_count) catch |err| return R.code(err);
    enqueue(self, label, list, .{ .body = body, .data = data }, out) catch |err| return R.code(err);
    return R.ok;
}

/// Slot `parallel_for`.
fn parallelFor(self_in: ?*j.ke_job_system, label: ?[*:0]const u8, range: j.ke_job_range_fn, after: j.ke_job_after_fn, data: ?*anyopaque, item_count: u32, min_range: u32, deps: ?[*]const ?*Completion, dep_count: u32, out_completion: ?*?*Completion) callconv(.c) Result {
    const out = out_completion orelse return R.code(error.InvalidArgument);
    out.* = null;
    const self = stateOf(self_in orelse return R.code(error.InvalidArgument));
    if (range == null) return R.code(error.InvalidArgument);
    const list = admit(self, deps, dep_count) catch |err| return R.code(err);
    enqueue(self, label, list, .{ .range = range, .after = after, .data = data, .item_count = item_count, .min_range = min_range }, out) catch |err| return R.code(err);
    return R.ok;
}

/// Slot `worker_slots`: every enkiTS thread, the creating one included.
fn workerSlots(self_in: ?*j.ke_job_system) callconv(.c) u32 {
    const self = stateOf(self_in orelse return 0);
    return c.enkiGetNumTaskThreads(self.ets);
}

/// Slot `drain`.
fn drain(self_in: ?*j.ke_job_system) callconv(.c) void {
    const self = stateOf(self_in orelse return);
    if (!self.isHost()) return;
    self.graph.drain();
    if (self.zero_workers) c.enkiWaitForAll(self.ets);
}

/// The handle's `destroy`: runs what enkiTS holds, tells the jobs that still wait that they are cancelled,
/// frees the released ones and the scheduler.
fn destroy(self_in: ?*j.ke_job_system) callconv(.c) void {
    const self = stateOf(self_in orelse return);
    self.graph.drain();
    c.enkiWaitForAll(self.ets);
    while (self.graph.abandon()) c.enkiWaitForAll(self.ets);
    self.graph.deinit();
    c.enkiDeleteTaskScheduler(self.ets);
    heap.gpa.destroy(self);
}

/// The job system's settings: the contract's worker count, absent for one per hardware thread
/// besides the creating one.
const Settings = struct {
    worker_count: ?u32 = null,
};

export fn ke_job_system_enki_create(profiler: ?*Profiler, settings: ?*abi_settings.c.ke_settings, out_job_system: ?*j.ke_job_system_handle) callconv(.c) Result {
    const out = out_job_system orelse return R.code(error.InvalidArgument);
    out.* = std.mem.zeroes(j.ke_job_system_handle);
    out.* = create(profiler, settings) catch |err| {
        log.warn("creating the job system failed: {t}", .{err});
        return R.code(err);
    };
    return R.ok;
}

fn create(profiler_in: ?*Profiler, settings: ?*abi_settings.c.ke_settings) R.Error!j.ke_job_system_handle {
    const profiler = profiler_in orelse return error.InvalidArgument;
    const config = try settings_schema.read(Settings, settings orelse return error.InvalidArgument);
    const self = heap.gpa.create(State) catch return error.OutOfMemory;
    errdefer heap.gpa.destroy(self);
    const ets = c.enkiNewTaskScheduler() orelse return error.General;
    const workers: u32 = config.worker_count orelse @intCast(@max(std.Thread.getCpuCount() catch 1, 1) - 1);
    c.enkiInitTaskSchedulerNumThreads(ets, workers + 1);
    self.* = .{
        .api = .{ .handle = self, .dispatch = dispatch, .parallel_for = parallelFor, .worker_slots = workerSlots, .drain = drain },
        .profiler = profiler,
        .ets = ets,
        .host = std.Thread.getCurrentId(),
        .zero_workers = workers == 0,
        .graph = undefined,
    };
    self.graph = Graph.init(self, heap.gpa);
    return .{ .ref = &self.api, .destroy = destroy };
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_job_system_enki_create, .{ .name = "job_system_enki", .slots = &.{"profiler"}, .set_log = @ptrCast(&@import("log").Destination("ke_job_system_enki").setLogCallback) }),
};

/// The library's parts.
export fn ke_job_system_enki_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

const testing = std.testing;
const ProfilerSub = @import("zsub").For(Profiler);

var profiler_sub: ProfilerSub = undefined;

/// Makes `profiler_sub` a profiler that takes every zone; the caller releases it.
fn profiling() !void {
    try profiler_sub.init();
    _ = profiler_sub.when(.zone_begin).returns(R.ok);
    _ = profiler_sub.when(.zone_end).returns(R.ok);
}

var no_settings = settings_schema.Fixed.init(&.{});

fn createdWith(workers: ?u32) !j.ke_job_system_handle {
    var pairs = [_]settings_schema.Pair{.{ .key = "worker_count", .value = .{ .int = workers orelse 0 } }};
    var settings = settings_schema.Fixed.init(if (workers == null) &.{} else &pairs);
    var h: j.ke_job_system_handle = undefined;
    try R.check(ke_job_system_enki_create(profiler_sub.api(), &settings.api, &h));
    return h;
}

fn createdWithWorkers() anyerror!j.ke_job_system_handle {
    return createdWith(3);
}

fn createdWithoutWorkers() anyerror!j.ke_job_system_handle {
    return createdWith(0);
}

test "a job system with workers keeps the job system contract" {
    try profiling();
    defer profiler_sub.deinit();
    try @import("job_suite").check(createdWithWorkers);
}

test "a job system without workers keeps the job system contract" {
    try profiling();
    defer profiler_sub.deinit();
    try @import("job_suite").check(createdWithoutWorkers);
}

test "settings that write no worker count give a slot per hardware thread" {
    try profiling();
    defer profiler_sub.deinit();
    const h = try createdWith(null);
    defer h.destroy.?(h.ref);
    try testing.expectEqual(@as(u32, @intCast(@max(std.Thread.getCpuCount() catch 1, 1))), h.ref.?.worker_slots.?(h.ref));
}

test "worker slots count the workers and the creating thread" {
    try profiling();
    defer profiler_sub.deinit();
    const h = try createdWith(3);
    defer h.destroy.?(h.ref);
    try testing.expectEqual(@as(u32, 4), h.ref.?.worker_slots.?(h.ref));
}

test "a null profiler, null settings or a null handle are refused as an invalid argument" {
    try profiling();
    defer profiler_sub.deinit();
    var h: j.ke_job_system_handle = undefined;
    try testing.expectError(error.InvalidArgument, R.check(ke_job_system_enki_create(null, &no_settings.api, &h)));
    try testing.expectError(error.InvalidArgument, R.check(ke_job_system_enki_create(profiler_sub.api(), null, &h)));
    try testing.expectError(error.InvalidArgument, R.check(ke_job_system_enki_create(profiler_sub.api(), &no_settings.api, null)));
}

var zone_names: [8][]const u8 = undefined;
var zone_count: usize = 0;

fn nameZone(args: ProfilerSub.Args(.zone_begin)) Result {
    zone_names[zone_count] = testing.allocator.dupe(u8, std.mem.span(args[1].?)) catch return R.code(error.OutOfMemory);
    zone_count += 1;
    return R.ok;
}

fn countJob(data: ?*anyopaque, _: Result, _: ?*const j.ke_job_ctx) callconv(.c) Result {
    _ = @as(*std.atomic.Value(u32), @ptrCast(@alignCast(data.?))).fetchAdd(1, .acq_rel);
    return R.ok;
}

fn countRange(data: ?*anyopaque, start: u32, end: u32, _: u32) callconv(.c) Result {
    _ = @as(*std.atomic.Value(u32), @ptrCast(@alignCast(data.?))).fetchAdd(end - start, .acq_rel);
    return R.ok;
}

/// Runs a labelled job, one with no label and a labelled range of four items; the items run are added to `ran`.
fn runThree(h: j.ke_job_system_handle, ran: *std.atomic.Value(u32)) !void {
    const jobs = h.ref.?;
    var out: ?*Completion = null;
    try R.check(jobs.dispatch.?(jobs, "physics", countJob, ran, null, 0, &out));
    try R.check(out.?.wait.?(out.?));
    out.?.release.?(out.?);
    try R.check(jobs.dispatch.?(jobs, null, countJob, ran, null, 0, &out));
    try R.check(out.?.wait.?(out.?));
    out.?.release.?(out.?);
    try R.check(jobs.parallel_for.?(jobs, "particles", countRange, null, ran, 4, 4, null, 0, &out));
    try R.check(out.?.wait.?(out.?));
    out.?.release.?(out.?);
}

test "every job and range runs inside a zone of its label" {
    try profiling();
    defer profiler_sub.deinit();
    zone_count = 0;
    defer for (zone_names[0..zone_count]) |name| testing.allocator.free(name);
    _ = profiler_sub.when(.zone_begin).does(nameZone);
    const h = try createdWith(0);
    defer h.destroy.?(h.ref);
    var ran: std.atomic.Value(u32) = .init(0);
    try runThree(h, &ran);
    try testing.expectEqual(@as(u32, 6), ran.load(.acquire));
    try testing.expectEqual(@as(usize, 3), zone_count);
    for ([_][]const u8{ "physics", unlabeled, "particles" }, zone_names[0..3]) |expected, name| try testing.expectEqualStrings(expected, name);
    try profiler_sub.received(.zone_end).times(3);
}

test "a zone the profiler refuses is not closed, and its job runs" {
    try profiling();
    defer profiler_sub.deinit();
    _ = profiler_sub.when(.zone_begin).returns(R.code(error.OutOfMemory));
    const h = try createdWith(0);
    defer h.destroy.?(h.ref);
    var ran: std.atomic.Value(u32) = .init(0);
    try runThree(h, &ran);
    try testing.expectEqual(@as(u32, 6), ran.load(.acquire));
    try profiler_sub.received(.zone_end).never();
}

test "the library's part is job_system_enki, built from its factory" {
    var count: usize = 0;
    const p = ke_job_system_enki_parts(&count).?;
    try std.testing.expectEqual(@as(usize, 1), count);
    try std.testing.expectEqualStrings("job_system_enki", std.mem.span(p.name.?));
    try std.testing.expectEqual(@as(usize, 1), p.provides_count);
    try std.testing.expectEqual(@as(usize, 1), p.slot_count);
}

test "creating and destroying job systems leaves no block allocated" {
    try profiling();
    defer profiler_sub.deinit();
    const h = try createdWith(2);
    h.destroy.?(h.ref);
    try heap.expectNoLeaks();
}
