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
    try expectSameLayout(abi.c.ke_audio_voice_desc, translated("ke_audio_voice_desc"));
    try expectSameLayout(abi.c.ke_audio_mixer, translated("ke_audio_mixer"));
    try expectSameLayout(abi.c.ke_audio_mixer_handle, translated("ke_audio_mixer_handle"));
    if (@hasDecl(c, "ke_audio_clip")) try expectSameLayout(abi.c.ke_audio_clip, c.ke_audio_clip);
    if (@hasDecl(c, "ke_audio_group")) try expectSameLayout(abi.c.ke_audio_group, c.ke_audio_group);
    if (@hasDecl(c, "ke_audio_voice")) try expectSameLayout(abi.c.ke_audio_voice, c.ke_audio_voice);
}

extern const layout_values: [30]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_audio_voice_desc),
        @offsetOf(abi.c.ke_audio_voice_desc, "clip"),
        @offsetOf(abi.c.ke_audio_voice_desc, "group"),
        @offsetOf(abi.c.ke_audio_voice_desc, "volume"),
        @offsetOf(abi.c.ke_audio_voice_desc, "pitch"),
        @offsetOf(abi.c.ke_audio_voice_desc, "pan"),
        @offsetOf(abi.c.ke_audio_voice_desc, "delay"),
        @offsetOf(abi.c.ke_audio_voice_desc, "fade_in"),
        @offsetOf(abi.c.ke_audio_voice_desc, "loop"),
        @sizeOf(abi.c.ke_audio_mixer),
        @offsetOf(abi.c.ke_audio_mixer, "handle"),
        @offsetOf(abi.c.ke_audio_mixer, "load_clip"),
        @offsetOf(abi.c.ke_audio_mixer, "unload_clip"),
        @offsetOf(abi.c.ke_audio_mixer, "voice_start"),
        @offsetOf(abi.c.ke_audio_mixer, "voice_stop"),
        @offsetOf(abi.c.ke_audio_mixer, "voice_playing"),
        @offsetOf(abi.c.ke_audio_mixer, "voice_position"),
        @offsetOf(abi.c.ke_audio_mixer, "voice_set_volume"),
        @offsetOf(abi.c.ke_audio_mixer, "voice_set_pitch"),
        @offsetOf(abi.c.ke_audio_mixer, "voice_set_pan"),
        @offsetOf(abi.c.ke_audio_mixer, "voice_set_group"),
        @offsetOf(abi.c.ke_audio_mixer, "group_create"),
        @offsetOf(abi.c.ke_audio_mixer, "group_destroy"),
        @offsetOf(abi.c.ke_audio_mixer, "group_set_parent"),
        @offsetOf(abi.c.ke_audio_mixer, "group_set_volume"),
        @offsetOf(abi.c.ke_audio_mixer, "group_set_muted"),
        @sizeOf(abi.c.ke_audio_mixer_handle),
        @offsetOf(abi.c.ke_audio_mixer_handle, "ref"),
        @offsetOf(abi.c.ke_audio_mixer_handle, "destroy"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
