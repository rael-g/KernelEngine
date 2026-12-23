const std = @import("std");
const ke_build = @import("ke_build");

pub fn build(b: *std.Build) void {
    _ = ke_build.library(b, .{
        .name = "ke_diagnostics_none",
        .root = "src/diagnostics_none.zig",
        .abi = &.{ "abi_part", "abi_debug_draw", "abi_profiler", "abi_math", "abi_diagnostics_none_factory", "abi_result", "abi_settings" },
        .common = &.{"heap"},
        .packages = &.{ .{ .name = "part", .dependency = "ke_part", .module = "part" }, .{ .name = "settings_schema", .dependency = "ke_settings_schema", .module = "settings_schema" } },
        .tests = "Run the diagnostics none unit tests",
    });
}
