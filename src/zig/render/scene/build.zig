const std = @import("std");
const ke_build = @import("ke_build");

pub fn build(b: *std.Build) void {
    _ = ke_build.library(b, .{
        .name = "ke_render_scene",
        .root = "src/scene_module.zig",
        .abi = &.{ "abi_part", "abi_render_ui", "abi_spatial_contract", "abi_render_contract", "abi_ui_components", "abi_render_handles", "abi_render_material", "abi_mesh", "abi_math", "abi_render_components", "abi_ecs_variant", "abi_asset_resolver", "abi_ecs", "abi_render", "abi_render_scene_factory", "abi_render_ui_factory", "abi_result", "abi_schedule", "abi_extraction", "abi_spatial", "abi_text", "abi_settings", "abi_render_node_types", "abi_ecs_components", "abi_node_types" },
        .common = &.{"heap"},
        .packages = &.{ .{ .name = "node_catalogue", .dependency = "ke_node_catalogue", .module = "node_catalogue" }, .{ .name = "part", .dependency = "ke_part", .module = "part" }, .{ .name = "hooked_systems", .dependency = "ke_hooked_systems", .module = "hooked_systems" }, .{ .name = "settings_schema", .dependency = "ke_settings_schema", .module = "settings_schema" }, .{ .name = "zsub", .dependency = "zsub", .module = "zsub" } },
        .tests = "Run the render scene unit tests",
    });
}
