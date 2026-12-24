const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const abi = b.addModule("abi", .{ .root_source_file = b.path("audio_miniaudio_factory.zig") });
    abi.addImport("audio_device", b.dependency("abi_audio_device", .{}).module("abi"));
    abi.addImport("audio_mixer", b.dependency("abi_audio_mixer", .{}).module("abi"));
    abi.addImport("io", b.dependency("abi_io", .{}).module("abi"));
    abi.addImport("logger", b.dependency("abi_logger", .{}).module("abi"));
    abi.addImport("part", b.dependency("abi_part", .{}).module("abi"));
    abi.addImport("result", b.dependency("abi_result", .{}).module("abi"));
    abi.addImport("settings", b.dependency("abi_settings", .{}).module("abi"));

    const headers = b.addWriteFiles().add("layout.h",
        \\#include <karnix/audio/miniaudio/audio_miniaudio_log.h>
        \\#include <karnix/audio/miniaudio/audio_mixer_miniaudio_create.h>
        \\#include <karnix/audio/miniaudio/audio_device_miniaudio_create.h>
        \\#include <karnix/audio/miniaudio/audio_miniaudio_parts.h>
    );
    const translated = b.addTranslateC(.{ .root_source_file = headers, .target = target, .optimize = optimize });
    translated.addIncludePath(b.path("../../../../c/spi/audio"));
    translated.addIncludePath(b.path("../../../../c/data/audio"));
    translated.addIncludePath(b.path("../include"));
    translated.addIncludePath(b.path("../../../common/include"));
    translated.addIncludePath(b.path("../../../../c/data/tasks"));
    translated.addIncludePath(b.path("../../../../c/spi/io"));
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
    tests.root_module.addIncludePath(b.path("../../../../c/spi/audio"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/audio"));
    tests.root_module.addIncludePath(b.path("../include"));
    tests.root_module.addIncludePath(b.path("../../../common/include"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/tasks"));
    tests.root_module.addIncludePath(b.path("../../../../c/spi/io"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/logger"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/assembly"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/result"));
    tests.root_module.addIncludePath(b.path("../../../../c/data/configuration"));
    b.step("test", "Check the audio_miniaudio_factory ABI against its headers").dependOn(&b.addRunArtifact(tests).step);
}
