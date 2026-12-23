const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const abi = b.addModule("abi", .{ .root_source_file = b.path("ui_node_types.zig") });
    abi.addImport("node_types", b.dependency("abi_node_types", .{}).module("abi"));
    abi.addImport("render_contract", b.dependency("abi_render_contract", .{}).module("abi"));
    abi.addImport("result", b.dependency("abi_result", .{}).module("abi"));
    abi.addImport("spatial", b.dependency("abi_spatial", .{}).module("abi"));
    abi.addImport("spatial_node_types", b.dependency("abi_spatial_node_types", .{}).module("abi"));
    abi.addImport("ui_components", b.dependency("abi_ui_components", .{}).module("abi"));

    const headers = b.addWriteFiles().add("layout.h",
        \\#include <kernel_engine/render/ui/node_types.h>
    );
    const translated = b.addTranslateC(.{ .root_source_file = headers, .target = target, .optimize = optimize });
    translated.addIncludePath(b.path("../../../../c/data/ecs"));
    translated.addIncludePath(b.path("../../../../c/data/math"));
    translated.addIncludePath(b.path("../../../../c/data/framework"));
    translated.addIncludePath(b.path("../../../../c/api/framework"));
    translated.addIncludePath(b.path("../../../../c/data/render"));
    translated.addIncludePath(b.path("../../../../c/data/asset"));
    translated.addIncludePath(b.path("../../../../c/data/result"));
    translated.addIncludePath(b.path("../../../../c/api/render"));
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
    tests.root_module.addIncludePath(b.path("../../../../c/data/ecs"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/math"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/framework"));
    tests.root_module.addIncludePath(b.path("../../../../c/api/framework"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/render"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/asset"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/result"));
    tests.root_module.addIncludePath(b.path("../../../../c/api/render"));
    b.step("test", "Check the ui_node_types ABI against its headers").dependOn(&b.addRunArtifact(tests).step);
}
