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
    try expectSameLayout(abi.c.ke_component_field, translated("ke_component_field"));
    try expectSameLayout(abi.c.ke_component_desc, translated("ke_component_desc"));
    try expectSameLayout(abi.c.ke_component_meta, translated("ke_component_meta"));
    if (@hasDecl(c, "ke_component_id")) try expectSameLayout(abi.c.ke_component_id, c.ke_component_id);
    if (@hasDecl(c, "ke_entity")) try expectSameLayout(abi.c.ke_entity, c.ke_entity);
    if (@hasDecl(c, "ke_name")) try expectSameLayout(abi.c.ke_name, c.ke_name);
    if (@hasDecl(c, "ke_node_ref")) try expectSameLayout(abi.c.ke_node_ref, c.ke_node_ref);
    if (@hasDecl(c, "ke_text")) try expectSameLayout(abi.c.ke_text, c.ke_text);
}

test "every constant is the header's value" {
    @setEvalBranchQuota(100_000_000);
    try std.testing.expectEqual(@as(i128, c.KE_ENTITY_INVALID), @as(i128, abi.c.KE_ENTITY_INVALID));
    try std.testing.expectEqual(@as(i128, c.KE_ENTITY_WILDCARD), @as(i128, abi.c.KE_ENTITY_WILDCARD));
    try std.testing.expectEqual(@as(i128, c.KE_COMPONENT_INVALID), @as(i128, abi.c.KE_COMPONENT_INVALID));
}

extern const layout_values: [20]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_component_field),
        @offsetOf(abi.c.ke_component_field, "name"),
        @offsetOf(abi.c.ke_component_field, "type"),
        @offsetOf(abi.c.ke_component_field, "offset"),
        @offsetOf(abi.c.ke_component_field, "size"),
        @offsetOf(abi.c.ke_component_field, "default_value"),
        @offsetOf(abi.c.ke_component_field, "enum_names"),
        @offsetOf(abi.c.ke_component_field, "enum_count"),
        @sizeOf(abi.c.ke_component_desc),
        @offsetOf(abi.c.ke_component_desc, "name"),
        @offsetOf(abi.c.ke_component_desc, "size"),
        @offsetOf(abi.c.ke_component_desc, "alignment"),
        @offsetOf(abi.c.ke_component_desc, "fields"),
        @sizeOf(abi.c.ke_component_meta),
        @offsetOf(abi.c.ke_component_meta, "cid"),
        @offsetOf(abi.c.ke_component_meta, "size"),
        @offsetOf(abi.c.ke_component_meta, "alignment"),
        @offsetOf(abi.c.ke_component_meta, "fields"),
        @offsetOf(abi.c.ke_component_meta, "field_count"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
