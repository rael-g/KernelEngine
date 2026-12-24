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
    try expectSameLayout(abi.c.ke_audio_source, translated("ke_audio_source"));
    try expectSameLayout(abi.c.ke_audio_mixer_group, translated("ke_audio_mixer_group"));
    if (@hasDecl(c, "ke_component_id")) try expectSameLayout(abi.c.ke_component_id, c.ke_component_id);
    if (@hasDecl(c, "ke_entity")) try expectSameLayout(abi.c.ke_entity, c.ke_entity);
    if (@hasDecl(c, "ke_name")) try expectSameLayout(abi.c.ke_name, c.ke_name);
    if (@hasDecl(c, "ke_node_ref")) try expectSameLayout(abi.c.ke_node_ref, c.ke_node_ref);
    if (@hasDecl(c, "ke_text")) try expectSameLayout(abi.c.ke_text, c.ke_text);
}

test "every enum value is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i64, c.KE_AUDIO_RELEASE_KEEP), @as(i64, abi.c.KE_AUDIO_RELEASE_KEEP));
    try std.testing.expectEqual(@as(i64, c.KE_AUDIO_RELEASE_WHEN_DONE), @as(i64, abi.c.KE_AUDIO_RELEASE_WHEN_DONE));
}

test "every constant is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqualStrings(c.KE_AUDIO_EVENT_FINISHED, abi.c.KE_AUDIO_EVENT_FINISHED);
    try std.testing.expectEqualStrings(c.KE_PART_NAME_AUDIO_SOURCE, abi.c.KE_PART_NAME_AUDIO_SOURCE);
    try std.testing.expectEqualStrings(c.KE_PART_NAME_AUDIO_MIXER_GROUP, abi.c.KE_PART_NAME_AUDIO_MIXER_GROUP);
}

extern const layout_values: [12]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_audio_source),
        @offsetOf(abi.c.ke_audio_source, "clip"),
        @offsetOf(abi.c.ke_audio_source, "volume"),
        @offsetOf(abi.c.ke_audio_source, "pitch"),
        @offsetOf(abi.c.ke_audio_source, "playing"),
        @offsetOf(abi.c.ke_audio_source, "mixer_group"),
        @offsetOf(abi.c.ke_audio_source, "release"),
        @sizeOf(abi.c.ke_audio_mixer_group),
        @offsetOf(abi.c.ke_audio_mixer_group, "group"),
        @offsetOf(abi.c.ke_audio_mixer_group, "volume"),
        @offsetOf(abi.c.ke_audio_mixer_group, "muted"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
