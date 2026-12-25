//! The behaviour every `ke_async` promises, run by the tests of each implementation against a
//! system it creates with a submit_capacity of one.

const std = @import("std");
const abi_async = @import("abi_async");
const abi_completion = @import("abi_completion");
const abi_result = @import("abi_result");

const c = abi_async.c;
const Completion = abi_completion.c.ke_completion;
const Result = abi_result.c.ke_result;
const ok = abi_result.c.KE_OK;
const not_found = abi_result.c.KE_RESULT_NOT_FOUND;
const testing = std.testing;

pub const Create = *const fn () anyerror!c.ke_async_handle;

/// A completion of another origin that the test finishes by hand.
const Foreign = struct {
    api: Completion,
    done: std.atomic.Value(bool) = .init(false),
    result: Result = ok,

    fn init(self: *Foreign) void {
        self.* = .{ .api = .{ .handle = self, .poll = poll, .wait = wait, .release = release } };
    }

    fn complete(self: *Foreign, result: Result) void {
        self.result = result;
        self.done.store(true, .release);
    }

    fn poll(c_in: ?*Completion, out: ?*Result) callconv(.c) bool {
        const self: *Foreign = @ptrCast(@alignCast(c_in.?.handle));
        if (!self.done.load(.acquire)) return false;
        if (out) |o| o.* = self.result;
        return true;
    }

    fn wait(c_in: ?*Completion) callconv(.c) Result {
        const self: *Foreign = @ptrCast(@alignCast(c_in.?.handle));
        while (!self.done.load(.acquire)) std.Thread.yield() catch {};
        return self.result;
    }

    fn release(_: ?*Completion) callconv(.c) void {}
};

const Probe = struct {
    code: Result = ok,
    ran: std.atomic.Value(u32) = .init(0),
    undone: std.atomic.Value(u32) = .init(0),
    status: Result = ok,
    done: ?*Completion = null,
    finished_early: bool = false,
    started: std.atomic.Value(bool) = .init(false),
    saw_cancel: std.atomic.Value(bool) = .init(false),
    deps: [2]Result = .{ ok, ok },
    dep_count: u32 = 0,
};

fn body(data: ?*anyopaque, status: Result, ctx: ?*c.ke_async_ctx, dep_results: ?[*]const Result, dep_count: u32) callconv(.c) Result {
    _ = ctx;
    const p: *Probe = @ptrCast(@alignCast(data.?));
    p.dep_count = dep_count;
    if (p.done) |done| p.finished_early = done.poll.?(done, null);
    if (status != ok) {
        p.status = status;
        _ = p.undone.fetchAdd(1, .acq_rel);
        return ok;
    }
    _ = p.ran.fetchAdd(1, .acq_rel);
    for (0..dep_count) |i| p.deps[i] = dep_results.?[i];
    return p.code;
}

fn untilCancelled(data: ?*anyopaque, status: Result, ctx: ?*c.ke_async_ctx, _: ?[*]const Result, _: u32) callconv(.c) Result {
    const p: *Probe = @ptrCast(@alignCast(data.?));
    if (status != ok) return status;
    p.started.store(true, .release);
    while (!ctx.?.cancelled.?(ctx)) std.Thread.yield() catch {};
    p.saw_cancel.store(true, .release);
    return abi_result.c.KE_RESULT_CANCELLED;
}

fn submit(a: *c.ke_async, f: c.ke_async_fn, probe: *Probe, deps: []const ?*Completion) !*Completion {
    var out: ?*Completion = null;
    try testing.expectEqual(ok, a.submit.?(a, "op", f, probe, deps.ptr, @intCast(deps.len), &out));
    return out.?;
}

fn finish(done: *Completion) Result {
    const r = done.wait.?(done);
    done.release.?(done);
    return r;
}

fn anOperationCarriesWhatItReturned(a: *c.ke_async) !void {
    var p: Probe = .{ .code = not_found };
    try testing.expectEqual(not_found, finish(try submit(a, body, &p, &.{})));
    try testing.expectEqual(@as(u32, 1), p.ran.load(.acquire));
}

fn anOperationSeesWhatItsDependenciesFinishedWith(a: *c.ke_async) !void {
    var first: Probe = .{ .code = not_found };
    var foreign: Foreign = undefined;
    foreign.init();
    const dep = try submit(a, body, &first, &.{});
    var p: Probe = .{};
    const op = try submit(a, body, &p, &.{ dep, &foreign.api });
    a.drain.?(a);
    foreign.complete(ok);
    try testing.expectEqual(ok, finish(op));
    dep.release.?(dep);
    try testing.expectEqual(@as(u32, 2), p.dep_count);
    try testing.expectEqual(not_found, p.deps[0]);
    try testing.expectEqual(ok, p.deps[1]);
}

fn anOperationCancelledBeforeItStartsIsToldSoOnce(a: *c.ke_async) !void {
    var foreign: Foreign = undefined;
    foreign.init();
    var p: Probe = .{};
    const op = try submit(a, body, &p, &.{&foreign.api});
    p.done = op;
    try testing.expectEqual(ok, a.cancel.?(a, op));
    foreign.complete(ok);
    try testing.expectEqual(abi_result.c.KE_RESULT_CANCELLED, finish(op));
    try testing.expectEqual(@as(u32, 0), p.ran.load(.acquire));
    try testing.expectEqual(@as(u32, 1), p.undone.load(.acquire));
    try testing.expectEqual(abi_result.c.KE_RESULT_CANCELLED, p.status);
    try testing.expectEqual(@as(u32, 0), p.dep_count);
    try testing.expect(!p.finished_early);
}

const Canceller = struct { a: *c.ke_async, op: *Completion, probe: *Probe, code: Result = ok };

fn cancelOnceStarted(k: *Canceller) void {
    while (!k.probe.started.load(.acquire)) std.Thread.yield() catch {};
    k.code = k.a.cancel.?(k.a, k.op);
}

fn aRunningOperationSeesTheCancellation(a: *c.ke_async) !void {
    var p: Probe = .{};
    const op = try submit(a, untilCancelled, &p, &.{});
    var k: Canceller = .{ .a = a, .op = op, .probe = &p };
    const t = try std.Thread.spawn(.{}, cancelOnceStarted, .{&k});
    const r = finish(op);
    t.join();
    try testing.expectEqual(ok, k.code);
    try testing.expectEqual(abi_result.c.KE_RESULT_CANCELLED, r);
    try testing.expect(p.saw_cancel.load(.acquire));
}

const Outside = struct { a: *c.ke_async, probe: *Probe, first: ?*Completion = null, codes: [2]Result = .{ ok, ok } };

fn submitTwiceFromOutside(o: *Outside) void {
    var second: ?*Completion = null;
    o.codes[0] = o.a.submit.?(o.a, "outside", body, o.probe, null, 0, &o.first);
    o.codes[1] = o.a.submit.?(o.a, "outside", body, o.probe, null, 0, &second);
}

fn anotherThreadSubmitsUpToTheCapacityBetweenDrains(a: *c.ke_async) !void {
    var p: Probe = .{};
    var o: Outside = .{ .a = a, .probe = &p };
    const t = try std.Thread.spawn(.{}, submitTwiceFromOutside, .{&o});
    t.join();
    try testing.expectEqual(ok, o.codes[0]);
    try testing.expectEqual(abi_result.c.KE_RESULT_OUT_OF_MEMORY, o.codes[1]);
    try testing.expectEqual(ok, finish(o.first.?));
    try testing.expectEqual(@as(u32, 1), p.ran.load(.acquire));
    try testing.expectEqual(@as(u32, 0), p.undone.load(.acquire));
}

fn aCompletionReleasedBeforeItFinishesStillRuns(a: *c.ke_async) !void {
    var foreign: Foreign = undefined;
    foreign.init();
    var p: Probe = .{};
    const early = try submit(a, body, &p, &.{&foreign.api});
    const after = try submit(a, body, &p, &.{early});
    early.release.?(early);
    foreign.complete(ok);
    try testing.expectEqual(ok, finish(after));
    a.drain.?(a);
    try testing.expectEqual(@as(u32, 2), p.ran.load(.acquire));
}

fn invalidArgumentsAreRefused(a: *c.ke_async) !void {
    const invalid = abi_result.c.KE_RESULT_INVALID_ARGUMENT;
    var out: ?*Completion = null;
    var p: Probe = .{};
    try testing.expectEqual(invalid, a.submit.?(null, "", body, &p, null, 0, &out));
    try testing.expectEqual(invalid, a.submit.?(a, "", null, &p, null, 0, &out));
    try testing.expectEqual(invalid, a.submit.?(a, "", body, &p, null, 0, null));
    const deps = [_]?*Completion{null};
    try testing.expectEqual(invalid, a.submit.?(a, "", body, &p, &deps, 1, &out));
    try testing.expect(out == null);
    a.drain.?(a);
    try testing.expectEqual(@as(u32, 0), p.ran.load(.acquire) + p.undone.load(.acquire));
    var foreign: Foreign = undefined;
    foreign.init();
    try testing.expectEqual(invalid, a.cancel.?(a, &foreign.api));
    try testing.expectEqual(invalid, a.cancel.?(a, null));
}

pub const Case = struct { name: []const u8, run: *const fn (*c.ke_async) anyerror!void };

/// Every behaviour, by the sentence that states it.
pub const cases = [_]Case{
    .{ .name = "an operation's completion carries what the operation returned", .run = anOperationCarriesWhatItReturned },
    .{ .name = "an operation sees what each dependency of any origin finished with", .run = anOperationSeesWhatItsDependenciesFinishedWith },
    .{ .name = "an operation cancelled before it starts is told so once, before its completion finishes", .run = anOperationCancelledBeforeItStartsIsToldSoOnce },
    .{ .name = "a running operation sees the cancellation", .run = aRunningOperationSeesTheCancellation },
    .{ .name = "another thread submits up to the capacity between drains", .run = anotherThreadSubmitsUpToTheCapacityBetweenDrains },
    .{ .name = "a completion released before it finishes still runs and frees", .run = aCompletionReleasedBeforeItFinishesStillRuns },
    .{ .name = "invalid arguments are refused and leave no completion", .run = invalidArgumentsAreRefused },
};

/// Destroys a system while an operation waits on another origin, one waits on that one and one submitted
/// from another thread was never linked: each is told once that it is cancelled.
fn destroyingTheSystemTellsWhatStillWaits(create: Create) !void {
    const h = try create();
    const a = h.ref.?;
    var foreign: Foreign = undefined;
    foreign.init();
    var probes = [_]Probe{ .{}, .{}, .{} };
    {
        defer h.destroy.?(h.ref);
        const first = try submit(a, body, &probes[0], &.{&foreign.api});
        const second = try submit(a, body, &probes[1], &.{first});
        first.release.?(first);
        second.release.?(second);
        var o: OutsideWaiting = .{ .a = a, .probe = &probes[2], .dep = &foreign.api };
        const t = try std.Thread.spawn(.{}, submitWaitingFromOutside, .{&o});
        t.join();
        try testing.expectEqual(ok, o.code);
    }
    for (&probes) |*p| {
        try testing.expectEqual(@as(u32, 0), p.ran.load(.acquire));
        try testing.expectEqual(@as(u32, 1), p.undone.load(.acquire));
        try testing.expectEqual(abi_result.c.KE_RESULT_CANCELLED, p.status);
    }
}

const OutsideWaiting = struct { a: *c.ke_async, probe: *Probe, dep: ?*Completion, code: Result = ok };

fn submitWaitingFromOutside(o: *OutsideWaiting) void {
    var out: ?*Completion = null;
    o.code = o.a.submit.?(o.a, "outside", body, o.probe, @ptrCast(&o.dep), 1, &out);
    if (out) |done| done.release.?(done);
}

/// Runs every case on a system of its own, naming the case that failed.
pub fn check(create: Create) !void {
    for (cases) |case| {
        const h = try create();
        defer h.destroy.?(h.ref);
        case.run(h.ref.?) catch |err| {
            std.debug.print("async contract case failed: {s}\n", .{case.name});
            return err;
        };
    }
    destroyingTheSystemTellsWhatStillWaits(create) catch |err| {
        std.debug.print("contract case failed: destroying the system tells what still waits\n", .{});
        return err;
    };
}
