//! The entry of the GLFW window provider: the exported factory `ke_window_glfw_create`, which builds
//! a window from a GLFW device and starts it.

const std = @import("std");
const abi_part = @import("abi_part");
const part = @import("part");

/// Turns off the signal stack that the standard library would allocate for this library.
pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_window_glfw").logFn };

pub const _DllMainCRTStartup = @import("dll_entry")._DllMainCRTStartup;

const abi_input = @import("abi_input");
const abi_result = @import("abi_result");
const abi_window = @import("abi_window");
const abi_window_glfw_factory = @import("abi_window_glfw_factory");
const abi_settings = @import("abi_settings");
const settings_schema = @import("settings_schema");

const core_mod = @import("core.zig");
const device = @import("device.zig");
const glfw = @import("glfw_device.zig");
const heap = @import("heap");
const R = @import("result").Result(.{});
const log = std.log.scoped(.window_glfw);

/// Slot `pump` of the window's part: handles the window's events.
fn pumpWindow(instance: ?*anyopaque) callconv(.c) void {
    const window: *abi_window.c.ke_window = @ptrCast(@alignCast(instance orelse return));
    window.poll_events.?(window);
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_window_glfw_create, .{ .name = "window_glfw", .slots = &.{"input"}, .optional = &.{"input"}, .pump = &pumpWindow, .set_log = @ptrCast(&@import("log").Destination("ke_window_glfw").setLogCallback) }),
};

/// The library's parts.
export fn ke_window_glfw_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

test {
    _ = @import("device.zig");
    _ = @import("core.zig");
}

/// The window's settings: the keys of the window contract, with this implementation's defaults.
const Settings = struct {
    title: [:0]const u8 = "Karnix",
    width: u32 = 1280,
    height: u32 = 720,
    screen_mode: enum { windowed, borderless, exclusive } = .windowed,

    pub const ranges = .{ .width = .{ 1, 16384 }, .height = .{ 1, 16384 } };
};

/// Creates the window and starts it with its settings read once through `Settings`. Fails with
/// invalid argument when the settings or the out-parameter are null or a setting is refused, out
/// of memory when the device or the core cannot be allocated, and general when the core's
/// initialization is refused, leaving the handle zeroed. On success the handle's ref is the core's
/// window table and its destroy is the only way to release the window and its device. The input is
/// handed to the core, which borrows it.
export fn ke_window_glfw_create(
    input: ?*abi_input.c.ke_input,
    settings: ?*abi_settings.c.ke_settings,
    out_window: ?*abi_window.c.ke_window_handle,
) callconv(.c) abi_result.c.ke_result {
    const out = out_window orelse return R.code(error.InvalidArgument);
    out.* = std.mem.zeroes(abi_window.c.ke_window_handle);
    const given = settings orelse {
        log.warn("creating the window failed: no settings", .{});
        return R.code(error.InvalidArgument);
    };
    out.* = create(input, given) catch |err| {
        log.warn("creating the window failed: {t}", .{err});
        return R.code(err);
    };
    return R.ok;
}

fn configOf(settings: *abi_settings.c.ke_settings) R.Error!device.Config {
    const v = try settings_schema.read(Settings, settings);
    return .{ .title = v.title.ptr, .width = v.width, .height = v.height, .screen_mode = switch (v.screen_mode) {
        .windowed => abi_window.c.KE_WINDOW_SCREEN_MODE_WINDOWED,
        .borderless => abi_window.c.KE_WINDOW_SCREEN_MODE_BORDERLESS,
        .exclusive => abi_window.c.KE_WINDOW_SCREEN_MODE_EXCLUSIVE,
    } };
}

fn create(input: ?*abi_input.c.ke_input, settings: *abi_settings.c.ke_settings) R.Error!abi_window.c.ke_window_handle {
    const config = try configOf(settings);
    const dev = glfw.GlfwDevice.create() orelse return error.OutOfMemory;

    const core = core_mod.Core.create(dev.asDevice(), input) orelse {
        heap.gpa.destroy(dev);
        return error.OutOfMemory;
    };

    if (!core.initialize(config)) {
        core_mod.Core.destroyApi(core.toApi());
        return error.General;
    }

    return .{ .ref = core.toApi(), .destroy = core_mod.Core.destroyApi };
}

test "settings that write nothing give a 1280 by 720 window titled Karnix" {
    var settings = settings_schema.Fixed.init(&.{});
    const config = try configOf(&settings.api);
    try std.testing.expectEqualStrings("Karnix", std.mem.span(config.title));
    try std.testing.expectEqual(@as(u32, 1280), config.width);
    try std.testing.expectEqual(@as(u32, 720), config.height);
    try std.testing.expectEqual(@as(abi_window.c.ke_window_screen_mode, abi_window.c.KE_WINDOW_SCREEN_MODE_WINDOWED), config.screen_mode);
}

test "a written screen mode is read by its name, and an unknown one is refused" {
    var borderless = settings_schema.Fixed.init(&.{.{ .key = "screen_mode", .value = .{ .string = "borderless" } }});
    try std.testing.expectEqual(@as(abi_window.c.ke_window_screen_mode, abi_window.c.KE_WINDOW_SCREEN_MODE_BORDERLESS), (try configOf(&borderless.api)).screen_mode);
    var unknown = settings_schema.Fixed.init(&.{.{ .key = "screen_mode", .value = .{ .string = "fullscreen" } }});
    try std.testing.expectError(error.InvalidArgument, configOf(&unknown.api));
}

test "a written width replaces the default, and a zero width is refused" {
    var narrow = settings_schema.Fixed.init(&.{.{ .key = "width", .value = .{ .int = 640 } }});
    try std.testing.expectEqual(@as(u32, 640), (try configOf(&narrow.api)).width);
    var zero = settings_schema.Fixed.init(&.{.{ .key = "width", .value = .{ .int = 0 } }});
    try std.testing.expectError(error.InvalidArgument, configOf(&zero.api));
}

test "creating with a zero width fails with invalid argument and leaves the handle zeroed" {
    var zero = settings_schema.Fixed.init(&.{.{ .key = "width", .value = .{ .int = 0 } }});
    var window: abi_window.c.ke_window_handle = undefined;
    try std.testing.expectEqual(R.code(error.InvalidArgument), ke_window_glfw_create(null, &zero.api, &window));
    try std.testing.expectEqual(@as(?*anyopaque, null), @as(?*anyopaque, @ptrCast(window.ref)));
}

test "the library's parts name window_glfw and their slots" {
    var count: usize = 0;
    const all = ke_window_glfw_parts(&count).?;
    try std.testing.expectEqual(@as(usize, 1), count);
    try std.testing.expectEqualStrings("window_glfw", std.mem.span(@as([*]const abi_part.c.ke_part, @ptrCast(all))[0].name.?));
    try std.testing.expectEqual(@as(usize, 1), @as([*]const abi_part.c.ke_part, @ptrCast(all))[0].slot_count);
}
