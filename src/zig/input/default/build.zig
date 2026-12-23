const std = @import("std");
const ke_build = @import("ke_build");

pub fn build(b: *std.Build) void {
    _ = ke_build.library(b, .{
        .name = "ke_input_default",
        .root = "src/input_default.zig",
        .abi = &.{ "abi_part", "abi_input", "abi_result", "abi_input_keys" },
        .packages = &.{.{ .name = "part", .dependency = "ke_part", .module = "part" }},
        .common = &.{"heap"},
        .tests = "Run the default input unit tests",
    });
}
