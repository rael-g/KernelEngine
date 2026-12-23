const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const abi = b.addModule("abi", .{ .root_source_file = b.path("assembly_default_factory.zig") });
    abi.addImport("assembly", b.dependency("abi_assembly", .{}).module("abi"));
    abi.addImport("configuration", b.dependency("abi_configuration", .{}).module("abi"));
    abi.addImport("logger", b.dependency("abi_logger", .{}).module("abi"));
    abi.addImport("result", b.dependency("abi_result", .{}).module("abi"));

    const headers = b.addWriteFiles().add("layout.h",
        \\#include <kernel_engine/assembly/default/assembly_default_create.h>
        \\#include <kernel_engine/assembly/default/assembly_default_log.h>
    );
    const translated = b.addTranslateC(.{ .root_source_file = headers, .target = target, .optimize = optimize });
    translated.addIncludePath(b.path("../../../../c/api/assembly"));
    translated.addIncludePath(b.path("../include"));
    translated.addIncludePath(b.path("../../../common/include"));
    translated.addIncludePath(b.path("../../../../c/data/tasks"));
    translated.addIncludePath(b.path("../../../../c/api/configuration"));
    translated.addIncludePath(b.path("../../../../c/data/logger"));
    translated.addIncludePath(b.path("../../../../c/data/assembly"));
    translated.addIncludePath(b.path("../../../../c/data/result"));
    translated.addIncludePath(b.path("../../../../c/data/configuration"));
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
    tests.root_module.addIncludePath(b.path("../../../../c/api/assembly"));
    tests.root_module.addIncludePath(b.path("../include"));
    tests.root_module.addIncludePath(b.path("../../../common/include"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/tasks"));
    tests.root_module.addIncludePath(b.path("../../../../c/api/configuration"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/logger"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/assembly"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/result"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/configuration"));
    b.step("test", "Check the assembly_default_factory ABI against its headers").dependOn(&b.addRunArtifact(tests).step);
}
