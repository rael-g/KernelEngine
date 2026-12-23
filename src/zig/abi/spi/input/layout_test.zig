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
    try expectSameLayout(abi.c.ke_input_snapshot, translated("ke_input_snapshot"));
    try expectSameLayout(abi.c.ke_input_event, translated("ke_input_event"));
    try expectSameLayout(abi.c.ke_input, translated("ke_input"));
    try expectSameLayout(abi.c.ke_input_handle, translated("ke_input_handle"));
}

test "every enum value is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i64, c.KE_INPUT_ACTION_RELEASE), @as(i64, abi.c.KE_INPUT_ACTION_RELEASE));
    try std.testing.expectEqual(@as(i64, c.KE_INPUT_ACTION_PRESS), @as(i64, abi.c.KE_INPUT_ACTION_PRESS));
    try std.testing.expectEqual(@as(i64, c.KE_INPUT_EVENT_NONE), @as(i64, abi.c.KE_INPUT_EVENT_NONE));
    try std.testing.expectEqual(@as(i64, c.KE_INPUT_EVENT_KEY_DOWN), @as(i64, abi.c.KE_INPUT_EVENT_KEY_DOWN));
    try std.testing.expectEqual(@as(i64, c.KE_INPUT_EVENT_KEY_UP), @as(i64, abi.c.KE_INPUT_EVENT_KEY_UP));
    try std.testing.expectEqual(@as(i64, c.KE_INPUT_EVENT_MOUSE_BUTTON_DOWN), @as(i64, abi.c.KE_INPUT_EVENT_MOUSE_BUTTON_DOWN));
    try std.testing.expectEqual(@as(i64, c.KE_INPUT_EVENT_MOUSE_BUTTON_UP), @as(i64, abi.c.KE_INPUT_EVENT_MOUSE_BUTTON_UP));
    try std.testing.expectEqual(@as(i64, c.KE_INPUT_EVENT_MOUSE_MOVE), @as(i64, abi.c.KE_INPUT_EVENT_MOUSE_MOVE));
    try std.testing.expectEqual(@as(i64, c.KE_INPUT_EVENT_MOUSE_SCROLL), @as(i64, abi.c.KE_INPUT_EVENT_MOUSE_SCROLL));
}

test "every constant is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i128, c.KE_INPUT_MAX_KEYS), @as(i128, abi.c.KE_INPUT_MAX_KEYS));
    try std.testing.expectEqual(@as(i128, c.KE_INPUT_KEY_WORDS), @as(i128, abi.c.KE_INPUT_KEY_WORDS));
    try std.testing.expectEqual(@as(i128, c.KE_INPUT_MAX_MOUSE_BUTTONS), @as(i128, abi.c.KE_INPUT_MAX_MOUSE_BUTTONS));
}

extern const layout_values: [43]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_input_snapshot),
        @offsetOf(abi.c.ke_input_snapshot, "keys_down"),
        @offsetOf(abi.c.ke_input_snapshot, "keys_pressed"),
        @offsetOf(abi.c.ke_input_snapshot, "keys_released"),
        @offsetOf(abi.c.ke_input_snapshot, "mouse_x"),
        @offsetOf(abi.c.ke_input_snapshot, "mouse_y"),
        @offsetOf(abi.c.ke_input_snapshot, "mouse_dx"),
        @offsetOf(abi.c.ke_input_snapshot, "mouse_dy"),
        @offsetOf(abi.c.ke_input_snapshot, "scroll_dx"),
        @offsetOf(abi.c.ke_input_snapshot, "scroll_dy"),
        @offsetOf(abi.c.ke_input_snapshot, "mouse_buttons_down"),
        @offsetOf(abi.c.ke_input_snapshot, "mouse_buttons_pressed"),
        @offsetOf(abi.c.ke_input_snapshot, "mouse_buttons_released"),
        @offsetOf(abi.c.ke_input_snapshot, "events_dropped"),
        @sizeOf(abi.c.ke_input_event),
        @offsetOf(abi.c.ke_input_event, "kind"),
        @offsetOf(abi.c.ke_input_event, "key"),
        @offsetOf(abi.c.ke_input_event, "button"),
        @offsetOf(abi.c.ke_input_event, "scroll"),
        @offsetOf(abi.c.ke_input_event, "position"),
        @offsetOf(abi.c.ke_input_event, "handled"),
        @sizeOf(abi.c.ke_input),
        @offsetOf(abi.c.ke_input, "handle"),
        @offsetOf(abi.c.ke_input, "update"),
        @offsetOf(abi.c.ke_input, "is_key_pressed"),
        @offsetOf(abi.c.ke_input, "is_key_released"),
        @offsetOf(abi.c.ke_input, "is_key_down"),
        @offsetOf(abi.c.ke_input, "get_snapshot"),
        @offsetOf(abi.c.ke_input, "snapshot_is_key_down"),
        @offsetOf(abi.c.ke_input, "snapshot_is_key_pressed"),
        @offsetOf(abi.c.ke_input, "snapshot_is_key_released"),
        @offsetOf(abi.c.ke_input, "snapshot_is_mouse_button_down"),
        @offsetOf(abi.c.ke_input, "snapshot_is_mouse_button_pressed"),
        @offsetOf(abi.c.ke_input, "snapshot_is_mouse_button_released"),
        @offsetOf(abi.c.ke_input, "drain_events"),
        @offsetOf(abi.c.ke_input, "on_key"),
        @offsetOf(abi.c.ke_input, "on_mouse_move"),
        @offsetOf(abi.c.ke_input, "on_mouse_button"),
        @offsetOf(abi.c.ke_input, "on_mouse_scroll"),
        @sizeOf(abi.c.ke_input_handle),
        @offsetOf(abi.c.ke_input_handle, "ref"),
        @offsetOf(abi.c.ke_input_handle, "destroy"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
