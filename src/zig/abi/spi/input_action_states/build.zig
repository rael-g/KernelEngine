const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const abi = b.addModule("abi", .{ .root_source_file = b.path("input_action_states.zig") });
    abi.addImport("input", b.dependency("abi_input", .{}).module("abi"));
    abi.addImport("result", b.dependency("abi_result", .{}).module("abi"));

    const headers = b.addWriteFiles().add("layout.h",
        \\#include <kernel_engine/framework/input_action_states.h>
    );
    const translated = b.addTranslateC(.{ .root_source_file = headers, .target = target, .optimize = optimize });
    translated.addIncludePath(b.path("../../../../c/spi/input"));
    translated.addIncludePath(b.path("../../../input/default/include"));
    translated.addIncludePath(b.path("../../../common/include"));
    translated.addIncludePath(b.path("../../../../c/spi/framework"));
    translated.addIncludePath(b.path("../../../../c/data/input"));
    translated.addIncludePath(b.path("../../../../c/data/math"));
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
    tests.root_module.addIncludePath(b.path("../../../../c/spi/input"));
    tests.root_module.addIncludePath(b.path("../../../input/default/include"));
    tests.root_module.addIncludePath(b.path("../../../common/include"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/framework"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/input"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/math"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/result"));
    b.step("test", "Check the input_action_states ABI against its headers").dependOn(&b.addRunArtifact(tests).step);
}
