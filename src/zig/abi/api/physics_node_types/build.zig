const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const abi = b.addModule("abi", .{ .root_source_file = b.path("physics_node_types.zig") });
    abi.addImport("node_types", b.dependency("abi_node_types", .{}).module("abi"));
    abi.addImport("physics_components", b.dependency("abi_physics_components", .{}).module("abi"));
    abi.addImport("result", b.dependency("abi_result", .{}).module("abi"));
    abi.addImport("spatial", b.dependency("abi_spatial", .{}).module("abi"));
    abi.addImport("spatial_node_types", b.dependency("abi_spatial_node_types", .{}).module("abi"));

    const headers = b.addWriteFiles().add("layout.h",
        \\#include <kernel_engine/physics/node_types.h>
    );
    const translated = b.addTranslateC(.{ .root_source_file = headers, .target = target, .optimize = optimize });
    translated.addIncludePath(b.path("../../../../c/data/ecs"));
    translated.addIncludePath(b.path("../../../../c/data/math"));
    translated.addIncludePath(b.path("../../../../c/data/framework"));
    translated.addIncludePath(b.path("../../../../c/api/framework"));
    translated.addIncludePath(b.path("../../../../c/data/physics"));
    translated.addIncludePath(b.path("../../../../c/api/physics"));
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
    tests.root_module.addIncludePath(b.path("../../../../c/data/framework"));
    tests.root_module.addIncludePath(b.path("../../../../c/api/framework"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/physics"));
    tests.root_module.addIncludePath(b.path("../../../../c/api/physics"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/result"));
    b.step("test", "Check the physics_node_types ABI against its headers").dependOn(&b.addRunArtifact(tests).step);
}
