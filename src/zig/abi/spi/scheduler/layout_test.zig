const std = @import("std");
const abi = @import("abi");
const c = @import("c");

fn expectSameLayout(comptime A: type, comptime C: type) !void {
    @setEvalBranchQuota(100_000_000);
    if (@typeInfo(C) == .@"opaque") return;
    try std.testing.expectEqual(@sizeOf(C), @sizeOf(A));
    try std.testing.expectEqual(@alignOf(C), @alignOf(A));
    switch (@typeInfo(A)) {
        .@"struct" => |s| inline for (s.fields) |f| {
            try std.testing.expectEqual(@offsetOf(C, f.name), @offsetOf(A, f.name));
            try expectSameLayout(f.type, @FieldType(C, f.name));
        },
        .@"union" => |u| inline for (u.fields) |f| try expectSameLayout(f.type, @FieldType(C, f.name)),
        else => {},
    }
}

fn translated(comptime name: []const u8) type {
    return if (@hasDecl(c, name)) @field(c, name) else @field(c, "struct_" ++ name);
}

test "every record is laid out as the header lays it out" {
    @setEvalBranchQuota(100_000_000);
    try expectSameLayout(abi.c.ke_scheduler_executable, translated("ke_scheduler_executable"));
    try expectSameLayout(abi.c.ke_scheduler, translated("ke_scheduler"));
    try expectSameLayout(abi.c.ke_scheduler_handle, translated("ke_scheduler_handle"));
    if (@hasDecl(c, "ke_async_fn")) try expectSameLayout(abi.c.ke_async_fn, c.ke_async_fn);
    if (@hasDecl(c, "ke_job_after_fn")) try expectSameLayout(abi.c.ke_job_after_fn, c.ke_job_after_fn);
    if (@hasDecl(c, "ke_job_fn")) try expectSameLayout(abi.c.ke_job_fn, c.ke_job_fn);
    if (@hasDecl(c, "ke_job_range_fn")) try expectSameLayout(abi.c.ke_job_range_fn, c.ke_job_range_fn);
    if (@hasDecl(c, "ke_scheduler_run_fn")) try expectSameLayout(abi.c.ke_scheduler_run_fn, c.ke_scheduler_run_fn);
    if (@hasDecl(c, "ke_settings_key_func")) try expectSameLayout(abi.c.ke_settings_key_func, c.ke_settings_key_func);
}

test "every enum value is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i64, c.KE_SCHEDULER_CADENCE_EVERY_TICK), @as(i64, abi.c.KE_SCHEDULER_CADENCE_EVERY_TICK));
    try std.testing.expectEqual(@as(i64, c.KE_SCHEDULER_CADENCE_FIXED), @as(i64, abi.c.KE_SCHEDULER_CADENCE_FIXED));
    try std.testing.expectEqual(@as(i64, c.KE_SCHEDULER_CADENCE_STARTUP), @as(i64, abi.c.KE_SCHEDULER_CADENCE_STARTUP));
    try std.testing.expectEqual(@as(i64, c.KE_SCHEDULER_CADENCE_SHUTDOWN), @as(i64, abi.c.KE_SCHEDULER_CADENCE_SHUTDOWN));
}

test "every constant is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqualStrings(c.KE_SCHEDULER_SETTING_FIXED_DT, abi.c.KE_SCHEDULER_SETTING_FIXED_DT);
    try std.testing.expectEqualStrings(c.KE_SCHEDULER_SETTING_FIXED_DT_MAX_ACCUM, abi.c.KE_SCHEDULER_SETTING_FIXED_DT_MAX_ACCUM);
}

extern const layout_values: [17]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_scheduler_executable),
        @offsetOf(abi.c.ke_scheduler_executable, "run"),
        @offsetOf(abi.c.ke_scheduler_executable, "user"),
        @sizeOf(abi.c.ke_scheduler),
        @offsetOf(abi.c.ke_scheduler, "handle"),
        @offsetOf(abi.c.ke_scheduler, "add"),
        @offsetOf(abi.c.ke_scheduler, "tick"),
        @offsetOf(abi.c.ke_scheduler, "shutdown"),
        @offsetOf(abi.c.ke_scheduler, "request_exit"),
        @offsetOf(abi.c.ke_scheduler, "exit_requested"),
        @offsetOf(abi.c.ke_scheduler, "sequence"),
        @offsetOf(abi.c.ke_scheduler, "completed_since"),
        @offsetOf(abi.c.ke_scheduler, "fixed_alpha"),
        @sizeOf(abi.c.ke_scheduler_handle),
        @offsetOf(abi.c.ke_scheduler_handle, "ref"),
        @offsetOf(abi.c.ke_scheduler_handle, "destroy"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
