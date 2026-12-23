const std = @import("std");
const ke_build = @import("ke_build");

pub fn build(b: *std.Build) void {
    _ = ke_build.library(b, .{
        .name = "ke_diagnostics_physics",
        .root = "src/diagnostics_physics.zig",
        .abi = &.{ "abi_part", "abi_debug_draw", "abi_physics", "abi_math", "abi_schedule", "abi_ecs", "abi_diagnostics_physics_factory", "abi_result", "abi_settings" },
        .common = &.{"heap"},
        .packages = &.{ .{ .name = "part", .dependency = "ke_part", .module = "part" }, .{ .name = "hooked_systems", .dependency = "ke_hooked_systems", .module = "hooked_systems" }, .{ .name = "settings_schema", .dependency = "ke_settings_schema", .module = "settings_schema" }, .{ .name = "zsub", .dependency = "zsub", .module = "zsub" } },
        .tests = "Run the diagnostics physics bridge unit tests",
    });
}
