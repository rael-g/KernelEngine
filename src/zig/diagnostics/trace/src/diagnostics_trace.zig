//! The `ke_profiler` contract writing a trace file: each calling thread keeps its events in a buffer of its own, and
//! destroying the profiler writes them all through a `ke_io` in the Chrome JSON format, which Perfetto opens.

const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_diagnostics_trace").logFn };

const abi_io = @import("abi_io");
const abi_part = @import("abi_part");
const abi_profiler = @import("abi_profiler");
const abi_result = @import("abi_result");
const abi_settings = @import("abi_settings");
const heap = @import("heap");
const part = @import("part");
const settings_schema = @import("settings_schema");

const R = @import("result").Result(.{});
const log = std.log.scoped(.profiler_trace);

const pf = abi_profiler.c;
const Io = abi_io.c.ke_io;
const Result = abi_result.c.ke_result;

/// What a thread recorded at `at`, in nanoseconds since the profiler was created. `name` is one of the names its
/// track holds. `value` is what a plot shows, or the seconds a duration lasted.
const Event = struct {
    kind: enum { begin, end, frame, plot, duration },
    at: u64,
    name: []const u8 = "",
    value: f64 = 0,
};

/// What one thread recorded, touched by that thread alone until the profiler is destroyed. `events` has the capacity
/// of the settings from the first event on; `open` zones each hold the place of their end in it. `refused` counts
/// the events that did not fit.
const Track = struct {
    events: std.ArrayList(Event) = .empty,
    names: std.StringHashMapUnmanaged(void) = .empty,
    open: usize = 0,
    refused: usize = 0,

    /// Whether `count` events fit beside the ends the open zones will need.
    fn fits(self: *const Track, count: usize) bool {
        return self.events.capacity - self.events.items.len >= self.open + count;
    }

    /// The track's own copy of `name`.
    fn intern(self: *Track, name: []const u8) error{OutOfMemory}![]const u8 {
        if (self.names.getKey(name)) |held| return held;
        const copy = try heap.gpa.dupe(u8, name);
        errdefer heap.gpa.free(copy);
        try self.names.put(heap.gpa, copy, {});
        return copy;
    }

    fn deinit(self: *Track) void {
        var names = self.names.keyIterator();
        while (names.next()) |name| heap.gpa.free(name.*);
        self.names.deinit(heap.gpa);
        self.events.deinit(heap.gpa);
    }
};

/// The state behind a handle, whose `api.handle` points back at it. `owners` has the thread, as its id plus one, that
/// claimed each of `tracks`, zero while free. `io` is borrowed from the factory's arguments and `threaded` only reads
/// the clock.
const State = struct {
    api: pf.ke_profiler,
    io: *Io,
    threaded: std.Io.Threaded,
    start: std.Io.Timestamp,
    path: [:0]u8,
    event_capacity: usize,
    owners: []std.atomic.Value(usize),
    tracks: []Track,

    fn now(self: *State) u64 {
        const elapsed = self.start.durationTo(std.Io.Clock.awake.now(self.threaded.io()));
        return @intCast(@max(elapsed.nanoseconds, 0));
    }

    /// The track of the calling thread, which the thread claims on its first call.
    fn track(self: *State) R.Error!*Track {
        const index = claim(self.owners, @as(usize, std.Thread.getCurrentId()) + 1) orelse return error.NotSupported;
        const t = &self.tracks[index];
        if (t.events.capacity == 0) t.events.ensureTotalCapacityPrecise(heap.gpa, self.event_capacity) catch return error.OutOfMemory;
        return t;
    }
};

fn claim(owners: []std.atomic.Value(usize), id: usize) ?usize {
    for (owners, 0..) |*owner, i| {
        const current = owner.load(.acquire);
        if (current == id) return i;
        if (current == 0 and owner.cmpxchgStrong(0, id, .acq_rel, .acquire) == null) return i;
    }
    return null;
}

fn stateOf(self: ?*pf.ke_profiler) R.Error!*State {
    const api = self orelse return error.InvalidArgument;
    return @ptrCast(@alignCast(api.handle));
}

/// Appends an event to the calling thread's track; `places` is how many events it takes, two for a zone, whose end
/// must fit. The first refusal of a track is logged, and the count of them when the trace is written.
fn record(self: ?*pf.ke_profiler, kind: @FieldType(Event, "kind"), name: ?[]const u8, value: f64, places: usize) R.Error!*Track {
    const s = try stateOf(self);
    const text = name orelse return error.InvalidArgument;
    const t = try s.track();
    if (!t.fits(places)) {
        if (t.refused == 0) log.warn("the {d} events a thread keeps are full, and the trace has nothing it records from here on", .{s.event_capacity});
        t.refused += 1;
        return error.OutOfMemory;
    }
    t.events.appendAssumeCapacity(.{ .kind = kind, .name = try t.intern(text), .value = value, .at = s.now() });
    return t;
}

fn spanOf(name: ?[*:0]const u8) ?[]const u8 {
    return if (name) |n| std.mem.span(n) else null;
}

/// Slot `zone_begin`.
fn zoneBegin(self: ?*pf.ke_profiler, name: ?[*:0]const u8) callconv(.c) Result {
    const t = record(self, .begin, spanOf(name), 0, 2) catch |err| return R.code(err);
    t.open += 1;
    return R.ok;
}

/// Slot `zone_end`, whose place was kept when the zone was opened.
fn zoneEnd(self: ?*pf.ke_profiler) callconv(.c) Result {
    const s = stateOf(self) catch |err| return R.code(err);
    const t = s.track() catch |err| return R.code(err);
    if (t.open == 0) {
        log.warn("a thread closed a zone and has none open", .{});
        return R.code(error.InvalidArgument);
    }
    t.open -= 1;
    t.events.appendAssumeCapacity(.{ .kind = .end, .at = s.now() });
    return R.ok;
}

/// Slot `frame_mark`.
fn frameMark(self: ?*pf.ke_profiler) callconv(.c) Result {
    _ = record(self, .frame, "frame", 0, 1) catch |err| return R.code(err);
    return R.ok;
}

/// Slot `plot`.
fn plot(self: ?*pf.ke_profiler, name: ?[*:0]const u8, value: f64) callconv(.c) Result {
    _ = record(self, .plot, spanOf(name), value, 1) catch |err| return R.code(err);
    return R.ok;
}

/// Slot `duration`.
fn duration(self: ?*pf.ke_profiler, name: ?[*:0]const u8, seconds: f64) callconv(.c) Result {
    if (!(seconds >= 0)) return R.code(error.InvalidArgument);
    _ = record(self, .duration, spanOf(name), seconds, 1) catch |err| return R.code(err);
    return R.ok;
}

/// The handle's `destroy`: writes the trace, waits for it and frees the state. A trace that cannot be written is
/// logged. A null profiler is ignored.
fn destroy(self: ?*pf.ke_profiler) callconv(.c) void {
    const s = stateOf(self) catch return;
    writeTrace(s) catch |err| log.warn("writing the trace {s} failed: {t}", .{ s.path, err });
    var refused: usize = 0;
    for (s.tracks) |*t| {
        refused += t.refused;
        t.deinit();
    }
    if (refused != 0) log.warn("the trace {s} lacks {d} events that did not fit", .{ s.path, refused });
    heap.gpa.free(s.tracks);
    heap.gpa.free(s.owners);
    heap.gpa.free(s.path);
    heap.gpa.destroy(s);
}

fn writeTrace(s: *State) R.Error!void {
    var json: std.Io.Writer.Allocating = .init(heap.gpa);
    defer json.deinit();
    writeJson(&json.writer, s.tracks) catch return error.OutOfMemory;
    const bytes = json.written();
    var request: ?*abi_io.c.ke_io_request = null;
    try R.check(s.io.write_file.?(s.io, s.path.ptr, bytes.ptr, bytes.len, &request));
    try R.check(s.io.wait.?(s.io, request, null));
}

/// Writes every track as two threads of one process: its zones, marks and plots in the first, and the durations
/// measured elsewhere in the second, since they may cross its zones.
fn writeJson(out: *std.Io.Writer, tracks: []const Track) std.Io.Writer.Error!void {
    try out.writeAll("{\"traceEvents\":[");
    var first = true;
    for (tracks, 0..) |t, i| {
        if (t.events.items.len == 0) continue;
        const zones = 2 * i;
        const measured = zones + 1;
        if (!first) try out.writeAll(",");
        first = false;
        try out.print("\n{{\"name\":\"thread_name\",\"ph\":\"M\",\"pid\":0,\"tid\":{d},\"args\":{{\"name\":\"thread {d}\"}}}}", .{ zones, i });
        try out.print(",\n{{\"name\":\"thread_name\",\"ph\":\"M\",\"pid\":0,\"tid\":{d},\"args\":{{\"name\":\"measured by thread {d}\"}}}}", .{ measured, i });
        for (t.events.items) |event| {
            try out.writeAll(",\n{\"name\":");
            try std.json.Stringify.encodeJsonString(event.name, .{}, out);
            switch (event.kind) {
                .begin => try stamp(out, "B", zones, event.at),
                .end => try stamp(out, "E", zones, event.at),
                .frame => {
                    try stamp(out, "i", zones, event.at);
                    try out.writeAll(",\"s\":\"p\"");
                },
                .plot => {
                    try stamp(out, "C", zones, event.at);
                    if (std.math.isFinite(event.value)) try out.print(",\"args\":{{\"value\":{d}}}", .{event.value}) else try out.writeAll(",\"args\":{}");
                },
                .duration => {
                    const lasted: u64 = std.math.lossyCast(u64, event.value * std.time.ns_per_s);
                    const kept = @min(lasted, event.at);
                    try stamp(out, "X", measured, event.at - kept);
                    try out.writeAll(",\"dur\":");
                    try micros(out, kept);
                },
            }
            try out.writeAll("}");
        }
    }
    try out.writeAll("\n]}\n");
}

fn stamp(out: *std.Io.Writer, phase: []const u8, thread: usize, at: u64) std.Io.Writer.Error!void {
    try out.print(",\"ph\":\"{s}\",\"pid\":0,\"tid\":{d},\"ts\":", .{ phase, thread });
    try micros(out, at);
}

/// The format counts in microseconds, and takes a fraction.
fn micros(out: *std.Io.Writer, nanoseconds: u64) std.Io.Writer.Error!void {
    try out.print("{d}.{d:0>3}", .{ nanoseconds / std.time.ns_per_us, nanoseconds % std.time.ns_per_us });
}

/// The settings of the trace, with this implementation's defaults: the file it writes, the events each thread keeps
/// and the threads that may record.
const Settings = struct {
    path: [:0]const u8 = "trace.json",
    event_capacity: u32 = 65536,
    thread_capacity: u32 = 64,

    pub const ranges = .{ .event_capacity = .{ 2, std.math.maxInt(u32) }, .thread_capacity = .{ 1, 65536 } };
};

export fn ke_profiler_trace_create(io: ?*Io, settings: ?*abi_settings.c.ke_settings, out_profiler: ?*pf.ke_profiler_handle) callconv(.c) Result {
    const out = out_profiler orelse return R.code(error.InvalidArgument);
    out.* = std.mem.zeroes(pf.ke_profiler_handle);
    out.* = create(io, settings) catch |err| {
        log.warn("creating the profiler failed: {t}", .{err});
        return R.code(err);
    };
    return R.ok;
}

fn create(io_in: ?*Io, settings: ?*abi_settings.c.ke_settings) R.Error!pf.ke_profiler_handle {
    const io = io_in orelse return error.InvalidArgument;
    const values = try settings_schema.read(Settings, settings orelse return error.InvalidArgument);
    const s = heap.gpa.create(State) catch return error.OutOfMemory;
    errdefer heap.gpa.destroy(s);
    const path = heap.gpa.dupeZ(u8, values.path) catch return error.OutOfMemory;
    errdefer heap.gpa.free(path);
    const owners = heap.gpa.alloc(std.atomic.Value(usize), values.thread_capacity) catch return error.OutOfMemory;
    errdefer heap.gpa.free(owners);
    const tracks = heap.gpa.alloc(Track, values.thread_capacity) catch return error.OutOfMemory;
    @memset(owners, .init(0));
    @memset(tracks, .{});
    s.* = .{
        .api = .{ .handle = s, .zone_begin = zoneBegin, .zone_end = zoneEnd, .frame_mark = frameMark, .plot = plot, .duration = duration },
        .io = io,
        .threaded = .init_single_threaded,
        .start = undefined,
        .path = path,
        .event_capacity = values.event_capacity,
        .owners = owners,
        .tracks = tracks,
    };
    s.start = std.Io.Clock.awake.now(s.threaded.io());
    return .{ .ref = &s.api, .destroy = destroy };
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_profiler_trace_create, .{ .name = "profiler_trace", .slots = &.{"io"}, .set_log = @ptrCast(&@import("log").Destination("ke_diagnostics_trace").setLogCallback) }),
};

/// The library's parts.
export fn ke_diagnostics_trace_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

const testing = std.testing;
const IoSub = @import("zsub").For(Io);

var request_token: u8 = 0;
var written: ?[]u8 = null;
var written_path: [64]u8 = undefined;
var written_path_len: usize = 0;

fn keepFile(args: IoSub.Args(.write_file)) Result {
    const path = std.mem.span(args[1].?);
    @memcpy(written_path[0..path.len], path);
    written_path_len = path.len;
    written = testing.allocator.dupe(u8, @as([*]const u8, @ptrCast(args[2].?))[0..args[3]]) catch return R.code(error.OutOfMemory);
    args[4].?.* = @ptrCast(&request_token);
    return R.ok;
}

const TraceEvent = struct {
    name: []const u8,
    ph: []const u8,
    tid: u32,
    ts: f64 = 0,
    dur: f64 = 0,
    args: struct { name: []const u8 = "", value: f64 = 0 } = .{},
};

const Trace = struct { traceEvents: []const TraceEvent };

const Rig = struct {
    io: IoSub,
    handle: pf.ke_profiler_handle,

    fn init(self: *Rig, pairs: []const settings_schema.Pair) !void {
        written = null;
        try self.io.init();
        errdefer self.io.deinit();
        _ = self.io.when(.write_file).does(keepFile);
        _ = self.io.when(.wait).returns(R.ok);
        var settings = settings_schema.Fixed.init(pairs);
        try R.check(ke_profiler_trace_create(self.io.api(), &settings.api, &self.handle));
    }

    fn profiler(self: *Rig) *pf.ke_profiler {
        return self.handle.ref.?;
    }

    /// Destroys the profiler and reads the trace it wrote, without the events that name its threads.
    fn finish(self: *Rig, arena: std.mem.Allocator) ![]const TraceEvent {
        self.handle.destroy.?(self.handle.ref);
        const trace = try std.json.parseFromSliceLeaky(Trace, arena, written.?, .{ .ignore_unknown_fields = true });
        var events: std.ArrayList(TraceEvent) = .empty;
        for (trace.traceEvents) |event| if (event.ph[0] != 'M') try events.append(arena, event);
        return events.items;
    }

    fn deinit(self: *Rig) void {
        if (written) |bytes| testing.allocator.free(bytes);
        self.io.deinit();
    }
};

test "zones are written nested, in the order the thread opened and closed them, to the path of the settings" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var rig: Rig = undefined;
    try rig.init(&.{.{ .key = "path", .value = .{ .string = "logs/run.json" } }});
    defer rig.deinit();
    const p = rig.profiler();
    try R.check(p.zone_begin.?(p, "up\"date"));
    try R.check(p.zone_begin.?(p, "physics"));
    try R.check(p.zone_end.?(p));
    try R.check(p.zone_end.?(p));
    const events = try rig.finish(arena.allocator());
    try testing.expectEqualStrings("logs/run.json", written_path[0..written_path_len]);
    try testing.expectEqual(@as(usize, 4), events.len);
    for ("BBEE", events) |phase, event| try testing.expectEqual(phase, event.ph[0]);
    try testing.expectEqualStrings("up\"date", events[0].name);
    try testing.expectEqualStrings("physics", events[1].name);
    for (events[0..3], events[1..]) |earlier, later| try testing.expect(earlier.ts <= later.ts);
}

test "a frame mark, a plot and a duration are written, the duration ending when it was recorded and apart from the zones" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var rig: Rig = undefined;
    try rig.init(&.{});
    defer rig.deinit();
    const p = rig.profiler();
    try R.check(p.frame_mark.?(p));
    try R.check(p.plot.?(p, "entities", 12.5));
    try R.check(p.duration.?(p, "gbuffer", 0));
    try R.check(p.duration.?(p, "since forever", 1e300));
    const events = try rig.finish(arena.allocator());
    try testing.expectEqualStrings("trace.json", written_path[0..written_path_len]);
    for ("iCXX", events) |phase, event| try testing.expectEqual(phase, event.ph[0]);
    try testing.expectEqual(@as(f64, 12.5), events[1].args.value);
    try testing.expectEqual(@as(f64, 0), events[2].dur);
    try testing.expectEqual(@as(f64, 0), events[3].ts);
    try testing.expect(events[3].dur >= events[2].ts);
    try testing.expect(events[2].tid != events[0].tid);
}

test "a full buffer refuses new events and still takes the end of every open zone" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var rig: Rig = undefined;
    try rig.init(&.{.{ .key = "event_capacity", .value = .{ .int = 5 } }});
    defer rig.deinit();
    const p = rig.profiler();
    try R.check(p.zone_begin.?(p, "a"));
    try R.check(p.zone_begin.?(p, "b"));
    try testing.expectError(error.OutOfMemory, R.check(p.zone_begin.?(p, "c")));
    try R.check(p.frame_mark.?(p));
    try testing.expectError(error.OutOfMemory, R.check(p.frame_mark.?(p)));
    try R.check(p.zone_end.?(p));
    try R.check(p.zone_end.?(p));
    const events = try rig.finish(arena.allocator());
    for ("BBiEE", events) |phase, event| try testing.expectEqual(phase, event.ph[0]);
}

const Recorder = struct {
    profiler: *pf.ke_profiler,
    code: Result = 0,

    fn run(self: *Recorder) void {
        for (0..200) |_| {
            self.code = self.profiler.zone_begin.?(self.profiler, "work");
            if (self.code != R.ok) return;
            self.code = self.profiler.zone_end.?(self.profiler);
            if (self.code != R.ok) return;
        }
    }
};

test "threads recording at once each keep a track, and one past the capacity is not supported" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var rig: Rig = undefined;
    try rig.init(&.{.{ .key = "thread_capacity", .value = .{ .int = 3 } }});
    defer rig.deinit();
    const p = rig.profiler();
    var recorders: [3]Recorder = @splat(.{ .profiler = p });
    var threads: [3]std.Thread = undefined;
    const s = try stateOf(p);
    s.owners[2].store(std.math.maxInt(usize), .release);
    for (threads[0..2], recorders[0..2]) |*t, *r| t.* = try std.Thread.spawn(.{}, Recorder.run, .{r});
    for (threads[0..2]) |t| t.join();
    for (recorders[0..2]) |r| try R.check(r.code);
    s.owners[0].store(std.math.maxInt(usize), .release);
    s.owners[1].store(std.math.maxInt(usize), .release);
    threads[2] = try std.Thread.spawn(.{}, Recorder.run, .{&recorders[2]});
    threads[2].join();
    try testing.expectError(error.NotSupported, R.check(recorders[2].code));

    const events = try rig.finish(arena.allocator());
    try testing.expectEqual(@as(usize, 800), events.len);
}

test "closing a zone with none open, a missing name and a negative duration are refused as invalid" {
    var rig: Rig = undefined;
    try rig.init(&.{});
    defer rig.deinit();
    defer rig.handle.destroy.?(rig.handle.ref);
    const p = rig.profiler();
    try testing.expectError(error.InvalidArgument, R.check(p.zone_end.?(p)));
    try testing.expectError(error.InvalidArgument, R.check(p.zone_begin.?(p, null)));
    try testing.expectError(error.InvalidArgument, R.check(p.plot.?(p, null, 1)));
    try testing.expectError(error.InvalidArgument, R.check(p.duration.?(p, "gpu", -1)));
    try testing.expectError(error.InvalidArgument, R.check(p.duration.?(p, "gpu", std.math.nan(f64))));
    try testing.expectError(error.InvalidArgument, R.check(zoneBegin(null, "a")));
}

test "a trace that cannot be written is still released" {
    var rig: Rig = undefined;
    try rig.init(&.{});
    defer rig.deinit();
    _ = rig.io.when(.wait).returns(R.code(error.NotFound));
    rig.handle.destroy.?(rig.handle.ref);
    try rig.io.received(.wait).times(1);
}

test "a missing io, settings or handle, and a setting out of range, are refused as invalid" {
    var io: IoSub = undefined;
    try io.init();
    defer io.deinit();
    var h: pf.ke_profiler_handle = undefined;
    var none = settings_schema.Fixed.init(&.{});
    var short = settings_schema.Fixed.init(&.{.{ .key = "event_capacity", .value = .{ .int = 1 } }});
    try testing.expectError(error.InvalidArgument, R.check(ke_profiler_trace_create(null, &none.api, &h)));
    try testing.expectError(error.InvalidArgument, R.check(ke_profiler_trace_create(io.api(), null, &h)));
    try testing.expectError(error.InvalidArgument, R.check(ke_profiler_trace_create(io.api(), &none.api, null)));
    try testing.expectError(error.InvalidArgument, R.check(ke_profiler_trace_create(io.api(), &short.api, &h)));
    try testing.expect(h.ref == null and h.destroy == null);
}

test "the library's part is profiler_trace, which needs an io" {
    var count: usize = 0;
    const p = ke_diagnostics_trace_parts(&count).?;
    try testing.expectEqual(@as(usize, 1), count);
    try testing.expectEqualStrings("profiler_trace", std.mem.span(p.name.?));
    try testing.expectEqualStrings("ke_profiler", std.mem.span(p.provides.?.*.?));
    try testing.expectEqual(@as(usize, 1), p.slot_count);
}

test "recording and writing a trace leaves no block allocated" {
    var rig: Rig = undefined;
    try rig.init(&.{});
    const p = rig.profiler();
    try R.check(p.zone_begin.?(p, "left open"));
    rig.handle.destroy.?(rig.handle.ref);
    rig.deinit();
    try heap.expectNoLeaks();
}
