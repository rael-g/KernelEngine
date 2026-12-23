const std = @import("std");
const ke_build = @import("ke_build");

pub fn build(b: *std.Build) void {
    _ = ke_build.library(b, .{
        .name = "ke_framework",
        .root = "src/framework_root.zig",
        .abi = &.{ "abi_framework_components", "abi_completion", "abi_job", "abi_spatial_contract", "abi_scene_tree", "abi_render_material", "abi_render_handles", "abi_mesh_data", "abi_mesh", "abi_input_actions", "abi_settings", "abi_image_loader", "abi_ecs_variant", "abi_asset_resolver", "abi_ecs", "abi_framework_factory", "abi_input", "abi_io", "abi_math", "abi_render", "abi_result", "abi_scheduler", "abi_schedule", "abi_part", "abi_spatial", "abi_text", "abi_spatial_node_types", "abi_ecs_components", "abi_input_action_states", "abi_input_keys", "abi_node_ids", "abi_node_types", "abi_nodes", "abi_scene_files" },
        .common = &.{"heap"},
        .translations = &.{.{ .name = "c", .header = "src/c.h" }},
        .packages = &.{ .{ .name = "node_catalogue", .dependency = "ke_node_catalogue", .module = "node_catalogue" }, .{ .name = "part", .dependency = "ke_part", .module = "part" }, .{ .name = "input_names", .dependency = "ke_input_names", .module = "input_names" }, .{ .name = "pending_reads", .dependency = "ke_io_pending_reads", .module = "pending_reads" }, .{ .name = "settings_schema", .dependency = "ke_settings_schema", .module = "settings_schema" }, .{ .name = "zsub", .dependency = "zsub", .module = "zsub" } },
        .third_party = thirdParty,
        .tests = "Run unit tests",
    });
}

fn thirdParty(b: *std.Build, modules: ke_build.Modules) void {
    const tomlc99_dir = b.option([]const u8, "tomlc99-dir", "dir holding toml.c and toml.h, fetched by the root build.zig.zon") orelse @panic("-Dtomlc99-dir required");
    for (modules.all(b)) |mod| {
        addTomlc99(b, mod, tomlc99_dir);
    }
}

fn addTomlc99(b: *std.Build, mod: *std.Build.Module, dir: []const u8) void {
    mod.addIncludePath(.{ .cwd_relative = dir });
    mod.addCSourceFile(.{
        .file = .{ .cwd_relative = b.pathJoin(&.{ dir, "toml.c" }) },
        .flags = &.{ "-fno-sanitize=undefined", "-Werror", "-Wno-unused-command-line-argument" },
    });
}
