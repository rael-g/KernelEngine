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
    try expectSameLayout(abi.c.ke_node_component, translated("ke_node_component"));
    try expectSameLayout(abi.c.ke_node_with, translated("ke_node_with"));
    try expectSameLayout(abi.c.ke_event_desc, translated("ke_event_desc"));
    try expectSameLayout(abi.c.ke_action_ref, translated("ke_action_ref"));
    try expectSameLayout(abi.c.ke_node_handler, translated("ke_node_handler"));
    try expectSameLayout(abi.c.ke_node_cursor, translated("ke_node_cursor"));
    try expectSameLayout(abi.c.ke_node_type_desc, translated("ke_node_type_desc"));
    try expectSameLayout(abi.c.ke_scene_slot_component, translated("ke_scene_slot_component"));
    try expectSameLayout(abi.c.ke_node_ctx, translated("ke_node_ctx"));
    try expectSameLayout(abi.c.ke_node_types, translated("ke_node_types"));
    try expectSameLayout(abi.c.ke_node_types_handle, translated("ke_node_types_handle"));
    try expectSameLayout(abi.c.ke_nodes, translated("ke_nodes"));
    try expectSameLayout(abi.c.ke_scene_files, translated("ke_scene_files"));
    try expectSameLayout(abi.c.ke_scene_files_handle, translated("ke_scene_files_handle"));
    if (@hasDecl(c, "ke_component_id")) try expectSameLayout(abi.c.ke_component_id, c.ke_component_id);
    if (@hasDecl(c, "ke_defer_fn")) try expectSameLayout(abi.c.ke_defer_fn, c.ke_defer_fn);
    if (@hasDecl(c, "ke_entity")) try expectSameLayout(abi.c.ke_entity, c.ke_entity);
    if (@hasDecl(c, "ke_event_id")) try expectSameLayout(abi.c.ke_event_id, c.ke_event_id);
    if (@hasDecl(c, "ke_name")) try expectSameLayout(abi.c.ke_name, c.ke_name);
    if (@hasDecl(c, "ke_node_on_fn")) try expectSameLayout(abi.c.ke_node_on_fn, c.ke_node_on_fn);
    if (@hasDecl(c, "ke_node_ready_fn")) try expectSameLayout(abi.c.ke_node_ready_fn, c.ke_node_ready_fn);
    if (@hasDecl(c, "ke_node_ref")) try expectSameLayout(abi.c.ke_node_ref, c.ke_node_ref);
    if (@hasDecl(c, "ke_node_type_id")) try expectSameLayout(abi.c.ke_node_type_id, c.ke_node_type_id);
    if (@hasDecl(c, "ke_node_update_fn")) try expectSameLayout(abi.c.ke_node_update_fn, c.ke_node_update_fn);
    if (@hasDecl(c, "ke_part_id")) try expectSameLayout(abi.c.ke_part_id, c.ke_part_id);
    if (@hasDecl(c, "ke_query_id")) try expectSameLayout(abi.c.ke_query_id, c.ke_query_id);
    if (@hasDecl(c, "ke_removal_tracker")) try expectSameLayout(abi.c.ke_removal_tracker, c.ke_removal_tracker);
    if (@hasDecl(c, "ke_text")) try expectSameLayout(abi.c.ke_text, c.ke_text);
}

test "every enum value is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i64, c.KE_EVENT_ADDRESSED), @as(i64, abi.c.KE_EVENT_ADDRESSED));
    try std.testing.expectEqual(@as(i64, c.KE_EVENT_BROADCAST), @as(i64, abi.c.KE_EVENT_BROADCAST));
}

test "every constant is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i128, c.KE_SCENE_SLOT_MAX_PATH), @as(i128, abi.c.KE_SCENE_SLOT_MAX_PATH));
    try std.testing.expectEqualStrings(c.KE_PART_NAME_SCENE_SLOT, abi.c.KE_PART_NAME_SCENE_SLOT);
}

extern const layout_values: [86]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_node_component),
        @offsetOf(abi.c.ke_node_component, "component"),
        @offsetOf(abi.c.ke_node_component, "data"),
        @offsetOf(abi.c.ke_node_component, "size"),
        @sizeOf(abi.c.ke_node_with),
        @offsetOf(abi.c.ke_node_with, "component"),
        @offsetOf(abi.c.ke_node_with, "initial"),
        @sizeOf(abi.c.ke_event_desc),
        @offsetOf(abi.c.ke_event_desc, "name"),
        @offsetOf(abi.c.ke_event_desc, "size"),
        @offsetOf(abi.c.ke_event_desc, "alignment"),
        @offsetOf(abi.c.ke_event_desc, "form"),
        @sizeOf(abi.c.ke_action_ref),
        @offsetOf(abi.c.ke_action_ref, "name"),
        @sizeOf(abi.c.ke_node_handler),
        @offsetOf(abi.c.ke_node_handler, "event"),
        @offsetOf(abi.c.ke_node_handler, "on"),
        @offsetOf(abi.c.ke_node_handler, "size"),
        @sizeOf(abi.c.ke_node_cursor),
        @offsetOf(abi.c.ke_node_cursor, "self"),
        @offsetOf(abi.c.ke_node_cursor, "fields"),
        @offsetOf(abi.c.ke_node_cursor, "event"),
        @offsetOf(abi.c.ke_node_cursor, "event_type"),
        @sizeOf(abi.c.ke_node_type_desc),
        @offsetOf(abi.c.ke_node_type_desc, "name"),
        @offsetOf(abi.c.ke_node_type_desc, "fields_size"),
        @offsetOf(abi.c.ke_node_type_desc, "fields_alignment"),
        @offsetOf(abi.c.ke_node_type_desc, "fields"),
        @offsetOf(abi.c.ke_node_type_desc, "initial"),
        @offsetOf(abi.c.ke_node_type_desc, "with"),
        @offsetOf(abi.c.ke_node_type_desc, "ready"),
        @offsetOf(abi.c.ke_node_type_desc, "update"),
        @offsetOf(abi.c.ke_node_type_desc, "fixed_update"),
        @offsetOf(abi.c.ke_node_type_desc, "exit"),
        @offsetOf(abi.c.ke_node_type_desc, "handlers"),
        @offsetOf(abi.c.ke_node_type_desc, "user_data"),
        @sizeOf(abi.c.ke_scene_slot_component),
        @offsetOf(abi.c.ke_scene_slot_component, "path"),
        @offsetOf(abi.c.ke_scene_slot_component, "loaded"),
        @sizeOf(abi.c.ke_node_ctx),
        @offsetOf(abi.c.ke_node_ctx, "handle"),
        @offsetOf(abi.c.ke_node_ctx, "next"),
        @offsetOf(abi.c.ke_node_ctx, "part"),
        @offsetOf(abi.c.ke_node_ctx, "set_text"),
        @offsetOf(abi.c.ke_node_ctx, "name"),
        @offsetOf(abi.c.ke_node_ctx, "parent"),
        @offsetOf(abi.c.ke_node_ctx, "child"),
        @offsetOf(abi.c.ke_node_ctx, "first_child"),
        @offsetOf(abi.c.ke_node_ctx, "next_sibling"),
        @offsetOf(abi.c.ke_node_ctx, "axis"),
        @offsetOf(abi.c.ke_node_ctx, "pressed"),
        @offsetOf(abi.c.ke_node_ctx, "spawn"),
        @offsetOf(abi.c.ke_node_ctx, "destroy"),
        @offsetOf(abi.c.ke_node_ctx, "change_scene"),
        @offsetOf(abi.c.ke_node_ctx, "raise"),
        @offsetOf(abi.c.ke_node_ctx, "exit"),
        @offsetOf(abi.c.ke_node_ctx, "find_type"),
        @offsetOf(abi.c.ke_node_ctx, "raise_to"),
        @sizeOf(abi.c.ke_node_types),
        @offsetOf(abi.c.ke_node_types, "handle"),
        @offsetOf(abi.c.ke_node_types, "register_type"),
        @offsetOf(abi.c.ke_node_types, "register_event"),
        @offsetOf(abi.c.ke_node_types, "find_type"),
        @offsetOf(abi.c.ke_node_types, "find_part"),
        @offsetOf(abi.c.ke_node_types, "add_root"),
        @sizeOf(abi.c.ke_node_types_handle),
        @offsetOf(abi.c.ke_node_types_handle, "ref"),
        @offsetOf(abi.c.ke_node_types_handle, "destroy"),
        @sizeOf(abi.c.ke_nodes),
        @offsetOf(abi.c.ke_nodes, "handle"),
        @offsetOf(abi.c.ke_nodes, "commands"),
        @offsetOf(abi.c.ke_nodes, "spawn"),
        @offsetOf(abi.c.ke_nodes, "initial"),
        @offsetOf(abi.c.ke_nodes, "carries"),
        @offsetOf(abi.c.ke_nodes, "handles"),
        @offsetOf(abi.c.ke_nodes, "raise"),
        @offsetOf(abi.c.ke_nodes, "set_text"),
        @offsetOf(abi.c.ke_nodes, "name"),
        @sizeOf(abi.c.ke_scene_files),
        @offsetOf(abi.c.ke_scene_files, "handle"),
        @offsetOf(abi.c.ke_scene_files, "instantiate"),
        @offsetOf(abi.c.ke_scene_files, "open"),
        @sizeOf(abi.c.ke_scene_files_handle),
        @offsetOf(abi.c.ke_scene_files_handle, "ref"),
        @offsetOf(abi.c.ke_scene_files_handle, "destroy"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
