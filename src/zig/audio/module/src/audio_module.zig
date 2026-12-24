//! The audio module provider: the clips a program names, and the system that plays the sources and groups the nodes carry.

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_audio_module").logFn };

const std = @import("std");
const abi_part = @import("abi_part");
const part = @import("part");

comptime {
    _ = @import("audio_sources.zig");
    _ = @import("audio_nodes.zig");
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(@import("audio_sources.zig").ke_audio_sources_create, .{ .name = "audio_sources", .slots = &.{ "ecs", "mixer", "types", "nodes" }, .hooks = &.{"post_update"}, .set_log = @ptrCast(&@import("log").Destination("ke_audio_module").setLogCallback) }),
    part.of(@import("audio_nodes.zig").ke_audio_nodes_create, .{ .name = "audio_nodes", .slots = &.{"types"}, .set_log = @ptrCast(&@import("log").Destination("ke_audio_module").setLogCallback) }),
};

/// The library's parts.
export fn ke_audio_module_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

test "nothing the module allocated is left behind" {
    try @import("heap").expectNoLeaks();
}

test "the library's parts are the sources, providing the clips, and the node types" {
    var count: usize = 0;
    const all = ke_audio_module_parts(&count).?;
    try std.testing.expectEqual(@as(usize, 2), count);
    try std.testing.expectEqualStrings("audio_sources", std.mem.span(@as([*]const abi_part.c.ke_part, @ptrCast(all))[0].name.?));
    try std.testing.expectEqual(@as(usize, 5), @as([*]const abi_part.c.ke_part, @ptrCast(all))[0].slot_count);
}
