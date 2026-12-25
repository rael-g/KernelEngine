//! The GLFW backend of the window device seam: it owns the GLFW window and translates its
//! callbacks into device events.

const std = @import("std");
const builtin = @import("builtin");

const abi_window = @import("abi_window");
const c = @import("c");
const heap = @import("heap");
const device = @import("device.zig");

/// The GLFW backend of `Device`. `window` is null before `initialize` succeeds and after
/// `shutdown`. Created by `create` and freed by `destroy`.
pub const GlfwDevice = struct {
    window: ?*c.GLFWwindow = null,
    sink: ?device.EventSink = null,
    windowed: struct { x: c_int = 0, y: c_int = 0, width: c_int = 0, height: c_int = 0 } = .{},

    /// Returns null when the heap cannot provide storage. No window exists until `initialize`
    /// succeeds.
    pub fn create() ?*GlfwDevice {
        const self = heap.gpa.create(GlfwDevice) catch return null;
        self.* = .{};
        return self;
    }

    /// The returned `Device` borrows this object and is valid until `destroy` runs.
    pub fn asDevice(self: *GlfwDevice) device.Device {
        return .{ .ptr = self, .vtable = &vtable };
    }

    const vtable: device.VTable = .{
        .initialize = initialize,
        .shutdown = shutdown,
        .poll_events = pollEvents,
        .should_close = shouldClose,
        .set_title = setTitle,
        .get_size = getSize,
        .get_native_window = getNativeWindow,
        .get_scale = getScale,
        .set_screen_mode = setScreenMode,
        .destroy = destroy,
    };

    fn from(ptr: *anyopaque) *GlfwDevice {
        return @ptrCast(@alignCast(ptr));
    }

    /// Returns false if library initialization or window creation fails. If window creation
    /// fails, GLFW is already initialized, so `shutdown` must still run to terminate it.
    fn initialize(ptr: *anyopaque, config: device.Config) bool {
        const self = from(ptr);
        if (c.glfwInit() == 0) return false;

        c.glfwWindowHint(c.GLFW_CLIENT_API, c.GLFW_NO_API);
        self.window = c.glfwCreateWindow(
            @intCast(config.width),
            @intCast(config.height),
            config.title,
            null,
            null,
        ) orelse return false;

        c.glfwSetWindowUserPointer(self.window, self);
        _ = c.glfwSetKeyCallback(self.window, keyCallback);
        _ = c.glfwSetCursorPosCallback(self.window, cursorPosCallback);
        _ = c.glfwSetMouseButtonCallback(self.window, mouseButtonCallback);
        _ = c.glfwSetScrollCallback(self.window, scrollCallback);
        _ = c.glfwSetWindowSizeCallback(self.window, windowSizeCallback);
        _ = c.glfwSetWindowCloseCallback(self.window, windowCloseCallback);
        _ = c.glfwSetWindowFocusCallback(self.window, windowFocusCallback);
        c.glfwGetWindowPos(self.window, &self.windowed.x, &self.windowed.y);
        self.windowed.width = @intCast(config.width);
        self.windowed.height = @intCast(config.height);
        return config.screen_mode == abi_window.c.KE_WINDOW_SCREEN_MODE_WINDOWED or setScreenMode(ptr, config.screen_mode);
    }

    /// Also runs after a failed `initialize`, which may have initialized GLFW before it failed.
    fn shutdown(ptr: *anyopaque) void {
        const self = from(ptr);
        if (self.window) |w| {
            c.glfwDestroyWindow(w);
            self.window = null;
        }
        c.glfwTerminate();
    }

    /// `sink` is set only for the duration of the poll, so `emit` drops any callback that runs
    /// outside it.
    fn pollEvents(ptr: *anyopaque, sink: device.EventSink) void {
        const self = from(ptr);
        self.sink = sink;
        c.glfwPollEvents();
        self.sink = null;
    }

    /// Answers true when no window exists, which is the state before `initialize` succeeds and
    /// after `shutdown`.
    fn shouldClose(ptr: *anyopaque) bool {
        const self = from(ptr);
        const w = self.window orelse return true;
        return c.glfwWindowShouldClose(w) != 0;
    }

    fn setTitle(ptr: *anyopaque, title: [*:0]const u8) void {
        const self = from(ptr);
        if (self.window) |w| c.glfwSetWindowTitle(w, title);
    }

    fn getSize(ptr: *anyopaque, width: *u32, height: *u32) void {
        const self = from(ptr);
        const w = self.window orelse return;
        var iw: c_int = 0;
        var ih: c_int = 0;
        c.glfwGetWindowSize(w, &iw, &ih);
        width.* = @intCast(@max(iw, 0));
        height.* = @intCast(@max(ih, 0));
    }

    /// Null when no window exists, or on a system whose native window GLFW is not asked for here.
    fn getNativeWindow(ptr: *anyopaque) ?abi_window.c.ke_native_window {
        const self = from(ptr);
        const w = self.window orelse return null;
        return switch (builtin.os.tag) {
            .windows => .{ .kind = abi_window.c.KE_NATIVE_WINDOW_KIND_WIN32, .display = null, .window = @ptrCast(c.glfwGetWin32Window(w)) },
            .linux => .{
                .kind = abi_window.c.KE_NATIVE_WINDOW_KIND_XLIB,
                .display = @ptrCast(c.glfwGetX11Display()),
                .window = @ptrFromInt(@as(usize, @intCast(c.glfwGetX11Window(w)))),
            },
            else => null,
        };
    }

    /// Frees the `GlfwDevice` only. It does not terminate GLFW or destroy the window, so
    /// `shutdown` must come first.
    fn destroy(ptr: *anyopaque) void {
        heap.gpa.destroy(from(ptr));
    }

    /// Called by GLFW inside its event polling, on the polling thread. It finds the device through
    /// the user pointer that `initialize` set.
    fn emit(window: ?*c.GLFWwindow, ev: device.Event) void {
        const self: *GlfwDevice = @ptrCast(@alignCast(c.glfwGetWindowUserPointer(window) orelse return));
        const sink = self.sink orelse return;
        sink.on_event(sink.ctx, ev);
    }

    fn keyCallback(window: ?*c.GLFWwindow, key: c_int, scancode: c_int, action: c_int, mods: c_int) callconv(.c) void {
        _ = scancode;
        emit(window, .{
            .type = if (action == c.GLFW_RELEASE) .key_up else .key_down,
            .data = .{ .key = .{
                .key_code = @intCast(@max(key, 0)),
                .alt = (mods & c.GLFW_MOD_ALT) != 0,
                .ctrl = (mods & c.GLFW_MOD_CONTROL) != 0,
                .shift = (mods & c.GLFW_MOD_SHIFT) != 0,
            } },
        });
    }

    fn cursorPosCallback(window: ?*c.GLFWwindow, xpos: f64, ypos: f64) callconv(.c) void {
        emit(window, .{
            .type = .mouse_move,
            .data = .{ .mouse_move = .{ .x = @floatCast(xpos), .y = @floatCast(ypos) } },
        });
    }

    /// GLFW's button callback carries no cursor position, so the event's `x` and `y` stay zero.
    fn mouseButtonCallback(window: ?*c.GLFWwindow, button: c_int, action: c_int, mods: c_int) callconv(.c) void {
        _ = mods;
        emit(window, .{
            .type = if (action == c.GLFW_RELEASE) .mouse_button_up else .mouse_button_down,
            .data = .{ .mouse_button = .{ .button = @intCast(@max(button, 0)), .x = 0, .y = 0 } },
        });
    }

    fn scrollCallback(window: ?*c.GLFWwindow, xoffset: f64, yoffset: f64) callconv(.c) void {
        emit(window, .{
            .type = .mouse_scroll,
            .data = .{ .mouse_scroll = .{ .delta_x = @floatCast(xoffset), .delta_y = @floatCast(yoffset) } },
        });
    }

    fn windowSizeCallback(window: ?*c.GLFWwindow, width: c_int, height: c_int) callconv(.c) void {
        emit(window, .{
            .type = .resize,
            .data = .{ .resize = .{
                .width = @intCast(@max(width, 0)),
                .height = @intCast(@max(height, 0)),
            } },
        });
    }

    fn getScale(ptr: *anyopaque) f32 {
        const w = from(ptr).window orelse return 1;
        var x: f32 = 1;
        var y: f32 = 1;
        c.glfwGetWindowContentScale(w, &x, &y);
        return x;
    }

    /// Leaving a windowed window records its place, which going back to windowed restores. Both ways of covering
    /// the screen use the primary monitor: borderless keeps its current resolution, exclusive asks for the
    /// window's own size.
    fn setScreenMode(ptr: *anyopaque, mode: abi_window.c.ke_window_screen_mode) bool {
        const self = from(ptr);
        const w = self.window orelse return false;
        if (mode == abi_window.c.KE_WINDOW_SCREEN_MODE_WINDOWED) {
            c.glfwSetWindowMonitor(w, null, self.windowed.x, self.windowed.y, self.windowed.width, self.windowed.height, c.GLFW_DONT_CARE);
            return true;
        }
        const monitor = c.glfwGetPrimaryMonitor() orelse return false;
        const current = c.glfwGetVideoMode(monitor) orelse return false;
        if (c.glfwGetWindowMonitor(w) == null) {
            c.glfwGetWindowPos(w, &self.windowed.x, &self.windowed.y);
            c.glfwGetWindowSize(w, &self.windowed.width, &self.windowed.height);
        }
        switch (mode) {
            abi_window.c.KE_WINDOW_SCREEN_MODE_BORDERLESS => c.glfwSetWindowMonitor(w, monitor, 0, 0, current.*.width, current.*.height, current.*.refreshRate),
            abi_window.c.KE_WINDOW_SCREEN_MODE_EXCLUSIVE => c.glfwSetWindowMonitor(w, monitor, 0, 0, self.windowed.width, self.windowed.height, c.GLFW_DONT_CARE),
            else => return false,
        }
        return true;
    }

    fn windowFocusCallback(window: ?*c.GLFWwindow, focused: c_int) callconv(.c) void {
        emit(window, .{ .type = if (focused == 0) .focus_lost else .focus_gained });
    }

    fn windowCloseCallback(window: ?*c.GLFWwindow) callconv(.c) void {
        emit(window, .{ .type = .close });
    }
};
