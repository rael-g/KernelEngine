const std = @import("std");
const ke_build = @import("ke_build");

pub fn build(b: *std.Build) void {
    _ = ke_build.library(b, .{
        .name = "ke_asset_stb_image",
        .root = "src/stb_image_loader.zig",
        .abi = &.{ "abi_part", "abi_mesh_data", "abi_image_loader", "abi_asset_stb_image_factory", "abi_io", "abi_result" },
        .common = &.{"heap"},
        .packages = &.{ .{ .name = "part", .dependency = "ke_part", .module = "part" }, .{ .name = "pending_reads", .dependency = "ke_io_pending_reads", .module = "pending_reads" }, .{ .name = "zsub", .dependency = "zsub", .module = "zsub" } },
        .translations = &.{.{ .name = "c", .header = "src/c.h" }},
        .third_party = thirdParty,
        .tests = "Run the stb_image loader unit tests",
    });
}

fn thirdParty(b: *std.Build, modules: ke_build.Modules) void {
    const stb_include = b.option([]const u8, "stb-include", "vcpkg stb_image.h include dir") orelse @panic("-Dstb-include required");
    for (modules.all(b)) |mod| {
        mod.addIncludePath(.{ .cwd_relative = stb_include });
        const implementation = b.addWriteFiles().add("stb_image_impl.c", "#define STB_IMAGE_IMPLEMENTATION\n#include <stb_image.h>\n");
        mod.addCSourceFile(.{ .file = implementation, .flags = &.{ "-fno-sanitize=undefined", "-Werror", "-Wno-unused-command-line-argument" } });
    }
}
