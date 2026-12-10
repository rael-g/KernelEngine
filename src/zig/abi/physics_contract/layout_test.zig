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
    try expectSameLayout(abi.c.ke_body2d_component, translated("ke_body2d_component"));
    try expectSameLayout(abi.c.ke_collider2d_component, translated("ke_collider2d_component"));
    try expectSameLayout(abi.c.ke_static_body2d_component, translated("ke_static_body2d_component"));
    try expectSameLayout(abi.c.ke_rigidbody2d_component, translated("ke_rigidbody2d_component"));
    try expectSameLayout(abi.c.ke_kinematic_body2d_component, translated("ke_kinematic_body2d_component"));
    try expectSameLayout(abi.c.ke_collision2d, translated("ke_collision2d"));
    try expectSameLayout(abi.c.ke_body2d_runtime_component, translated("ke_body2d_runtime_component"));
    if (@hasDecl(c, "ke_component_id")) try expectSameLayout(abi.c.ke_component_id, c.ke_component_id);
    if (@hasDecl(c, "ke_entity")) try expectSameLayout(abi.c.ke_entity, c.ke_entity);
}

test "every enum value is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i64, c.KE_COLLISION_DETECTION_2D_DISCRETE), @as(i64, abi.c.KE_COLLISION_DETECTION_2D_DISCRETE));
    try std.testing.expectEqual(@as(i64, c.KE_COLLISION_DETECTION_2D_CONTINUOUS), @as(i64, abi.c.KE_COLLISION_DETECTION_2D_CONTINUOUS));
}

test "every constant is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i128, c.KE_PHYSICS_SHAPE_SET_NAME_MAX), @as(i128, abi.c.KE_PHYSICS_SHAPE_SET_NAME_MAX));
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_BODY2D, abi.c.KE_COMPONENT_NAME_BODY2D);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_COLLIDER2D, abi.c.KE_COMPONENT_NAME_COLLIDER2D);
    try std.testing.expectEqualStrings(c.KE_PHYSICS_EVENT_COLLISION_ENTER, abi.c.KE_PHYSICS_EVENT_COLLISION_ENTER);
    try std.testing.expectEqualStrings(c.KE_PHYSICS_EVENT_COLLISION_EXIT, abi.c.KE_PHYSICS_EVENT_COLLISION_EXIT);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_STATIC_BODY2D, abi.c.KE_COMPONENT_NAME_STATIC_BODY2D);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_RIGIDBODY2D, abi.c.KE_COMPONENT_NAME_RIGIDBODY2D);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_KINEMATIC_BODY2D, abi.c.KE_COMPONENT_NAME_KINEMATIC_BODY2D);
    try std.testing.expectEqualStrings(c.KE_COMPONENT_NAME_BODY2D_RUNTIME, abi.c.KE_COMPONENT_NAME_BODY2D_RUNTIME);
}

extern const layout_values: [49]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_body2d_component),
        @offsetOf(abi.c.ke_body2d_component, "type"),
        @offsetOf(abi.c.ke_body2d_component, "velocity"),
        @offsetOf(abi.c.ke_body2d_component, "impulse"),
        @offsetOf(abi.c.ke_body2d_component, "angular_velocity"),
        @offsetOf(abi.c.ke_body2d_component, "gravity_scale"),
        @offsetOf(abi.c.ke_body2d_component, "fixed_rotation"),
        @offsetOf(abi.c.ke_body2d_component, "body"),
        @sizeOf(abi.c.ke_collider2d_component),
        @offsetOf(abi.c.ke_collider2d_component, "kind"),
        @offsetOf(abi.c.ke_collider2d_component, "half_extents"),
        @offsetOf(abi.c.ke_collider2d_component, "radius"),
        @offsetOf(abi.c.ke_collider2d_component, "density"),
        @offsetOf(abi.c.ke_collider2d_component, "friction"),
        @offsetOf(abi.c.ke_collider2d_component, "restitution"),
        @offsetOf(abi.c.ke_collider2d_component, "layer"),
        @offsetOf(abi.c.ke_collider2d_component, "mask"),
        @offsetOf(abi.c.ke_collider2d_component, "attached"),
        @sizeOf(abi.c.ke_static_body2d_component),
        @offsetOf(abi.c.ke_static_body2d_component, "shapes"),
        @offsetOf(abi.c.ke_static_body2d_component, "collision_layer"),
        @offsetOf(abi.c.ke_static_body2d_component, "collision_mask"),
        @sizeOf(abi.c.ke_rigidbody2d_component),
        @offsetOf(abi.c.ke_rigidbody2d_component, "shapes"),
        @offsetOf(abi.c.ke_rigidbody2d_component, "collision_layer"),
        @offsetOf(abi.c.ke_rigidbody2d_component, "collision_mask"),
        @offsetOf(abi.c.ke_rigidbody2d_component, "linear_velocity"),
        @offsetOf(abi.c.ke_rigidbody2d_component, "angular_velocity"),
        @offsetOf(abi.c.ke_rigidbody2d_component, "impulse"),
        @offsetOf(abi.c.ke_rigidbody2d_component, "gravity_scale"),
        @offsetOf(abi.c.ke_rigidbody2d_component, "linear_damping"),
        @offsetOf(abi.c.ke_rigidbody2d_component, "angular_damping"),
        @offsetOf(abi.c.ke_rigidbody2d_component, "freeze_rotation"),
        @offsetOf(abi.c.ke_rigidbody2d_component, "collision_detection"),
        @sizeOf(abi.c.ke_kinematic_body2d_component),
        @offsetOf(abi.c.ke_kinematic_body2d_component, "shapes"),
        @offsetOf(abi.c.ke_kinematic_body2d_component, "collision_layer"),
        @offsetOf(abi.c.ke_kinematic_body2d_component, "collision_mask"),
        @offsetOf(abi.c.ke_kinematic_body2d_component, "linear_velocity"),
        @offsetOf(abi.c.ke_kinematic_body2d_component, "angular_velocity"),
        @sizeOf(abi.c.ke_collision2d),
        @offsetOf(abi.c.ke_collision2d, "other"),
        @offsetOf(abi.c.ke_collision2d, "normal"),
        @offsetOf(abi.c.ke_collision2d, "relative_velocity"),
        @sizeOf(abi.c.ke_body2d_runtime_component),
        @offsetOf(abi.c.ke_body2d_runtime_component, "body"),
        @offsetOf(abi.c.ke_body2d_runtime_component, "set"),
        @offsetOf(abi.c.ke_body2d_runtime_component, "attached"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
