//! Audio over miniaudio: a mixer built on its engine and a device built on its playback output, each a
//! part of its own.

const std = @import("std");
const abi_part = @import("abi_part");
const part = @import("part");
const mixer = @import("mixer.zig");
const device = @import("device.zig");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_audio_miniaudio").logFn };

pub const _DllMainCRTStartup = @import("dll_entry")._DllMainCRTStartup;

const set_log = &@import("log").Destination("ke_audio_miniaudio").setLogCallback;

pub const parts = [_]abi_part.c.ke_part{
    part.of(mixer.ke_audio_mixer_miniaudio_create, .{ .name = "audio_mixer_miniaudio", .slots = &.{ "io", "device" }, .set_log = @ptrCast(set_log) }),
    part.of(device.ke_audio_device_miniaudio_create, .{ .name = "audio_device_miniaudio", .slots = &.{}, .set_log = @ptrCast(set_log) }),
};

/// The library's parts.
export fn ke_audio_miniaudio_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

test {
    _ = mixer;
    _ = device;
}

test "the library's parts name the mixer with its slots and the device" {
    var count: usize = 0;
    const all: [*]const abi_part.c.ke_part = @ptrCast(ke_audio_miniaudio_parts(&count).?);
    try std.testing.expectEqual(@as(usize, 2), count);
    try std.testing.expectEqualStrings("audio_mixer_miniaudio", std.mem.span(all[0].name.?));
    try std.testing.expectEqual(@as(usize, 2), all[0].slot_count);
    try std.testing.expectEqualStrings("audio_device_miniaudio", std.mem.span(all[1].name.?));
}

test "nothing the library allocated is left behind" {
    try @import("heap").expectNoLeaks();
}
