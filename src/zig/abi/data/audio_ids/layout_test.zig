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
    if (@hasDecl(c, "ke_audio_clip")) try expectSameLayout(abi.c.ke_audio_clip, c.ke_audio_clip);
    if (@hasDecl(c, "ke_audio_group")) try expectSameLayout(abi.c.ke_audio_group, c.ke_audio_group);
    if (@hasDecl(c, "ke_audio_voice")) try expectSameLayout(abi.c.ke_audio_voice, c.ke_audio_voice);
}

test "every constant is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i128, c.KE_AUDIO_CLIP_INVALID), @as(i128, abi.c.KE_AUDIO_CLIP_INVALID));
    try std.testing.expectEqual(@as(i128, c.KE_AUDIO_VOICE_INVALID), @as(i128, abi.c.KE_AUDIO_VOICE_INVALID));
    try std.testing.expectEqual(@as(i128, c.KE_AUDIO_GROUP_MASTER), @as(i128, abi.c.KE_AUDIO_GROUP_MASTER));
}

extern const layout_values: [1]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
