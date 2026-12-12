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
    try expectSameLayout(abi.c.ke_camera, translated("ke_camera"));
    try expectSameLayout(abi.c.ke_directional_light, translated("ke_directional_light"));
    try expectSameLayout(abi.c.ke_point_light, translated("ke_point_light"));
    try expectSameLayout(abi.c.ke_spot_light, translated("ke_spot_light"));
    try expectSameLayout(abi.c.ke_ambient_light, translated("ke_ambient_light"));
    try expectSameLayout(abi.c.ke_skybox, translated("ke_skybox"));
    try expectSameLayout(abi.c.ke_mesh, translated("ke_mesh"));
    try expectSameLayout(abi.c.ke_sprite2d, translated("ke_sprite2d"));
    if (@hasDecl(c, "ke_component_id")) try expectSameLayout(abi.c.ke_component_id, c.ke_component_id);
    if (@hasDecl(c, "ke_entity")) try expectSameLayout(abi.c.ke_entity, c.ke_entity);
    if (@hasDecl(c, "ke_name")) try expectSameLayout(abi.c.ke_name, c.ke_name);
    if (@hasDecl(c, "ke_node_ref")) try expectSameLayout(abi.c.ke_node_ref, c.ke_node_ref);
    if (@hasDecl(c, "ke_text")) try expectSameLayout(abi.c.ke_text, c.ke_text);
}

test "every constant is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_CAMERA, abi.c.KE_COMPONENT_NAME_CAMERA);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_DIRECTIONAL_LIGHT, abi.c.KE_COMPONENT_NAME_DIRECTIONAL_LIGHT);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_POINT_LIGHT, abi.c.KE_COMPONENT_NAME_POINT_LIGHT);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_SPOT_LIGHT, abi.c.KE_COMPONENT_NAME_SPOT_LIGHT);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_AMBIENT_LIGHT, abi.c.KE_COMPONENT_NAME_AMBIENT_LIGHT);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_SKYBOX, abi.c.KE_COMPONENT_NAME_SKYBOX);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_MESH, abi.c.KE_COMPONENT_NAME_MESH);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_SPRITE2D, abi.c.KE_COMPONENT_NAME_SPRITE2D);
}

extern const layout_values: [51]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_camera),
        @offsetOf(abi.c.ke_camera, "fov"),
        @offsetOf(abi.c.ke_camera, "near_plane"),
        @offsetOf(abi.c.ke_camera, "far_plane"),
        @offsetOf(abi.c.ke_camera, "orthographic_size"),
        @offsetOf(abi.c.ke_camera, "orthographic"),
        @offsetOf(abi.c.ke_camera, "cull_mask"),
        @sizeOf(abi.c.ke_directional_light),
        @offsetOf(abi.c.ke_directional_light, "direction"),
        @offsetOf(abi.c.ke_directional_light, "color"),
        @offsetOf(abi.c.ke_directional_light, "intensity"),
        @offsetOf(abi.c.ke_directional_light, "ambient"),
        @sizeOf(abi.c.ke_point_light),
        @offsetOf(abi.c.ke_point_light, "color"),
        @offsetOf(abi.c.ke_point_light, "intensity"),
        @offsetOf(abi.c.ke_point_light, "radius"),
        @sizeOf(abi.c.ke_spot_light),
        @offsetOf(abi.c.ke_spot_light, "direction"),
        @offsetOf(abi.c.ke_spot_light, "color"),
        @offsetOf(abi.c.ke_spot_light, "intensity"),
        @offsetOf(abi.c.ke_spot_light, "range"),
        @offsetOf(abi.c.ke_spot_light, "inner_angle"),
        @offsetOf(abi.c.ke_spot_light, "outer_angle"),
        @sizeOf(abi.c.ke_ambient_light),
        @offsetOf(abi.c.ke_ambient_light, "color"),
        @sizeOf(abi.c.ke_skybox),
        @offsetOf(abi.c.ke_skybox, "cubemap"),
        @sizeOf(abi.c.ke_mesh),
        @offsetOf(abi.c.ke_mesh, "mesh"),
        @offsetOf(abi.c.ke_mesh, "material"),
        @offsetOf(abi.c.ke_mesh, "primitive"),
        @offsetOf(abi.c.ke_mesh, "base_color"),
        @offsetOf(abi.c.ke_mesh, "roughness"),
        @offsetOf(abi.c.ke_mesh, "alpha_mode"),
        @offsetOf(abi.c.ke_mesh, "alpha_cutoff"),
        @offsetOf(abi.c.ke_mesh, "ior"),
        @offsetOf(abi.c.ke_mesh, "distortion_strength"),
        @offsetOf(abi.c.ke_mesh, "layers"),
        @sizeOf(abi.c.ke_sprite2d),
        @offsetOf(abi.c.ke_sprite2d, "texture"),
        @offsetOf(abi.c.ke_sprite2d, "region"),
        @offsetOf(abi.c.ke_sprite2d, "size"),
        @offsetOf(abi.c.ke_sprite2d, "pivot"),
        @offsetOf(abi.c.ke_sprite2d, "flip_h"),
        @offsetOf(abi.c.ke_sprite2d, "flip_v"),
        @offsetOf(abi.c.ke_sprite2d, "color"),
        @offsetOf(abi.c.ke_sprite2d, "alpha_mode"),
        @offsetOf(abi.c.ke_sprite2d, "alpha_cutoff"),
        @offsetOf(abi.c.ke_sprite2d, "texture_handle"),
        @offsetOf(abi.c.ke_sprite2d, "attached"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
