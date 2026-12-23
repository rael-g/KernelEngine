const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const abi = b.addModule("abi", .{ .root_source_file = b.path("render_ui_factory.zig") });
    abi.addImport("ecs", b.dependency("abi_ecs", .{}).module("abi"));
    abi.addImport("ecs_components", b.dependency("abi_ecs_components", .{}).module("abi"));
    abi.addImport("extraction", b.dependency("abi_extraction", .{}).module("abi"));
    abi.addImport("logger", b.dependency("abi_logger", .{}).module("abi"));
    abi.addImport("node_types", b.dependency("abi_node_types", .{}).module("abi"));
    abi.addImport("part", b.dependency("abi_part", .{}).module("abi"));
    abi.addImport("render", b.dependency("abi_render", .{}).module("abi"));
    abi.addImport("render_frame", b.dependency("abi_render_frame", .{}).module("abi"));
    abi.addImport("render_gpu", b.dependency("abi_render_gpu", .{}).module("abi"));
    abi.addImport("render_graph", b.dependency("abi_render_graph", .{}).module("abi"));
    abi.addImport("render_handles", b.dependency("abi_render_handles", .{}).module("abi"));
    abi.addImport("render_ui", b.dependency("abi_render_ui", .{}).module("abi"));
    abi.addImport("result", b.dependency("abi_result", .{}).module("abi"));
    abi.addImport("schedule", b.dependency("abi_schedule", .{}).module("abi"));
    abi.addImport("ui_components", b.dependency("abi_ui_components", .{}).module("abi"));

    const headers = b.addWriteFiles().add("layout.h",
        \\#include <kernel_engine/render/ui/render_ui_log.h>
        \\#include <kernel_engine/render/ui/ui_create.h>
        \\#include <kernel_engine/render/ui/ui_systems_create.h>
        \\#include <kernel_engine/render/ui/render_ui_parts.h>
        \\#include <kernel_engine/render/ui/ui_nodes_create.h>
    );
    const translated = b.addTranslateC(.{ .root_source_file = headers, .target = target, .optimize = optimize });
    translated.addIncludePath(b.path("../../../../c/data/tasks"));
    translated.addIncludePath(b.path("../../../../c/spi/ecs"));
    translated.addIncludePath(b.path("../../../../c/data/ecs"));
    translated.addIncludePath(b.path("../../../../c/spi/render"));
    translated.addIncludePath(b.path("../../../../c/spi/tasks"));
    translated.addIncludePath(b.path("../../../../c/data/logger"));
    translated.addIncludePath(b.path("../../../../c/data/math"));
    translated.addIncludePath(b.path("../../../../c/data/framework"));
    translated.addIncludePath(b.path("../../../../c/api/framework"));
    translated.addIncludePath(b.path("../../../../c/data/assembly"));
    translated.addIncludePath(b.path("../../../../c/data/render"));
    translated.addIncludePath(b.path("../../../../c/data/asset"));
    translated.addIncludePath(b.path("../include"));
    translated.addIncludePath(b.path("../../../common/include"));
    translated.addIncludePath(b.path("../../../../c/data/result"));
    translated.addIncludePath(b.path("../../../../c/spi/scheduling"));
    translated.addIncludePath(b.path("../../../scheduling/schedule/include"));
    translated.addIncludePath(b.path("../../../../c/data/configuration"));
    translated.addIncludePath(b.path("../../../../c/spi/asset"));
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
    tests.root_module.addIncludePath(b.path("../../../../c/data/tasks"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/ecs"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/ecs"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/render"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/tasks"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/logger"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/math"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/framework"));
    tests.root_module.addIncludePath(b.path("../../../../c/api/framework"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/assembly"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/render"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/asset"));
    tests.root_module.addIncludePath(b.path("../include"));
    tests.root_module.addIncludePath(b.path("../../../common/include"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/result"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/scheduling"));
    tests.root_module.addIncludePath(b.path("../../../scheduling/schedule/include"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/configuration"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/asset"));
    b.step("test", "Check the render_ui_factory ABI against its headers").dependOn(&b.addRunArtifact(tests).step);
}
