const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const abi = b.addModule("abi", .{ .root_source_file = b.path("render.zig") });
    abi.addImport("ecs_components", b.dependency("abi_ecs_components", .{}).module("abi"));
    abi.addImport("math", b.dependency("abi_math", .{}).module("abi"));
    abi.addImport("mesh", b.dependency("abi_mesh", .{}).module("abi"));
    abi.addImport("render_components", b.dependency("abi_render_components", .{}).module("abi"));
    abi.addImport("render_gpu", b.dependency("abi_render_gpu", .{}).module("abi"));
    abi.addImport("render_handles", b.dependency("abi_render_handles", .{}).module("abi"));
    abi.addImport("render_material", b.dependency("abi_render_material", .{}).module("abi"));
    abi.addImport("result", b.dependency("abi_result", .{}).module("abi"));

    const headers = b.addWriteFiles().add("layout.h",
        \\#include <kernel_engine/render/service/render_service.h>
        \\#include <kernel_engine/render/assets.h>
        \\#include <kernel_engine/render/camera.h>
        \\#include <kernel_engine/render/scene_resolve.h>
        \\#include <kernel_engine/render/resource_groups.h>
    );
    const translated = b.addTranslateC(.{ .root_source_file = headers, .target = target, .optimize = optimize });
    translated.addIncludePath(b.path("../../../../c/data/ecs"));
    translated.addIncludePath(b.path("../../../../c/data/math"));
    translated.addIncludePath(b.path("../../../../c/spi/render"));
    translated.addIncludePath(b.path("../../../../c/data/render"));
    translated.addIncludePath(b.path("../../../../c/data/asset"));
    translated.addIncludePath(b.path("../../../../c/data/result"));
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
    tests.root_module.addIncludePath(b.path("../../../../c/spi/render"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/render"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/asset"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/result"));
    b.step("test", "Check the render ABI against its headers").dependOn(&b.addRunArtifact(tests).step);
}
