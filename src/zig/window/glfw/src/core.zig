//! The window backend's state and its `ke_window` slots, written over any device of the platform
//! seam.

const std = @import("std");

const abi_input = @import("abi_input");
const abi_result = @import("abi_result");
const abi_window = @import("abi_window");
const device = @import("device.zig");
const heap = @import("heap");

const R = @import("result").Result(.{});
const log = std.log.scoped(.window_glfw);

/// The backend object behind `ke_window`. Created by `create` and freed by `destroyApi`, which
/// also destroys the owned `dev`. `input` is borrowed and may be null; `initialized` is set by
/// `initialize` and cleared by `shutdownInternal`.
pub const Core = struct {
    api: abi_window.c.ke_window,
    dev: ?device.Device,
    input: ?*abi_input.c.ke_input,
    initialized: bool,
    events: std.ArrayList(abi_window.c.ke_window_event),

    /// Returns null when the heap cannot provide the Core. The Core starts uninitialized, and a
    /// null `input` is accepted: events are then dropped.
    pub fn create(dev: device.Device, input: ?*abi_input.c.ke_input) ?*Core {
        const self = heap.gpa.create(Core) catch return null;
        self.* = .{
            .api = std.mem.zeroes(abi_window.c.ke_window),
            .dev = dev,
            .input = input,
            .initialized = false,
            .events = .empty,
        };
        self.api.handle = self;
        self.api.should_close = shouldClose;
        self.api.poll_events = pollEvents;
        self.api.get_size = getSize;
        self.api.get_native_window = getNativeWindow;
        self.api.drain_events = drainEvents;
        self.api.get_scale = getScale;
        self.api.set_screen_mode = setScreenMode;
        return self;
    }

    /// Starts the device at most once. A second call returns true without reaching the device. A
    /// refused call leaves the Core uninitialized, so a later call reaches the device again.
    pub fn initialize(self: *Core, config: device.Config) bool {
        const dev = self.dev orelse return false;
        if (self.initialized) return true;
        if (!dev.initialize(config)) return false;
        self.initialized = true;
        return true;
    }

    /// The returned pointer stays valid until `destroyApi` frees the Core.
    pub fn toApi(self: *Core) *abi_window.c.ke_window {
        return &self.api;
    }

    fn from(self: ?*abi_window.c.ke_window) ?*Core {
        const s = self orelse return null;
        return @ptrCast(@alignCast(s.handle));
    }

    /// Stops the device before `destroyApi` destroys it.
    fn shutdownInternal(self: *Core) void {
        if (self.dev) |dev| dev.shutdown();
        self.initialized = false;
    }

    /// The owner handle's `destroy` slot, and the factory's rollback when `initialize` fails. The
    /// `ke_window` pointer handed out earlier is dangling once it returns. A null handle does
    /// nothing.
    pub fn destroyApi(self_in: ?*abi_window.c.ke_window) callconv(.c) void {
        const self = from(self_in) orelse return;
        self.shutdownInternal();
        if (self.dev) |dev| dev.destroy();
        self.dev = null;
        self.events.deinit(heap.gpa);
        heap.gpa.destroy(self);
    }

    /// A missing handle or device answers that the window should close.
    fn shouldClose(self_in: ?*abi_window.c.ke_window) callconv(.c) bool {
        const self = from(self_in) orelse return true;
        const dev = self.dev orelse return true;
        return if (dev.shouldClose()) true else false;
    }

    /// The `poll_events` slot. Drains the device's pending events through `handleEvent` before it
    /// returns. A null table or a Core without a device does nothing.
    fn pollEvents(self_in: ?*abi_window.c.ke_window) callconv(.c) void {
        const self = from(self_in) orelse return;
        const dev = self.dev orelse return;
        dev.pollEvents(.{ .ctx = self, .on_event = handleEvent });
    }

    /// The `get_size` slot. Writes the width and height into each non-null out pointer; a null
    /// table or a Core without a device writes zero.
    fn getSize(self_in: ?*abi_window.c.ke_window, width: [*c]i32, height: [*c]i32) callconv(.c) void {
        var w: u32 = 0;
        var h: u32 = 0;
        if (from(self_in)) |self| {
            if (self.dev) |dev| dev.getSize(&w, &h);
        }
        if (width != null) width.* = @intCast(w);
        if (height != null) height.* = @intCast(h);
    }

    /// The `get_native_window` slot. Not supported when the device has no window of the system.
    fn getNativeWindow(self_in: ?*abi_window.c.ke_window, out_native: ?*abi_window.c.ke_native_window) callconv(.c) abi_result.c.ke_result {
        const out = out_native orelse return refused("get_native_window", error.InvalidArgument);
        out.* = std.mem.zeroes(abi_window.c.ke_native_window);
        const self = from(self_in) orelse return refused("get_native_window", error.InvalidArgument);
        const dev = self.dev orelse return refused("get_native_window", error.NotSupported);
        out.* = dev.getNativeWindow() orelse return refused("get_native_window", error.NotSupported);
        return R.ok;
    }

    /// The `drain_events` slot. A null table or buffer drains nothing.
    fn drainEvents(self_in: ?*abi_window.c.ke_window, out_events: ?[*]abi_window.c.ke_window_event, capacity: u32) callconv(.c) u32 {
        const self = from(self_in) orelse return 0;
        const out = out_events orelse return 0;
        const count = @min(self.events.items.len, capacity);
        @memcpy(out[0..count], self.events.items[0..count]);
        self.events.replaceRangeAssumeCapacity(0, count, &.{});
        return @intCast(count);
    }

    /// The `get_scale` slot. A null table or a Core without a device answers 1.
    fn getScale(self_in: ?*abi_window.c.ke_window) callconv(.c) f32 {
        const self = from(self_in) orelse return 1;
        const dev = self.dev orelse return 1;
        return dev.getScale();
    }

    /// The `set_screen_mode` slot. Not supported when the device refuses the mode.
    fn setScreenMode(self_in: ?*abi_window.c.ke_window, mode: abi_window.c.ke_window_screen_mode) callconv(.c) abi_result.c.ke_result {
        const self = from(self_in) orelse return refused("set_screen_mode", error.InvalidArgument);
        const dev = self.dev orelse return refused("set_screen_mode", error.NotSupported);
        if (!dev.setScreenMode(mode)) return refused("set_screen_mode", error.NotSupported);
        return R.ok;
    }

    fn queue(self: *Core, event: abi_window.c.ke_window_event) void {
        self.events.append(heap.gpa, event) catch log.warn("a window event was lost: out of memory", .{});
    }

    fn refused(comptime slot: []const u8, err: R.Error) abi_result.c.ke_result {
        log.warn(slot ++ " failed: {t}", .{err});
        return R.code(err);
    }

    /// Runs inside the device's poll, once per drained event. Each input callback is optional and
    /// is checked when the event arrives; an event whose callback is absent is dropped.
    fn handleEvent(ctx: *anyopaque, ev: device.Event) void {
        const self: *Core = @ptrCast(@alignCast(ctx));
        switch (ev.type) {
            .focus_gained => return self.queue(abi_window.c.KE_WINDOW_EVENT_FOCUS_GAINED),
            .focus_lost => return self.queue(abi_window.c.KE_WINDOW_EVENT_FOCUS_LOST),
            else => {},
        }
        const input = self.input orelse return;
        switch (ev.type) {
            .key_down, .key_up => {
                const action: c_int = if (ev.type == .key_down) abi_input.c.KE_INPUT_ACTION_PRESS else abi_input.c.KE_INPUT_ACTION_RELEASE;
                if (input.on_key) |f| f(input, @intCast(ev.data.key.key_code), action);
            },
            .mouse_move => {
                if (input.on_mouse_move) |f| f(input, ev.data.mouse_move.x, ev.data.mouse_move.y);
            },
            .mouse_button_down, .mouse_button_up => {
                const action: c_int = if (ev.type == .mouse_button_down) abi_input.c.KE_INPUT_ACTION_PRESS else abi_input.c.KE_INPUT_ACTION_RELEASE;
                if (input.on_mouse_button) |f| f(input, @intCast(ev.data.mouse_button.button), action);
            },
            .mouse_scroll => {
                if (input.on_mouse_scroll) |f| f(input, ev.data.mouse_scroll.delta_x, ev.data.mouse_scroll.delta_y);
            },
            else => {},
        }
    }
};

const testing = std.testing;

const FakeDevice = struct {
    initialize_result: bool = true,
    should_close_result: bool = false,
    size: struct { w: u32, h: u32 } = .{ .w = 640, .h = 480 },
    native: ?abi_window.c.ke_native_window = .{ .kind = abi_window.c.KE_NATIVE_WINDOW_KIND_XLIB, .display = @ptrFromInt(0xD150), .window = @ptrFromInt(0xBEEF) },

    initialize_calls: u32 = 0,
    shutdown_calls: u32 = 0,
    poll_calls: u32 = 0,
    destroy_calls: u32 = 0,
    last_title: ?[*:0]const u8 = null,

    queued: []const device.Event = &.{},
    scale: f32 = 1.5,
    screen_mode: ?abi_window.c.ke_window_screen_mode = null,
    offers_modes: bool = true,

    fn asDevice(self: *FakeDevice) device.Device {
        return .{ .ptr = self, .vtable = &vtable };
    }

    fn from(ptr: *anyopaque) *FakeDevice {
        return @ptrCast(@alignCast(ptr));
    }

    const vtable: device.VTable = .{
        .initialize = struct {
            fn f(ptr: *anyopaque, _: device.Config) bool {
                const s = from(ptr);
                s.initialize_calls += 1;
                return s.initialize_result;
            }
        }.f,
        .shutdown = struct {
            fn f(ptr: *anyopaque) void {
                from(ptr).shutdown_calls += 1;
            }
        }.f,
        .poll_events = struct {
            fn f(ptr: *anyopaque, sink: device.EventSink) void {
                const s = from(ptr);
                s.poll_calls += 1;
                for (s.queued) |ev| sink.on_event(sink.ctx, ev);
            }
        }.f,
        .should_close = struct {
            fn f(ptr: *anyopaque) bool {
                return from(ptr).should_close_result;
            }
        }.f,
        .set_title = struct {
            fn f(ptr: *anyopaque, title: [*:0]const u8) void {
                from(ptr).last_title = title;
            }
        }.f,
        .get_size = struct {
            fn f(ptr: *anyopaque, w: *u32, h: *u32) void {
                const s = from(ptr);
                w.* = s.size.w;
                h.* = s.size.h;
            }
        }.f,
        .get_native_window = struct {
            fn f(ptr: *anyopaque) ?abi_window.c.ke_native_window {
                return from(ptr).native;
            }
        }.f,
        .get_scale = struct {
            fn f(ptr: *anyopaque) f32 {
                return from(ptr).scale;
            }
        }.f,
        .set_screen_mode = struct {
            fn f(ptr: *anyopaque, mode: abi_window.c.ke_window_screen_mode) bool {
                const s = from(ptr);
                if (s.offers_modes) s.screen_mode = mode;
                return s.offers_modes;
            }
        }.f,
        .destroy = struct {
            fn f(ptr: *anyopaque) void {
                from(ptr).destroy_calls += 1;
            }
        }.f,
    };
};

const InputSpy = struct {
    var keys: [8]struct { code: i32, action: c_int } = undefined;
    var key_count: usize = 0;
    var moves: [8]struct { x: f32, y: f32 } = undefined;
    var move_count: usize = 0;
    var buttons: [8]struct { button: i32, action: c_int } = undefined;
    var button_count: usize = 0;
    var scrolls: [8]struct { dx: f32, dy: f32 } = undefined;
    var scroll_count: usize = 0;

    fn reset() void {
        key_count = 0;
        move_count = 0;
        button_count = 0;
        scroll_count = 0;
    }

    fn onKey(_: [*c]abi_input.c.ke_input, code: i32, action: c_int) callconv(.c) void {
        keys[key_count] = .{ .code = code, .action = action };
        key_count += 1;
    }
    fn onMouseMove(_: [*c]abi_input.c.ke_input, x: f32, y: f32) callconv(.c) void {
        moves[move_count] = .{ .x = x, .y = y };
        move_count += 1;
    }
    fn onMouseButton(_: [*c]abi_input.c.ke_input, button: i32, action: c_int) callconv(.c) void {
        buttons[button_count] = .{ .button = button, .action = action };
        button_count += 1;
    }
    fn onMouseScroll(_: [*c]abi_input.c.ke_input, dx: f32, dy: f32) callconv(.c) void {
        scrolls[scroll_count] = .{ .dx = dx, .dy = dy };
        scroll_count += 1;
    }

    fn make() abi_input.c.ke_input {
        var input = std.mem.zeroes(abi_input.c.ke_input);
        input.on_key = onKey;
        input.on_mouse_move = onMouseMove;
        input.on_mouse_button = onMouseButton;
        input.on_mouse_scroll = onMouseScroll;
        return input;
    }
};

fn makeCore(dev: *FakeDevice, input: ?*abi_input.c.ke_input) *Core {
    return Core.create(dev.asDevice(), input).?;
}

fn destroyCore(core: *Core) void {
    Core.destroyApi(core.toApi());
}

test "creating and destroying the window core leaves no block allocated" {
    var dev = FakeDevice{};
    destroyCore(makeCore(&dev, null));
    try heap.expectNoLeaks();
}

test "initialize forwards to the device and is idempotent" {
    var dev = FakeDevice{};
    const core = makeCore(&dev, null);
    defer destroyCore(core);

    try testing.expect(core.initialize(.{ .title = "t", .width = 1, .height = 1, .screen_mode = abi_window.c.KE_WINDOW_SCREEN_MODE_WINDOWED }));
    try testing.expect(core.initialize(.{ .title = "t", .width = 1, .height = 1, .screen_mode = abi_window.c.KE_WINDOW_SCREEN_MODE_WINDOWED }));
    try testing.expectEqual(@as(u32, 1), dev.initialize_calls);
}

test "initialize reports failure when the device refuses" {
    var dev = FakeDevice{ .initialize_result = false };
    const core = makeCore(&dev, null);
    defer destroyCore(core);

    try testing.expect(!core.initialize(.{ .title = "t", .width = 1, .height = 1, .screen_mode = abi_window.c.KE_WINDOW_SCREEN_MODE_WINDOWED }));
}

test "should_close reflects the device" {
    var dev = FakeDevice{ .should_close_result = false };
    const core = makeCore(&dev, null);
    defer destroyCore(core);

    const api = core.toApi();
    try testing.expectEqual(false, api.should_close.?(api));
    dev.should_close_result = true;
    try testing.expectEqual(true, api.should_close.?(api));
}

test "get_size and get_native_window delegate to the device" {
    var dev = FakeDevice{ .size = .{ .w = 1280, .h = 720 } };
    const core = makeCore(&dev, null);
    defer destroyCore(core);

    const api = core.toApi();
    var w: i32 = 0;
    var h: i32 = 0;
    api.get_size.?(api, &w, &h);
    try testing.expectEqual(@as(i32, 1280), w);
    try testing.expectEqual(@as(i32, 720), h);
    var native: abi_window.c.ke_native_window = undefined;
    try R.check(api.get_native_window.?(api, &native));
    try testing.expectEqual(dev.native.?, native);
}

test "a device without a window of the system leaves the native window zeroed and answers not supported" {
    var dev = FakeDevice{ .native = null };
    const core = makeCore(&dev, null);
    defer destroyCore(core);

    const api = core.toApi();
    var native: abi_window.c.ke_native_window = undefined;
    try testing.expectError(error.NotSupported, R.check(api.get_native_window.?(api, &native)));
    try testing.expectEqual(std.mem.zeroes(abi_window.c.ke_native_window), native);
}

test "focus events are drained once, oldest first, as many as the buffer holds" {
    var dev = FakeDevice{ .queued = &.{ .{ .type = .focus_lost }, .{ .type = .close }, .{ .type = .focus_gained }, .{ .type = .focus_lost } } };
    const core = makeCore(&dev, null);
    defer destroyCore(core);

    const api = core.toApi();
    api.poll_events.?(api);
    var events: [2]abi_window.c.ke_window_event = undefined;
    try testing.expectEqual(@as(u32, 2), api.drain_events.?(api, &events, events.len));
    try testing.expectEqual(@as(abi_window.c.ke_window_event, abi_window.c.KE_WINDOW_EVENT_FOCUS_LOST), events[0]);
    try testing.expectEqual(@as(abi_window.c.ke_window_event, abi_window.c.KE_WINDOW_EVENT_FOCUS_GAINED), events[1]);
    try testing.expectEqual(@as(u32, 1), api.drain_events.?(api, &events, events.len));
    try testing.expectEqual(@as(abi_window.c.ke_window_event, abi_window.c.KE_WINDOW_EVENT_FOCUS_LOST), events[0]);
    try testing.expectEqual(@as(u32, 0), api.drain_events.?(api, &events, events.len));
}

test "the scale is the device's, and a screen mode it does not offer is not supported" {
    var dev = FakeDevice{};
    const core = makeCore(&dev, null);
    defer destroyCore(core);

    const api = core.toApi();
    try testing.expectEqual(@as(f32, 1.5), api.get_scale.?(api));
    try R.check(api.set_screen_mode.?(api, abi_window.c.KE_WINDOW_SCREEN_MODE_BORDERLESS));
    try testing.expectEqual(@as(?abi_window.c.ke_window_screen_mode, abi_window.c.KE_WINDOW_SCREEN_MODE_BORDERLESS), dev.screen_mode);
    dev.offers_modes = false;
    try testing.expectError(error.NotSupported, R.check(api.set_screen_mode.?(api, abi_window.c.KE_WINDOW_SCREEN_MODE_WINDOWED)));
}

test "poll_events drives the device" {
    var dev = FakeDevice{};
    const core = makeCore(&dev, null);
    defer destroyCore(core);

    const api = core.toApi();
    api.poll_events.?(api);
    try testing.expectEqual(@as(u32, 1), dev.poll_calls);
}

test "destroying the window shuts the device down" {
    var dev = FakeDevice{};
    const core = makeCore(&dev, null);
    destroyCore(core);
    try testing.expect(dev.shutdown_calls >= 1);
}

test "the C ABI slots tolerate a null self" {
    var dev = FakeDevice{};
    const core = makeCore(&dev, null);
    defer destroyCore(core);

    const api = core.toApi();
    api.poll_events.?(null);
    try testing.expectEqual(true, api.should_close.?(null));
    var native: abi_window.c.ke_native_window = undefined;
    try testing.expectError(error.InvalidArgument, R.check(api.get_native_window.?(null, &native)));
    try testing.expectError(error.InvalidArgument, R.check(api.get_native_window.?(api, null)));
    api.get_size.?(null, null, null);
    try testing.expectEqual(@as(u32, 0), api.drain_events.?(null, null, 1));
    try testing.expectEqual(@as(f32, 1), api.get_scale.?(null));
    try testing.expectError(error.InvalidArgument, R.check(api.set_screen_mode.?(null, abi_window.c.KE_WINDOW_SCREEN_MODE_WINDOWED)));
    Core.destroyApi(null);
}

test "key events reach ke_input with the right action" {
    InputSpy.reset();
    var input = InputSpy.make();
    var dev = FakeDevice{ .queued = &.{
        .{ .type = .key_down, .data = .{ .key = .{ .key_code = 65, .alt = false, .ctrl = false, .shift = false } } },
        .{ .type = .key_up, .data = .{ .key = .{ .key_code = 66, .alt = false, .ctrl = false, .shift = false } } },
    } };
    const core = makeCore(&dev, &input);
    defer destroyCore(core);

    const api = core.toApi();
    api.poll_events.?(api);

    try testing.expectEqual(@as(usize, 2), InputSpy.key_count);
    try testing.expectEqual(@as(i32, 65), InputSpy.keys[0].code);
    try testing.expectEqual(@as(c_int, 1), InputSpy.keys[0].action);
    try testing.expectEqual(@as(i32, 66), InputSpy.keys[1].code);
    try testing.expectEqual(@as(c_int, 0), InputSpy.keys[1].action);
}

test "mouse move, button and scroll events reach ke_input" {
    InputSpy.reset();
    var input = InputSpy.make();
    var dev = FakeDevice{ .queued = &.{
        .{ .type = .mouse_move, .data = .{ .mouse_move = .{ .x = 12.5, .y = -3.0 } } },
        .{ .type = .mouse_button_down, .data = .{ .mouse_button = .{ .button = 2, .x = 0, .y = 0 } } },
        .{ .type = .mouse_button_up, .data = .{ .mouse_button = .{ .button = 2, .x = 0, .y = 0 } } },
        .{ .type = .mouse_scroll, .data = .{ .mouse_scroll = .{ .delta_x = 1.0, .delta_y = -2.0 } } },
    } };
    const core = makeCore(&dev, &input);
    defer destroyCore(core);

    const api = core.toApi();
    api.poll_events.?(api);

    try testing.expectEqual(@as(usize, 1), InputSpy.move_count);
    try testing.expectEqual(@as(f32, 12.5), InputSpy.moves[0].x);
    try testing.expectEqual(@as(f32, -3.0), InputSpy.moves[0].y);

    try testing.expectEqual(@as(usize, 2), InputSpy.button_count);
    try testing.expectEqual(@as(i32, 2), InputSpy.buttons[0].button);
    try testing.expectEqual(@as(c_int, 1), InputSpy.buttons[0].action);
    try testing.expectEqual(@as(c_int, 0), InputSpy.buttons[1].action);

    try testing.expectEqual(@as(usize, 1), InputSpy.scroll_count);
    try testing.expectEqual(@as(f32, 1.0), InputSpy.scrolls[0].dx);
    try testing.expectEqual(@as(f32, -2.0), InputSpy.scrolls[0].dy);
}

test "events are dropped when no input is attached" {
    InputSpy.reset();
    var dev = FakeDevice{ .queued = &.{
        .{ .type = .key_down, .data = .{ .key = .{ .key_code = 65, .alt = false, .ctrl = false, .shift = false } } },
    } };
    const core = makeCore(&dev, null);
    defer destroyCore(core);

    const api = core.toApi();
    api.poll_events.?(api);
    try testing.expectEqual(@as(usize, 0), InputSpy.key_count);
}

test "resize and close events carry no input translation" {
    InputSpy.reset();
    var input = InputSpy.make();
    var dev = FakeDevice{ .queued = &.{
        .{ .type = .resize, .data = .{ .resize = .{ .width = 100, .height = 50 } } },
        .{ .type = .close },
    } };
    const core = makeCore(&dev, &input);
    defer destroyCore(core);

    const api = core.toApi();
    api.poll_events.?(api);
    try testing.expectEqual(@as(usize, 0), InputSpy.key_count);
    try testing.expectEqual(@as(usize, 0), InputSpy.move_count);
}
