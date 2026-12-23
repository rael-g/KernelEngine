const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const abi = b.addModule("abi", .{ .root_source_file = b.path("framework_factory.zig") });
    abi.addImport("asset_resolver", b.dependency("abi_asset_resolver", .{}).module("abi"));
    abi.addImport("completion", b.dependency("abi_completion", .{}).module("abi"));
    abi.addImport("ecs", b.dependency("abi_ecs", .{}).module("abi"));
    abi.addImport("image_loader", b.dependency("abi_image_loader", .{}).module("abi"));
    abi.addImport("input", b.dependency("abi_input", .{}).module("abi"));
    abi.addImport("input_action_states", b.dependency("abi_input_action_states", .{}).module("abi"));
    abi.addImport("input_actions", b.dependency("abi_input_actions", .{}).module("abi"));
    abi.addImport("io", b.dependency("abi_io", .{}).module("abi"));
    abi.addImport("logger", b.dependency("abi_logger", .{}).module("abi"));
    abi.addImport("node_types", b.dependency("abi_node_types", .{}).module("abi"));
    abi.addImport("nodes", b.dependency("abi_nodes", .{}).module("abi"));
    abi.addImport("part", b.dependency("abi_part", .{}).module("abi"));
    abi.addImport("render", b.dependency("abi_render", .{}).module("abi"));
    abi.addImport("result", b.dependency("abi_result", .{}).module("abi"));
    abi.addImport("scene_files", b.dependency("abi_scene_files", .{}).module("abi"));
    abi.addImport("scene_tree", b.dependency("abi_scene_tree", .{}).module("abi"));
    abi.addImport("schedule", b.dependency("abi_schedule", .{}).module("abi"));
    abi.addImport("scheduler", b.dependency("abi_scheduler", .{}).module("abi"));
    abi.addImport("settings", b.dependency("abi_settings", .{}).module("abi"));
    abi.addImport("text", b.dependency("abi_text", .{}).module("abi"));

    const headers = b.addWriteFiles().add("layout.h",
        \\#include <kernel_engine/framework/asset_resolver_create.h>
        \\#include <kernel_engine/framework/render_assets_create.h>
        \\#include <kernel_engine/framework/framework_log.h>
        \\#include <kernel_engine/framework/input_actions_create.h>
        \\#include <kernel_engine/framework/input_actions_evaluation_create.h>
        \\#include <kernel_engine/framework/scene_hierarchy_create.h>
        \\#include <kernel_engine/framework/scene_tree_create.h>
        \\#include <kernel_engine/framework/node_types_create.h>
        \\#include <kernel_engine/framework/node_types_systems_create.h>
        \\#include <kernel_engine/framework/scene_files_create.h>
        \\#include <kernel_engine/framework/framework_parts.h>
        \\#include <kernel_engine/framework/spatial_nodes_create.h>
    );
    const translated = b.addTranslateC(.{ .root_source_file = headers, .target = target, .optimize = optimize });
    translated.addIncludePath(b.path("../../../c/spi/asset"));
    translated.addIncludePath(b.path("../../../c/spi/tasks"));
    translated.addIncludePath(b.path("../../../c/data/tasks"));
    translated.addIncludePath(b.path("../../../c/spi/ecs"));
    translated.addIncludePath(b.path("../../../c/data/ecs"));
    translated.addIncludePath(b.path("../../../c/spi/io"));
    translated.addIncludePath(b.path("../../../c/data/framework"));
    translated.addIncludePath(b.path("../include"));
    translated.addIncludePath(b.path("../../common/include"));
    translated.addIncludePath(b.path("../../../c/spi/input"));
    translated.addIncludePath(b.path("../../input/default/include"));
    translated.addIncludePath(b.path("../../../c/spi/framework"));
    translated.addIncludePath(b.path("../../../c/api/framework"));
    translated.addIncludePath(b.path("../../../c/data/input"));
    translated.addIncludePath(b.path("../../../c/data/logger"));
    translated.addIncludePath(b.path("../../../c/data/math"));
    translated.addIncludePath(b.path("../../../c/spi/render"));
    translated.addIncludePath(b.path("../../../c/data/assembly"));
    translated.addIncludePath(b.path("../../../c/data/render"));
    translated.addIncludePath(b.path("../../../c/data/asset"));
    translated.addIncludePath(b.path("../../../c/data/result"));
    translated.addIncludePath(b.path("../../../c/spi/scheduling"));
    translated.addIncludePath(b.path("../../scheduling/schedule/include"));
    translated.addIncludePath(b.path("../../scheduling/scheduler/include"));
    translated.addIncludePath(b.path("../../../c/data/configuration"));
    const tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("layout_test.zig"),
        .link_libc = true,
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "abi", .module = abi },
            .{ .name = "c", .module = translated.createModule() },
        },
    }) });
    tests.root_module.addCSourceFile(.{ .file = b.path("layout_values.c") });
    tests.root_module.addIncludePath(b.path("../../../c/spi/asset"));
    tests.root_module.addIncludePath(b.path("../../../c/spi/tasks"));
    tests.root_module.addIncludePath(b.path("../../../c/data/tasks"));
    tests.root_module.addIncludePath(b.path("../../../c/spi/ecs"));
    tests.root_module.addIncludePath(b.path("../../../c/data/ecs"));
    tests.root_module.addIncludePath(b.path("../../../c/spi/io"));
    tests.root_module.addIncludePath(b.path("../../../c/data/framework"));
    tests.root_module.addIncludePath(b.path("../include"));
    tests.root_module.addIncludePath(b.path("../../common/include"));
    tests.root_module.addIncludePath(b.path("../../../c/spi/input"));
    tests.root_module.addIncludePath(b.path("../../input/default/include"));
    tests.root_module.addIncludePath(b.path("../../../c/spi/framework"));
    tests.root_module.addIncludePath(b.path("../../../c/api/framework"));
    tests.root_module.addIncludePath(b.path("../../../c/data/input"));
    tests.root_module.addIncludePath(b.path("../../../c/data/logger"));
    tests.root_module.addIncludePath(b.path("../../../c/data/math"));
    tests.root_module.addIncludePath(b.path("../../../c/spi/render"));
    tests.root_module.addIncludePath(b.path("../../../c/data/assembly"));
    tests.root_module.addIncludePath(b.path("../../../c/data/render"));
    tests.root_module.addIncludePath(b.path("../../../c/data/asset"));
    tests.root_module.addIncludePath(b.path("../../../c/data/result"));
    tests.root_module.addIncludePath(b.path("../../../c/spi/scheduling"));
    tests.root_module.addIncludePath(b.path("../../scheduling/schedule/include"));
    tests.root_module.addIncludePath(b.path("../../scheduling/scheduler/include"));
    tests.root_module.addIncludePath(b.path("../../../c/data/configuration"));
    b.step("test", "Check the framework_factory ABI against its headers").dependOn(&b.addRunArtifact(tests).step);
}
