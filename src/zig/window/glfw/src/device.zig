//! The seam between the window core and the platform. A backend supplies a `VTable`, `Device`
//! pairs it with the backend pointer, and the core calls only through that pair. Events leave the
//! backend as `Event` values handed to an `EventSink` while it polls.

const abi_window = @import("abi_window");

/// The window parameters a backend receives when it is started.
pub const Config = struct {
    title: [*:0]const u8,
    width: u32,
    height: u32,
    screen_mode: abi_window.c.ke_window_screen_mode,
};

/// The kinds of event `pollEvents` can deliver.
pub const EventType = enum(u8) {
    close,
    resize,
    focus_gained,
    focus_lost,
    key_down,
    key_up,
    mouse_move,
    mouse_button_down,
    mouse_button_up,
    mouse_scroll,
};

/// One drained event. `type` says which arm of `data` is set; events with no payload, such as
/// close, keep the default arm, "none".
pub const Event = struct {
    type: EventType,
    data: union {
        none: void,
        resize: struct { width: u32, height: u32 },
        key: struct { key_code: u32, alt: bool, ctrl: bool, shift: bool },
        mouse_move: struct { x: f32, y: f32 },
        mouse_button: struct { button: u8, x: f32, y: f32 },
        mouse_scroll: struct { delta_x: f32, delta_y: f32 },
    } = .{ .none = {} },
};

/// Passed by value to `pollEvents` and used only during that call. `ctx` is the caller's own
/// pointer and is handed back unchanged to `on_event`.
pub const EventSink = struct {
    ctx: *anyopaque,
    on_event: *const fn (ctx: *anyopaque, ev: Event) void,
};

/// The operations a backend supplies. `Device` calls each slot with the backend pointer. `destroy`
/// runs after `shutdown`, when `Core` releases the backend.
pub const VTable = struct {
    initialize: *const fn (self: *anyopaque, config: Config) bool,
    shutdown: *const fn (self: *anyopaque) void,
    poll_events: *const fn (self: *anyopaque, sink: EventSink) void,
    should_close: *const fn (self: *anyopaque) bool,
    set_title: *const fn (self: *anyopaque, title: [*:0]const u8) void,
    get_size: *const fn (self: *anyopaque, width: *u32, height: *u32) void,
    get_native_window: *const fn (self: *anyopaque) ?abi_window.c.ke_native_window,
    get_scale: *const fn (self: *anyopaque) f32,
    set_screen_mode: *const fn (self: *anyopaque, mode: abi_window.c.ke_window_screen_mode) bool,
    destroy: *const fn (self: *anyopaque) void,
};

/// Pairs a backend object with its vtable. The backend is borrowed: its owner keeps it alive until
/// `destroy` has run.
pub const Device = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub fn initialize(d: Device, config: Config) bool {
        return d.vtable.initialize(d.ptr, config);
    }
    pub fn shutdown(d: Device) void {
        d.vtable.shutdown(d.ptr);
    }
    pub fn pollEvents(d: Device, sink: EventSink) void {
        d.vtable.poll_events(d.ptr, sink);
    }
    pub fn shouldClose(d: Device) bool {
        return d.vtable.should_close(d.ptr);
    }
    pub fn setTitle(d: Device, title: [*:0]const u8) void {
        d.vtable.set_title(d.ptr, title);
    }
    pub fn getSize(d: Device, width: *u32, height: *u32) void {
        d.vtable.get_size(d.ptr, width, height);
    }
    pub fn getNativeWindow(d: Device) ?abi_window.c.ke_native_window {
        return d.vtable.get_native_window(d.ptr);
    }
    pub fn getScale(d: Device) f32 {
        return d.vtable.get_scale(d.ptr);
    }
    pub fn setScreenMode(d: Device, mode: abi_window.c.ke_window_screen_mode) bool {
        return d.vtable.set_screen_mode(d.ptr, mode);
    }
    pub fn destroy(d: Device) void {
        d.vtable.destroy(d.ptr);
    }
};
