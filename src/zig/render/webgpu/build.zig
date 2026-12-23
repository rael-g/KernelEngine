const std = @import("std");
const ke_build = @import("ke_build");

pub fn build(b: *std.Build) void {
    _ = ke_build.library(b, .{
        .name = "ke_gpu_device_webgpu",
        .root = "src/gpu_device_webgpu.zig",
        .abi = &.{ "abi_part", "abi_render_gpu", "abi_asset_resolver", "abi_gpu_device_webgpu_factory", "abi_render", "abi_result", "abi_async", "abi_completion", "abi_window", "abi_settings" },
        .packages = &.{ .{ .name = "frame_readback", .dependency = "ke_frame_readback", .module = "frame_readback" }, .{ .name = "zsub", .dependency = "zsub", .module = "zsub" }, .{ .name = "part", .dependency = "ke_part", .module = "part" }, .{ .name = "settings_schema", .dependency = "ke_settings_schema", .module = "settings_schema" } },
        .common = &.{"heap"},
        .translations = &.{.{ .name = "c", .header = "src/c.h" }},
        .third_party = thirdParty,
        .tests = "Run unit tests",
    });
}

fn thirdParty(b: *std.Build, modules: ke_build.Modules) void {
    const wgpu_inc = b.option([]const u8, "wgpu-include", "Path containing webgpu/webgpu.h") orelse @panic("-Dwgpu-include required");
    const wgpu_lib = b.option([]const u8, "wgpu-lib", "Path containing wgpu_native DLL/lib") orelse @panic("-Dwgpu-lib required");
    for (modules.all(b)) |mod| {
        mod.addIncludePath(.{ .cwd_relative = wgpu_inc });
        mod.addLibraryPath(.{ .cwd_relative = wgpu_lib });
        mod.addRPathSpecial("$ORIGIN");
        mod.linkSystemLibrary("wgpu_native", .{});
        if (mod.resolved_target.?.result.os.tag == .linux) {
            mod.linkSystemLibrary("X11", .{});
        }
    }
}
