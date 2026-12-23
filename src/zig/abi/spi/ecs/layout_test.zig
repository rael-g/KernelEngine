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
    try expectSameLayout(abi.c.ke_ecs_query_term, translated("ke_ecs_query_term"));
    try expectSameLayout(abi.c.ke_ecs_query_desc, translated("ke_ecs_query_desc"));
    try expectSameLayout(abi.c.ke_ecs_segment, translated("ke_ecs_segment"));
    try expectSameLayout(abi.c.ke_ecs, translated("ke_ecs"));
    try expectSameLayout(abi.c.ke_ecs_handle, translated("ke_ecs_handle"));
    try expectSameLayout(abi.c.ke_ecs_commands, translated("ke_ecs_commands"));
    if (@hasDecl(c, "ke_component_id")) try expectSameLayout(abi.c.ke_component_id, c.ke_component_id);
    if (@hasDecl(c, "ke_defer_fn")) try expectSameLayout(abi.c.ke_defer_fn, c.ke_defer_fn);
    if (@hasDecl(c, "ke_entity")) try expectSameLayout(abi.c.ke_entity, c.ke_entity);
    if (@hasDecl(c, "ke_name")) try expectSameLayout(abi.c.ke_name, c.ke_name);
    if (@hasDecl(c, "ke_node_ref")) try expectSameLayout(abi.c.ke_node_ref, c.ke_node_ref);
    if (@hasDecl(c, "ke_query_id")) try expectSameLayout(abi.c.ke_query_id, c.ke_query_id);
    if (@hasDecl(c, "ke_removal_tracker")) try expectSameLayout(abi.c.ke_removal_tracker, c.ke_removal_tracker);
    if (@hasDecl(c, "ke_text")) try expectSameLayout(abi.c.ke_text, c.ke_text);
}

test "every enum value is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i64, c.KE_ECS_ACCESS_READ), @as(i64, abi.c.KE_ECS_ACCESS_READ));
    try std.testing.expectEqual(@as(i64, c.KE_ECS_ACCESS_WRITE), @as(i64, abi.c.KE_ECS_ACCESS_WRITE));
}

test "every constant is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i128, c.KE_QUERY_INVALID), @as(i128, abi.c.KE_QUERY_INVALID));
}

extern const layout_values: [57]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_ecs_query_term),
        @offsetOf(abi.c.ke_ecs_query_term, "component"),
        @offsetOf(abi.c.ke_ecs_query_term, "access"),
        @sizeOf(abi.c.ke_ecs_query_desc),
        @offsetOf(abi.c.ke_ecs_query_desc, "terms"),
        @offsetOf(abi.c.ke_ecs_query_desc, "term_count"),
        @offsetOf(abi.c.ke_ecs_query_desc, "with"),
        @offsetOf(abi.c.ke_ecs_query_desc, "with_count"),
        @offsetOf(abi.c.ke_ecs_query_desc, "without"),
        @offsetOf(abi.c.ke_ecs_query_desc, "without_count"),
        @offsetOf(abi.c.ke_ecs_query_desc, "track_changes"),
        @sizeOf(abi.c.ke_ecs_segment),
        @offsetOf(abi.c.ke_ecs_segment, "entities"),
        @offsetOf(abi.c.ke_ecs_segment, "count"),
        @offsetOf(abi.c.ke_ecs_segment, "columns"),
        @offsetOf(abi.c.ke_ecs_segment, "column_count"),
        @offsetOf(abi.c.ke_ecs_segment, "changed"),
        @offsetOf(abi.c.ke_ecs_segment, "matched"),
        @sizeOf(abi.c.ke_ecs),
        @offsetOf(abi.c.ke_ecs, "handle"),
        @offsetOf(abi.c.ke_ecs, "entity_create"),
        @offsetOf(abi.c.ke_ecs, "entity_destroy"),
        @offsetOf(abi.c.ke_ecs, "component_register"),
        @offsetOf(abi.c.ke_ecs, "component_lookup"),
        @offsetOf(abi.c.ke_ecs, "component_meta"),
        @offsetOf(abi.c.ke_ecs, "component_add"),
        @offsetOf(abi.c.ke_ecs, "component_remove"),
        @offsetOf(abi.c.ke_ecs, "component_get"),
        @offsetOf(abi.c.ke_ecs, "component_size"),
        @offsetOf(abi.c.ke_ecs, "component_field_write"),
        @offsetOf(abi.c.ke_ecs, "query_register"),
        @offsetOf(abi.c.ke_ecs, "query_resolve"),
        @offsetOf(abi.c.ke_ecs, "entity_reserve"),
        @offsetOf(abi.c.ke_ecs, "entity_materialize"),
        @offsetOf(abi.c.ke_ecs, "singleton_add"),
        @offsetOf(abi.c.ke_ecs, "singleton_get"),
        @offsetOf(abi.c.ke_ecs, "singleton_remove"),
        @offsetOf(abi.c.ke_ecs, "pair"),
        @offsetOf(abi.c.ke_ecs, "pair_parts"),
        @offsetOf(abi.c.ke_ecs, "removal_track"),
        @offsetOf(abi.c.ke_ecs, "removals"),
        @offsetOf(abi.c.ke_ecs, "entity_components"),
        @offsetOf(abi.c.ke_ecs, "components"),
        @offsetOf(abi.c.ke_ecs, "snapshot"),
        @offsetOf(abi.c.ke_ecs, "restore"),
        @offsetOf(abi.c.ke_ecs, "snapshot_free"),
        @sizeOf(abi.c.ke_ecs_handle),
        @offsetOf(abi.c.ke_ecs_handle, "ref"),
        @offsetOf(abi.c.ke_ecs_handle, "destroy"),
        @sizeOf(abi.c.ke_ecs_commands),
        @offsetOf(abi.c.ke_ecs_commands, "handle"),
        @offsetOf(abi.c.ke_ecs_commands, "spawn"),
        @offsetOf(abi.c.ke_ecs_commands, "attach"),
        @offsetOf(abi.c.ke_ecs_commands, "detach"),
        @offsetOf(abi.c.ke_ecs_commands, "despawn"),
        @offsetOf(abi.c.ke_ecs_commands, "defer"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
