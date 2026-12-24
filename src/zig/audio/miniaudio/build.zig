const std = @import("std");
const ke_build = @import("ke_build");

pub fn build(b: *std.Build) void {
    _ = ke_build.library(b, .{
        .name = "ke_audio_miniaudio",
        .root = "src/audio_miniaudio.zig",
        .abi = &.{ "abi_part", "abi_resource_cache", "abi_audio_device", "abi_audio_ids", "abi_audio_mixer", "abi_io", "abi_resource_cache_default_factory", "abi_result", "abi_settings" },
        .common = &.{"heap"},
        .translations = &.{.{ .name = "c", .header = "src/c.h" }},
        .packages = &.{ .{ .name = "part", .dependency = "ke_part", .module = "part" }, .{ .name = "pending_reads", .dependency = "ke_io_pending_reads", .module = "pending_reads" }, .{ .name = "settings_schema", .dependency = "ke_settings_schema", .module = "settings_schema" }, .{ .name = "zsub", .dependency = "zsub", .module = "zsub" } },
        .third_party = thirdParty,
        .tests = "Run the miniaudio audio unit tests",
    });
}

fn thirdParty(b: *std.Build, modules: ke_build.Modules) void {
    const miniaudio_include = b.option([]const u8, "miniaudio-include", "vcpkg miniaudio.h include dir") orelse @panic("-Dminiaudio-include required");
    const ke_resource_cache_lib_dir = b.option([]const u8, "ke-resource-cache-lib-dir", "dir with ke_resource_cache_default import lib") orelse @panic("-Dke-resource-cache-lib-dir required");
    for (modules.all(b)) |mod| {
        mod.addIncludePath(.{ .cwd_relative = miniaudio_include });
        const implementation = b.addWriteFiles().add("miniaudio_impl.c", "#define STB_VORBIS_HEADER_ONLY\n#include <stb_vorbis.c>\n#define MINIAUDIO_IMPLEMENTATION\n#include <miniaudio.h>\n");
        mod.addCSourceFile(.{ .file = implementation, .flags = &.{ "-fno-sanitize=undefined", "-Werror", "-Wno-unused-command-line-argument" } });
        const vorbis = b.addWriteFiles().add("stb_vorbis_impl.c", "#include <stb_vorbis.c>\n");
        mod.addCSourceFile(.{ .file = vorbis, .flags = &.{ "-fno-sanitize=undefined", "-w" } });
        mod.addLibraryPath(.{ .cwd_relative = ke_resource_cache_lib_dir });
        mod.linkSystemLibrary("ke_resource_cache_default", .{});
        mod.addRPathSpecial("$ORIGIN");
        if (mod.resolved_target.?.result.os.tag == .windows) {
            mod.linkSystemLibrary("winmm", .{});
        }
    }
    for (modules.tests) |mod| mod.addRPath(.{ .cwd_relative = ke_resource_cache_lib_dir });
}
