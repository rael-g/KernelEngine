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
    try expectSameLayout(abi.c.ke_part_slot, translated("ke_part_slot"));
    try expectSameLayout(abi.c.ke_part_bound, translated("ke_part_bound"));
    try expectSameLayout(abi.c.ke_owner, translated("ke_owner"));
    try expectSameLayout(abi.c.ke_part, translated("ke_part"));
    if (@hasDecl(c, "ke_log_callback")) try expectSameLayout(abi.c.ke_log_callback, c.ke_log_callback);
    if (@hasDecl(c, "ke_settings_key_func")) try expectSameLayout(abi.c.ke_settings_key_func, c.ke_settings_key_func);
}

test "every enum value is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i64, c.KE_PART_CARDINALITY_ONE), @as(i64, abi.c.KE_PART_CARDINALITY_ONE));
    try std.testing.expectEqual(@as(i64, c.KE_PART_CARDINALITY_OPTIONAL), @as(i64, abi.c.KE_PART_CARDINALITY_OPTIONAL));
    try std.testing.expectEqual(@as(i64, c.KE_PART_CARDINALITY_MANY), @as(i64, abi.c.KE_PART_CARDINALITY_MANY));
}

extern const layout_values: [25]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_part_slot),
        @offsetOf(abi.c.ke_part_slot, "name"),
        @offsetOf(abi.c.ke_part_slot, "contract"),
        @offsetOf(abi.c.ke_part_slot, "cardinality"),
        @sizeOf(abi.c.ke_part_bound),
        @offsetOf(abi.c.ke_part_bound, "instances"),
        @offsetOf(abi.c.ke_part_bound, "positions"),
        @offsetOf(abi.c.ke_part_bound, "count"),
        @sizeOf(abi.c.ke_owner),
        @offsetOf(abi.c.ke_owner, "ref"),
        @offsetOf(abi.c.ke_owner, "destroy"),
        @sizeOf(abi.c.ke_part),
        @offsetOf(abi.c.ke_part, "name"),
        @offsetOf(abi.c.ke_part, "provides"),
        @offsetOf(abi.c.ke_part, "provides_count"),
        @offsetOf(abi.c.ke_part, "slots"),
        @offsetOf(abi.c.ke_part, "slot_count"),
        @offsetOf(abi.c.ke_part, "on_demand"),
        @offsetOf(abi.c.ke_part, "user_data"),
        @offsetOf(abi.c.ke_part, "create"),
        @offsetOf(abi.c.ke_part, "provided"),
        @offsetOf(abi.c.ke_part, "ready"),
        @offsetOf(abi.c.ke_part, "pump"),
        @offsetOf(abi.c.ke_part, "set_log"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
