const std = @import("std");
const ke_build = @import("ke_build");

pub fn build(b: *std.Build) void {
    _ = ke_build.library(b, .{
        .name = "ke_composition_templates",
        .root = "src/composition_templates.zig",
        .abi = &.{ "abi_assembly", "abi_composition_templates_factory", "abi_result" },
        .common = &.{"heap"},
        .packages = &.{.{ .name = "zsub", .dependency = "zsub", .module = "zsub" }},
        .tests = "Run the composition templates unit tests",
    });
}
