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
    try expectSameLayout(abi.c.ke_node_with, translated("ke_node_with"));
    try expectSameLayout(abi.c.ke_event_desc, translated("ke_event_desc"));
    try expectSameLayout(abi.c.ke_action_ref, translated("ke_action_ref"));
    try expectSameLayout(abi.c.ke_node_handler, translated("ke_node_handler"));
    try expectSameLayout(abi.c.ke_node_cursor, translated("ke_node_cursor"));
    try expectSameLayout(abi.c.ke_node_type_desc, translated("ke_node_type_desc"));
    try expectSameLayout(abi.c.ke_node_behaviour_desc, translated("ke_node_behaviour_desc"));
    try expectSameLayout(abi.c.ke_node_each_ctx, translated("ke_node_each_ctx"));
    try expectSameLayout(abi.c.ke_node_ctx, translated("ke_node_ctx"));
    try expectSameLayout(abi.c.ke_node_types, translated("ke_node_types"));
    try expectSameLayout(abi.c.ke_node_types_handle, translated("ke_node_types_handle"));
    if (@hasDecl(c, "ke_component_id")) try expectSameLayout(abi.c.ke_component_id, c.ke_component_id);
    if (@hasDecl(c, "ke_entity")) try expectSameLayout(abi.c.ke_entity, c.ke_entity);
    if (@hasDecl(c, "ke_event_id")) try expectSameLayout(abi.c.ke_event_id, c.ke_event_id);
    if (@hasDecl(c, "ke_name")) try expectSameLayout(abi.c.ke_name, c.ke_name);
    if (@hasDecl(c, "ke_node_each_fn")) try expectSameLayout(abi.c.ke_node_each_fn, c.ke_node_each_fn);
    if (@hasDecl(c, "ke_node_on_fn")) try expectSameLayout(abi.c.ke_node_on_fn, c.ke_node_on_fn);
    if (@hasDecl(c, "ke_node_ready_fn")) try expectSameLayout(abi.c.ke_node_ready_fn, c.ke_node_ready_fn);
    if (@hasDecl(c, "ke_node_ref")) try expectSameLayout(abi.c.ke_node_ref, c.ke_node_ref);
    if (@hasDecl(c, "ke_node_type_id")) try expectSameLayout(abi.c.ke_node_type_id, c.ke_node_type_id);
    if (@hasDecl(c, "ke_node_update_fn")) try expectSameLayout(abi.c.ke_node_update_fn, c.ke_node_update_fn);
    if (@hasDecl(c, "ke_part_id")) try expectSameLayout(abi.c.ke_part_id, c.ke_part_id);
    if (@hasDecl(c, "ke_text")) try expectSameLayout(abi.c.ke_text, c.ke_text);
}

test "every enum value is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i64, c.KE_EVENT_ADDRESSED), @as(i64, abi.c.KE_EVENT_ADDRESSED));
    try std.testing.expectEqual(@as(i64, c.KE_EVENT_BROADCAST), @as(i64, abi.c.KE_EVENT_BROADCAST));
}

extern const layout_values: [74]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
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
        @sizeOf(abi.c.ke_node_behaviour_desc),
        @offsetOf(abi.c.ke_node_behaviour_desc, "name"),
        @offsetOf(abi.c.ke_node_behaviour_desc, "parts"),
        @offsetOf(abi.c.ke_node_behaviour_desc, "update"),
        @offsetOf(abi.c.ke_node_behaviour_desc, "fixed_update"),
        @offsetOf(abi.c.ke_node_behaviour_desc, "handlers"),
        @offsetOf(abi.c.ke_node_behaviour_desc, "user_data"),
        @sizeOf(abi.c.ke_node_each_ctx),
        @offsetOf(abi.c.ke_node_each_ctx, "handle"),
        @offsetOf(abi.c.ke_node_each_ctx, "part"),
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
        @offsetOf(abi.c.ke_node_ctx, "parallel_for"),
        @sizeOf(abi.c.ke_node_types),
        @offsetOf(abi.c.ke_node_types, "handle"),
        @offsetOf(abi.c.ke_node_types, "register_type"),
        @offsetOf(abi.c.ke_node_types, "register_behaviour"),
        @offsetOf(abi.c.ke_node_types, "register_event"),
        @offsetOf(abi.c.ke_node_types, "find_type"),
        @offsetOf(abi.c.ke_node_types, "find_part"),
        @offsetOf(abi.c.ke_node_types, "add_root"),
        @sizeOf(abi.c.ke_node_types_handle),
        @offsetOf(abi.c.ke_node_types_handle, "ref"),
        @offsetOf(abi.c.ke_node_types_handle, "destroy"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
