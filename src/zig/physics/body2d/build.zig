const std = @import("std");
const ke_build = @import("ke_build");

pub fn build(b: *std.Build) void {
    _ = ke_build.library(b, .{
        .name = "ke_physics_body2d",
        .root = "src/body2d_module.zig",
        .abi = &.{ "abi_math", "abi_part", "abi_spatial_contract", "abi_physics_contract", "abi_physics_components", "abi_asset_resolver", "abi_ecs", "abi_physics", "abi_physics_body2d_factory", "abi_result", "abi_schedule", "abi_spatial", "abi_physics_node_types", "abi_ecs_components", "abi_node_types", "abi_nodes", "abi_physics_shapes" },
        .common = &.{"heap"},
        .packages = &.{ .{ .name = "node_catalogue", .dependency = "ke_node_catalogue", .module = "node_catalogue" }, .{ .name = "part", .dependency = "ke_part", .module = "part" }, .{ .name = "zsub", .dependency = "zsub", .module = "zsub" } },
        .tests = "Run the body2d module unit tests",
    });
}
