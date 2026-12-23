const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const abi = b.addModule("abi", .{ .root_source_file = b.path("diagnostics_physics_factory.zig") });
    abi.addImport("debug_draw", b.dependency("abi_debug_draw", .{}).module("abi"));
    abi.addImport("ecs", b.dependency("abi_ecs", .{}).module("abi"));
    abi.addImport("logger", b.dependency("abi_logger", .{}).module("abi"));
    abi.addImport("part", b.dependency("abi_part", .{}).module("abi"));
    abi.addImport("physics", b.dependency("abi_physics", .{}).module("abi"));
    abi.addImport("result", b.dependency("abi_result", .{}).module("abi"));
    abi.addImport("schedule", b.dependency("abi_schedule", .{}).module("abi"));
    abi.addImport("settings", b.dependency("abi_settings", .{}).module("abi"));

    const headers = b.addWriteFiles().add("layout.h",
        \\#include <karnix/diagnostics/physics/diagnostics_physics_create.h>
        \\#include <karnix/diagnostics/physics/diagnostics_physics_parts.h>
        \\#include <karnix/diagnostics/physics/diagnostics_physics_log.h>
    );
    const translated = b.addTranslateC(.{ .root_source_file = headers, .target = target, .optimize = optimize });
    translated.addIncludePath(b.path("../../../../c/data/tasks"));
    translated.addIncludePath(b.path("../../../../c/api/diagnostics"));
    translated.addIncludePath(b.path("../include"));
    translated.addIncludePath(b.path("../../../common/include"));
    translated.addIncludePath(b.path("../../../../c/spi/ecs"));
    translated.addIncludePath(b.path("../../../../c/data/ecs"));
    translated.addIncludePath(b.path("../../../../c/spi/tasks"));
    translated.addIncludePath(b.path("../../../../c/data/logger"));
    translated.addIncludePath(b.path("../../../../c/data/math"));
    translated.addIncludePath(b.path("../../../../c/data/assembly"));
    translated.addIncludePath(b.path("../../../../c/spi/physics"));
    translated.addIncludePath(b.path("../../../../c/data/physics"));
    translated.addIncludePath(b.path("../../../../c/data/result"));
    translated.addIncludePath(b.path("../../../../c/spi/scheduling"));
    translated.addIncludePath(b.path("../../../scheduling/schedule/include"));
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
    tests.root_module.addIncludePath(b.path("../../../../c/data/tasks"));
    tests.root_module.addIncludePath(b.path("../../../../c/api/diagnostics"));
    tests.root_module.addIncludePath(b.path("../include"));
    tests.root_module.addIncludePath(b.path("../../../common/include"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/ecs"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/ecs"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/tasks"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/logger"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/math"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/assembly"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/physics"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/physics"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/result"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/scheduling"));
    tests.root_module.addIncludePath(b.path("../../../scheduling/schedule/include"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/configuration"));
    b.step("test", "Check the diagnostics_physics_factory ABI against its headers").dependOn(&b.addRunArtifact(tests).step);
}
