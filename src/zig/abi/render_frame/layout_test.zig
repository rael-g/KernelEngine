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
    try expectSameLayout(abi.c.ke_render_frame, translated("ke_render_frame"));
    try expectSameLayout(abi.c.ke_render_frame_handle, translated("ke_render_frame_handle"));
    if (@hasDecl(c, "ke_component_id")) try expectSameLayout(abi.c.ke_component_id, c.ke_component_id);
    if (@hasDecl(c, "ke_entity")) try expectSameLayout(abi.c.ke_entity, c.ke_entity);
    if (@hasDecl(c, "ke_gpu_bind_group")) try expectSameLayout(abi.c.ke_gpu_bind_group, c.ke_gpu_bind_group);
    if (@hasDecl(c, "ke_gpu_bind_group_layout")) try expectSameLayout(abi.c.ke_gpu_bind_group_layout, c.ke_gpu_bind_group_layout);
    if (@hasDecl(c, "ke_gpu_buffer")) try expectSameLayout(abi.c.ke_gpu_buffer, c.ke_gpu_buffer);
    if (@hasDecl(c, "ke_gpu_buffer_mapped_func")) try expectSameLayout(abi.c.ke_gpu_buffer_mapped_func, c.ke_gpu_buffer_mapped_func);
    if (@hasDecl(c, "ke_gpu_buffer_usage")) try expectSameLayout(abi.c.ke_gpu_buffer_usage, c.ke_gpu_buffer_usage);
    if (@hasDecl(c, "ke_gpu_pipeline")) try expectSameLayout(abi.c.ke_gpu_pipeline, c.ke_gpu_pipeline);
    if (@hasDecl(c, "ke_gpu_pipeline_ready_func")) try expectSameLayout(abi.c.ke_gpu_pipeline_ready_func, c.ke_gpu_pipeline_ready_func);
    if (@hasDecl(c, "ke_gpu_queue")) try expectSameLayout(abi.c.ke_gpu_queue, c.ke_gpu_queue);
    if (@hasDecl(c, "ke_gpu_sampler")) try expectSameLayout(abi.c.ke_gpu_sampler, c.ke_gpu_sampler);
    if (@hasDecl(c, "ke_gpu_shader_module")) try expectSameLayout(abi.c.ke_gpu_shader_module, c.ke_gpu_shader_module);
    if (@hasDecl(c, "ke_gpu_shader_stage")) try expectSameLayout(abi.c.ke_gpu_shader_stage, c.ke_gpu_shader_stage);
    if (@hasDecl(c, "ke_gpu_texture")) try expectSameLayout(abi.c.ke_gpu_texture, c.ke_gpu_texture);
    if (@hasDecl(c, "ke_gpu_texture_aspect")) try expectSameLayout(abi.c.ke_gpu_texture_aspect, c.ke_gpu_texture_aspect);
    if (@hasDecl(c, "ke_gpu_texture_usage")) try expectSameLayout(abi.c.ke_gpu_texture_usage, c.ke_gpu_texture_usage);
    if (@hasDecl(c, "ke_gpu_texture_view")) try expectSameLayout(abi.c.ke_gpu_texture_view, c.ke_gpu_texture_view);
    if (@hasDecl(c, "ke_name")) try expectSameLayout(abi.c.ke_name, c.ke_name);
    if (@hasDecl(c, "ke_node_ref")) try expectSameLayout(abi.c.ke_node_ref, c.ke_node_ref);
    if (@hasDecl(c, "ke_render_graph_condition_fn")) try expectSameLayout(abi.c.ke_render_graph_condition_fn, c.ke_render_graph_condition_fn);
    if (@hasDecl(c, "ke_render_graph_export")) try expectSameLayout(abi.c.ke_render_graph_export, c.ke_render_graph_export);
    if (@hasDecl(c, "ke_render_graph_pass")) try expectSameLayout(abi.c.ke_render_graph_pass, c.ke_render_graph_pass);
    if (@hasDecl(c, "ke_render_graph_readback_fn")) try expectSameLayout(abi.c.ke_render_graph_readback_fn, c.ke_render_graph_readback_fn);
    if (@hasDecl(c, "ke_render_graph_record_fn")) try expectSameLayout(abi.c.ke_render_graph_record_fn, c.ke_render_graph_record_fn);
    if (@hasDecl(c, "ke_render_graph_resource")) try expectSameLayout(abi.c.ke_render_graph_resource, c.ke_render_graph_resource);
    if (@hasDecl(c, "ke_text")) try expectSameLayout(abi.c.ke_text, c.ke_text);
}

extern const layout_values: [18]c_ulonglong;

test "every size and offset is the one C computes" {
    @setEvalBranchQuota(100_000_000);
    const expected = [_]usize{
        @sizeOf(abi.c.ke_render_frame),
        @offsetOf(abi.c.ke_render_frame, "handle"),
        @offsetOf(abi.c.ke_render_frame, "frame_cid"),
        @offsetOf(abi.c.ke_render_frame, "graph"),
        @offsetOf(abi.c.ke_render_frame, "live"),
        @offsetOf(abi.c.ke_render_frame, "color"),
        @offsetOf(abi.c.ke_render_frame, "depth"),
        @offsetOf(abi.c.ke_render_frame, "output"),
        @offsetOf(abi.c.ke_render_frame, "claim_output"),
        @offsetOf(abi.c.ke_render_frame, "publish"),
        @offsetOf(abi.c.ke_render_frame, "find"),
        @offsetOf(abi.c.ke_render_frame, "color_format"),
        @offsetOf(abi.c.ke_render_frame, "depth_format"),
        @offsetOf(abi.c.ke_render_frame, "output_format"),
        @sizeOf(abi.c.ke_render_frame_handle),
        @offsetOf(abi.c.ke_render_frame_handle, "ref"),
        @offsetOf(abi.c.ke_render_frame_handle, "destroy"),
    };
    for (expected, 0..) |value, at| try std.testing.expectEqual(layout_values[at], value);
}
