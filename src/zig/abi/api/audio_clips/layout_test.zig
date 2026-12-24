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
    try expectSameLayout(abi.c.ke_audio_clip_desc, translated("ke_audio_clip_desc"));
    try expectSameLayout(abi.c.ke_audio_clips, translated("ke_audio_clips"));
    try expectSameLayout(abi.c.ke_audio_clips_handle, translated("ke_audio_clips_handle"));
}

extern const layout_values: [16]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_audio_clip_desc),
        @offsetOf(abi.c.ke_audio_clip_desc, "files"),
        @offsetOf(abi.c.ke_audio_clip_desc, "file_count"),
        @offsetOf(abi.c.ke_audio_clip_desc, "volume_min"),
        @offsetOf(abi.c.ke_audio_clip_desc, "volume_max"),
        @offsetOf(abi.c.ke_audio_clip_desc, "pitch_min"),
        @offsetOf(abi.c.ke_audio_clip_desc, "pitch_max"),
        @offsetOf(abi.c.ke_audio_clip_desc, "loop"),
        @sizeOf(abi.c.ke_audio_clips),
        @offsetOf(abi.c.ke_audio_clips, "handle"),
        @offsetOf(abi.c.ke_audio_clips, "create"),
        @offsetOf(abi.c.ke_audio_clips, "remove"),
        @sizeOf(abi.c.ke_audio_clips_handle),
        @offsetOf(abi.c.ke_audio_clips_handle, "ref"),
        @offsetOf(abi.c.ke_audio_clips_handle, "destroy"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
