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
    try expectSameLayout(abi.c.ke_debug_style, translated("ke_debug_style"));
    try expectSameLayout(abi.c.ke_debug_draw, translated("ke_debug_draw"));
    try expectSameLayout(abi.c.ke_debug_draw_handle, translated("ke_debug_draw_handle"));
}

test "every enum value is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i64, c.KE_DEBUG_SPACE_WORLD), @as(i64, abi.c.KE_DEBUG_SPACE_WORLD));
    try std.testing.expectEqual(@as(i64, c.KE_DEBUG_SPACE_SCREEN), @as(i64, abi.c.KE_DEBUG_SPACE_SCREEN));
}

extern const layout_values: [16]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_debug_style),
        @offsetOf(abi.c.ke_debug_style, "color"),
        @offsetOf(abi.c.ke_debug_style, "duration"),
        @offsetOf(abi.c.ke_debug_style, "space"),
        @sizeOf(abi.c.ke_debug_draw),
        @offsetOf(abi.c.ke_debug_draw, "handle"),
        @offsetOf(abi.c.ke_debug_draw, "line"),
        @offsetOf(abi.c.ke_debug_draw, "box"),
        @offsetOf(abi.c.ke_debug_draw, "sphere"),
        @offsetOf(abi.c.ke_debug_draw, "capsule"),
        @offsetOf(abi.c.ke_debug_draw, "arrow"),
        @offsetOf(abi.c.ke_debug_draw, "text"),
        @sizeOf(abi.c.ke_debug_draw_handle),
        @offsetOf(abi.c.ke_debug_draw_handle, "ref"),
        @offsetOf(abi.c.ke_debug_draw_handle, "destroy"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
