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
    try expectSameLayout(abi.c.ke_native_window, translated("ke_native_window"));
    try expectSameLayout(abi.c.ke_window, translated("ke_window"));
    try expectSameLayout(abi.c.ke_window_handle, translated("ke_window_handle"));
}

test "every enum value is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i64, c.KE_NATIVE_WINDOW_KIND_NONE), @as(i64, abi.c.KE_NATIVE_WINDOW_KIND_NONE));
    try std.testing.expectEqual(@as(i64, c.KE_NATIVE_WINDOW_KIND_WIN32), @as(i64, abi.c.KE_NATIVE_WINDOW_KIND_WIN32));
    try std.testing.expectEqual(@as(i64, c.KE_NATIVE_WINDOW_KIND_XLIB), @as(i64, abi.c.KE_NATIVE_WINDOW_KIND_XLIB));
    try std.testing.expectEqual(@as(i64, c.KE_NATIVE_WINDOW_KIND_WAYLAND), @as(i64, abi.c.KE_NATIVE_WINDOW_KIND_WAYLAND));
    try std.testing.expectEqual(@as(i64, c.KE_NATIVE_WINDOW_KIND_METAL_LAYER), @as(i64, abi.c.KE_NATIVE_WINDOW_KIND_METAL_LAYER));
    try std.testing.expectEqual(@as(i64, c.KE_NATIVE_WINDOW_KIND_ANDROID), @as(i64, abi.c.KE_NATIVE_WINDOW_KIND_ANDROID));
}

test "every constant is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqualStrings(c.KE_WINDOW_SETTING_TITLE, abi.c.KE_WINDOW_SETTING_TITLE);
    try std.testing.expectEqualStrings(c.KE_WINDOW_SETTING_WIDTH, abi.c.KE_WINDOW_SETTING_WIDTH);
    try std.testing.expectEqualStrings(c.KE_WINDOW_SETTING_HEIGHT, abi.c.KE_WINDOW_SETTING_HEIGHT);
    try std.testing.expectEqualStrings(c.KE_WINDOW_SETTING_FULLSCREEN, abi.c.KE_WINDOW_SETTING_FULLSCREEN);
}

extern const layout_values: [14]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_native_window),
        @offsetOf(abi.c.ke_native_window, "kind"),
        @offsetOf(abi.c.ke_native_window, "display"),
        @offsetOf(abi.c.ke_native_window, "window"),
        @sizeOf(abi.c.ke_window),
        @offsetOf(abi.c.ke_window, "handle"),
        @offsetOf(abi.c.ke_window, "should_close"),
        @offsetOf(abi.c.ke_window, "poll_events"),
        @offsetOf(abi.c.ke_window, "get_size"),
        @offsetOf(abi.c.ke_window, "get_native_window"),
        @sizeOf(abi.c.ke_window_handle),
        @offsetOf(abi.c.ke_window_handle, "ref"),
        @offsetOf(abi.c.ke_window_handle, "destroy"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
