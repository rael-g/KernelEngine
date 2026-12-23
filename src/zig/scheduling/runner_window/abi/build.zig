const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const abi = b.addModule("abi", .{ .root_source_file = b.path("runner_window_factory.zig") });
    abi.addImport("completion", b.dependency("abi_completion", .{}).module("abi"));
    abi.addImport("logger", b.dependency("abi_logger", .{}).module("abi"));
    abi.addImport("part", b.dependency("abi_part", .{}).module("abi"));
    abi.addImport("result", b.dependency("abi_result", .{}).module("abi"));
    abi.addImport("runner", b.dependency("abi_runner", .{}).module("abi"));
    abi.addImport("scheduler", b.dependency("abi_scheduler", .{}).module("abi"));
    abi.addImport("window", b.dependency("abi_window", .{}).module("abi"));

    const headers = b.addWriteFiles().add("layout.h",
        \\#include <kernel_engine/runner/window/runner_window_create.h>
        \\#include <kernel_engine/runner/window/runner_window_log.h>
        \\#include <kernel_engine/runner/window/runner_window_parts.h>
    );
    const translated = b.addTranslateC(.{ .root_source_file = headers, .target = target, .optimize = optimize });
    translated.addIncludePath(b.path("../../../../c/spi/tasks"));
    translated.addIncludePath(b.path("../../../../c/data/tasks"));
    translated.addIncludePath(b.path("../../../../c/data/logger"));
    translated.addIncludePath(b.path("../../../../c/data/assembly"));
    translated.addIncludePath(b.path("../../../../c/data/result"));
    translated.addIncludePath(b.path("../../../../c/api/scheduling"));
    translated.addIncludePath(b.path("../include"));
    translated.addIncludePath(b.path("../../../common/include"));
    translated.addIncludePath(b.path("../../../../c/spi/scheduling"));
    translated.addIncludePath(b.path("../../scheduler/include"));
    translated.addIncludePath(b.path("../../../../c/data/configuration"));
    translated.addIncludePath(b.path("../../../../c/spi/window"));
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
    tests.root_module.addIncludePath(b.path("../../../../c/spi/tasks"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/tasks"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/logger"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/assembly"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/result"));
    tests.root_module.addIncludePath(b.path("../../../../c/api/scheduling"));
    tests.root_module.addIncludePath(b.path("../include"));
    tests.root_module.addIncludePath(b.path("../../../common/include"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/scheduling"));
    tests.root_module.addIncludePath(b.path("../../scheduler/include"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/configuration"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/window"));
    b.step("test", "Check the runner_window_factory ABI against its headers").dependOn(&b.addRunArtifact(tests).step);
}
