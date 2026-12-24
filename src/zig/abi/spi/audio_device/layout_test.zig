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
    try expectSameLayout(abi.c.ke_audio_device, translated("ke_audio_device"));
    try expectSameLayout(abi.c.ke_audio_device_handle, translated("ke_audio_device_handle"));
    if (@hasDecl(c, "ke_audio_fill_fn")) try expectSameLayout(abi.c.ke_audio_fill_fn, c.ke_audio_fill_fn);
}

test "every constant is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqualStrings(c.KE_AUDIO_DEVICE_SETTING_CHANNELS, abi.c.KE_AUDIO_DEVICE_SETTING_CHANNELS);
    try std.testing.expectEqualStrings(c.KE_AUDIO_DEVICE_SETTING_SAMPLE_RATE, abi.c.KE_AUDIO_DEVICE_SETTING_SAMPLE_RATE);
}

extern const layout_values: [10]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_audio_device),
        @offsetOf(abi.c.ke_audio_device, "handle"),
        @offsetOf(abi.c.ke_audio_device, "sample_rate"),
        @offsetOf(abi.c.ke_audio_device, "channels"),
        @offsetOf(abi.c.ke_audio_device, "start"),
        @offsetOf(abi.c.ke_audio_device, "stop"),
        @sizeOf(abi.c.ke_audio_device_handle),
        @offsetOf(abi.c.ke_audio_device_handle, "ref"),
        @offsetOf(abi.c.ke_audio_device_handle, "destroy"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
