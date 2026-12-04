const std = @import("std");
const ke_build = @import("ke_build");

pub fn build(b: *std.Build) void {
    _ = ke_build.plugin(b, .{
        .name = "ke_composition_standard",
        .root = "src/composition_standard.zig",
        .abi = &.{ "abi_assembly", "abi_composition_standard_factory", "abi_result" },
        .common = &.{"heap"},
        .packages = &.{.{ .name = "zsub", .dependency = "zsub", .module = "zsub" }},
        .tests = "Run the standard composition unit tests",
    });
}

