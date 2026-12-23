const std = @import("std");
const ke_build = @import("ke_build");

const libraries = [_][]const u8{
    "ke_assembly_default",
    "ke_assembly_toml",
    "ke_configuration",
    "ke_configuration_toml",
    "ke_file_system_std",
};

pub fn build(b: *std.Build) void {
    _ = ke_build.library(b, .{
        .name = "ke_sdk",
        .root = "src/sdk_host.zig",
        .abi = &.{ "abi_assembly", "abi_assembly_default_factory", "abi_assembly_toml_factory", "abi_configuration", "abi_configuration_factory", "abi_configuration_toml_factory", "abi_file_system", "abi_file_system_std_factory", "abi_result", "abi_runner", "abi_sdk_host_factory", "abi_composition_source", "abi_configuration_source" },
        .common = &.{"heap"},
        .packages = &.{.{ .name = "zsub", .dependency = "zsub", .module = "zsub" }},
        .third_party = linkLibraries,
        .tests = "Run the SDK host unit tests",
    });
}

fn linkLibraries(b: *std.Build, modules: ke_build.Modules) void {
    const ke_lib_dir = b.option([]const u8, "ke-lib-dir", "dir holding the engine's built libraries") orelse @panic("-Dke-lib-dir required");
    for (modules.all(b)) |mod| {
        mod.addLibraryPath(.{ .cwd_relative = ke_lib_dir });
        for (libraries) |library| mod.linkSystemLibrary(library, .{});
        mod.addRPathSpecial("$ORIGIN");
    }
    for (modules.tests) |mod| mod.addRPath(.{ .cwd_relative = ke_lib_dir });
}
