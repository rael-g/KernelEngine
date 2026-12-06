//! A render target whose frame is a view of a texture the caller owns, so drawing into the target
//! draws into that texture.

const abi_render_gpu = @import("abi_render_gpu");
const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_gpu_render_target_texture").logFn };

const abi_gpu_render_target_texture_factory = @import("abi_gpu_render_target_texture_factory");
const abi_render = @import("abi_render");
const abi_result = @import("abi_result");

const frame_readback = @import("frame_readback");
const heap = @import("heap");
const gpa = heap.gpa;
const R = @import("result").Result(.{});
const log = std.log.scoped(.texture_target);

/// The state behind a texture-target handle, allocated by `ke_gpu_render_target_texture_create`
/// and freed by `destroy`. The `vtable` field is handed out, and its `handle` points back here.
/// The device is borrowed; `view` is owned and released through it. `acquired` is true only
/// between `acquire` and `present`. `texture` is borrowed and `readback` serves `read`.
const TextureTarget = struct {
    vtable: abi_render_gpu.c.ke_gpu_render_target,
    device: *abi_render_gpu.c.ke_gpu_device,
    texture: abi_render_gpu.c.ke_gpu_texture,
    readback: frame_readback.Readback,
    view: abi_render.c.ke_gpu_texture_view,
    width: u32,
    height: u32,
    format: abi_render_gpu.c.ke_gpu_texture_format,
    acquired: bool,
};

fn of(self: [*c]abi_render_gpu.c.ke_gpu_render_target) *TextureTarget {
    return @ptrCast(@alignCast(self.*.handle));
}

/// Opens a frame and writes the view built by `ke_gpu_render_target_texture_create`, the same one
/// every frame. Fails as an invalid argument, writing KE_GPU_INVALID_HANDLE, while a frame is
/// already open, leaving that frame open.
fn acquire(self: [*c]abi_render_gpu.c.ke_gpu_render_target, out_view: [*c]abi_render.c.ke_gpu_texture_view) callconv(.c) abi_result.c.ke_result {
    const out = out_view orelse return R.code(error.InvalidArgument);
    out.* = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    if (self == null) return R.code(error.InvalidArgument);
    const t = of(self);
    if (t.acquired) {
        log.warn("a frame is already acquired", .{});
        return R.code(error.InvalidArgument);
    }
    t.acquired = true;
    out.* = t.view;
    return R.ok;
}

/// Closes the frame that `acquire` opened. Fails as an invalid argument, leaving the flag clear,
/// when no frame is open. It submits nothing of the frame's, and copies the texture only when `read`
/// asked for it.
fn present(self: [*c]abi_render_gpu.c.ke_gpu_render_target) callconv(.c) abi_result.c.ke_result {
    if (self == null) return R.code(error.InvalidArgument);
    const t = of(self);
    if (!t.acquired) {
        log.warn("no frame is acquired", .{});
        return R.code(error.InvalidArgument);
    }
    t.acquired = false;
    t.readback.capture(t.texture, t.width, t.height, t.format);
    return R.ok;
}

/// Reports the size copied at creation; a null output is skipped.
fn size(self: [*c]abi_render_gpu.c.ke_gpu_render_target, out_w: [*c]u32, out_h: [*c]u32) callconv(.c) void {
    const t = of(self);
    if (out_w != null) out_w.* = t.width;
    if (out_h != null) out_h.* = t.height;
}

/// Reports the format copied at creation.
fn format(self: [*c]abi_render_gpu.c.ke_gpu_render_target) callconv(.c) abi_render_gpu.c.ke_gpu_texture_format {
    return of(self).format;
}

/// Answers through the shared read-back of the frames this target presents. The texture needs
/// KE_GPU_TEXTURE_USAGE_COPY_SRC.
fn read(self: [*c]abi_render_gpu.c.ke_gpu_render_target, out_pixels: [*c]u8, capacity: usize, out_size: [*c]usize) callconv(.c) abi_result.c.ke_result {
    if (self == null) return R.code(error.InvalidArgument);
    const t = of(self);
    return t.readback.read(t.format, out_pixels, capacity, if (out_size == null) null else out_size);
}

/// Runs through the handle's `destroy` field, not through the vtable. Releases the view and frees
/// the target, after which the handle's `ref` is dangling.
fn destroy(self: [*c]abi_render_gpu.c.ke_gpu_render_target) callconv(.c) void {
    const t = of(self);
    t.readback.deinit();
    t.device.destroy_texture_view.?(t.device, t.view);
    gpa.destroy(t);
}

/// Builds the color view of the texture, then allocates the target, so a failed allocation has
/// only the view to undo. Fails as an invalid argument when the device is missing
/// or the texture, the format or either size is unset, with the device's code when it yields no
/// color view, and as out of memory when the allocation fails. A failure leaves the handle zeroed,
/// with no view or target left allocated.
export fn ke_gpu_render_target_texture_create(
    device: ?*abi_render_gpu.c.ke_gpu_device,
    texture: abi_render_gpu.c.ke_gpu_texture,
    width: u32,
    height: u32,
    texture_format: abi_render_gpu.c.ke_gpu_texture_format,
    out_target: [*c]abi_render_gpu.c.ke_gpu_render_target_handle,
) abi_result.c.ke_result {
    const out = out_target orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    const dev = device orelse return R.code(error.InvalidArgument);
    const p: Target = .{ .texture = texture, .width = width, .height = height, .format = texture_format };
    if (p.texture == abi_render_gpu.c.KE_GPU_INVALID_HANDLE or p.format == abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_INVALID or p.width == 0 or p.height == 0)
        return R.code(error.InvalidArgument);
    var view: abi_render.c.ke_gpu_texture_view = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    const made = dev.create_texture_view.?(dev, p.texture, &abi_render_gpu.c.ke_gpu_texture_view_desc{
        .label = "texture_target.view",
        .format = p.format,
        .dimension = abi_render_gpu.c.KE_GPU_TEXTURE_DIM_2D,
        .aspect = abi_render_gpu.c.KE_GPU_TEXTURE_ASPECT_COLOR,
        .base_mip_level = 0,
        .mip_level_count = 1,
        .base_array_layer = 0,
        .array_layer_count = 1,
    }, &view);
    if (made != R.ok) return made;
    const t = gpa.create(TextureTarget) catch |err| {
        dev.destroy_texture_view.?(dev, view);
        return R.code(err);
    };
    t.* = .{
        .vtable = .{ .handle = t, .acquire = acquire, .present = present, .size = size, .format = format, .read = read },
        .device = dev,
        .texture = p.texture,
        .readback = frame_readback.Readback.init(dev),
        .view = view,
        .width = p.width,
        .height = p.height,
        .format = p.format,
        .acquired = false,
    };
    out.* = .{ .ref = &t.vtable, .destroy = destroy };
    return R.ok;
}

const testing = std.testing;
const zsub = @import("zsub");

const DeviceSub = zsub.For(abi_render_gpu.c.ke_gpu_device);

fn substituteDevice(dev: *DeviceSub) !void {
    try dev.init();
    _ = dev.when(.create_texture_view).writesFresh(3);
}

const EncoderSub = zsub.For(abi_render_gpu.c.ke_gpu_command_encoder);

const Readable = struct {
    device: DeviceSub = undefined,
    encoder: EncoderSub = undefined,
    memory: [alignment * 2]u8 = undefined,
    on_ready: abi_render_gpu.c.ke_gpu_buffer_mapped_func = null,
    user: ?*anyopaque = null,

    const alignment = 256;

    fn noopEncoder(_: [*c]abi_render_gpu.c.ke_gpu_command_encoder) callconv(.c) void {}
    fn noopCommand(_: [*c]abi_render_gpu.c.ke_gpu_command_buffer) callconv(.c) void {}

    fn capabilities(_: *Readable, args: DeviceSub.Args(.get_capabilities)) void {
        args.@"1".?.*.copy_bytes_per_row_alignment = alignment;
    }
    fn mapStarted(r: *Readable, args: DeviceSub.Args(.map_buffer_read)) void {
        r.on_ready = args.@"4";
        r.user = args.@"5";
    }
    fn mapped(r: *Readable, _: DeviceSub.Args(.map_buffer)) ?*anyopaque {
        return &r.memory;
    }
    fn deliver(r: *Readable) void {
        const callback = r.on_ready orelse return;
        r.on_ready = null;
        callback(abi_result.c.KE_OK, 1, r.user);
    }
    fn polled(r: *Readable, _: DeviceSub.Args(.queue_poll)) void {
        r.deliver();
    }
    fn waited(r: *Readable, _: DeviceSub.Args(.queue_wait_idle)) void {
        r.deliver();
    }

    fn setUp(r: *Readable) !void {
        try substituteDevice(&r.device);
        try r.encoder.init();
        for (&r.memory, 0..) |*byte, i| byte.* = @truncate(i);
        _ = r.device.when(.get_capabilities).doesWith(r, capabilities);
        _ = r.device.when(.create_buffer).writesFresh(2);
        _ = r.device.when(.create_command_encoder).writes(2, .{ .ref = r.encoder.api(), .destroy = noopEncoder });
        _ = r.device.when(.get_default_queue).returns(1);
        _ = r.device.when(.map_buffer_read).doesWith(r, mapStarted);
        _ = r.device.when(.map_buffer).doesWith(r, mapped);
        _ = r.device.when(.queue_poll).doesWith(r, polled);
        _ = r.device.when(.queue_wait_idle).doesWith(r, waited);
        _ = r.encoder.when(.finish).writes(1, .{ .ref = @ptrFromInt(8), .destroy = noopCommand });
    }

    fn tearDown(r: *Readable) void {
        r.encoder.deinit();
        r.device.deinit();
    }
};

const Target = struct {
    texture: abi_render_gpu.c.ke_gpu_texture,
    width: u32,
    height: u32,
    format: abi_render_gpu.c.ke_gpu_texture_format,
};

fn createdOn(device: ?*abi_render_gpu.c.ke_gpu_device, p: *const Target, out: *abi_render_gpu.c.ke_gpu_render_target_handle) abi_result.c.ke_result {
    return ke_gpu_render_target_texture_create(device, p.texture, p.width, p.height, p.format, out);
}

fn validParams() Target {
    return .{ .texture = 7, .width = 64, .height = 32, .format = abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA8_UNORM };
}

test "a texture target hands out one view per frame, reports the texture's size and format, and releases its view" {
    var dev: DeviceSub = undefined;
    try substituteDevice(&dev);
    defer dev.deinit();
    const p = validParams();
    var h: abi_render_gpu.c.ke_gpu_render_target_handle = undefined;
    try R.check(createdOn(dev.api(), &p, &h));
    const t = h.ref orelse return error.TestUnexpectedResult;

    var w: u32 = 0;
    var ht: u32 = 0;
    t.*.size.?(t, &w, &ht);
    try testing.expectEqual(@as(u32, 64), w);
    try testing.expectEqual(@as(u32, 32), ht);
    try testing.expectEqual(@as(abi_render_gpu.c.ke_gpu_texture_format, abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA8_UNORM), t.*.format.?(t));

    var first: abi_render.c.ke_gpu_texture_view = undefined;
    try R.check(t.*.acquire.?(t, &first));
    try testing.expect(first != abi_render_gpu.c.KE_GPU_INVALID_HANDLE);
    try R.check(t.*.present.?(t));
    var second: abi_render.c.ke_gpu_texture_view = undefined;
    try R.check(t.*.acquire.?(t, &second));
    try testing.expectEqual(first, second);
    try R.check(t.*.present.?(t));

    h.destroy.?(t);
    try dev.received(.create_texture_view).times(1);
    try dev.received(.destroy_texture_view).sameAs(dev.received(.create_texture_view));
    try heap.expectNoLeaks();
}

test "a texture target refuses a second acquire and a present without a frame" {
    var dev: DeviceSub = undefined;
    try substituteDevice(&dev);
    defer dev.deinit();
    const p = validParams();
    var h: abi_render_gpu.c.ke_gpu_render_target_handle = undefined;
    try R.check(createdOn(dev.api(), &p, &h));
    const t = h.ref orelse return error.TestUnexpectedResult;
    defer h.destroy.?(t);

    try testing.expectError(error.InvalidArgument, R.check(t.*.present.?(t)));

    var view: abi_render.c.ke_gpu_texture_view = undefined;
    try R.check(t.*.acquire.?(t, &view));
    try testing.expectError(error.InvalidArgument, R.check(t.*.acquire.?(t, &view)));
    try testing.expectEqual(@as(abi_render.c.ke_gpu_texture_view, abi_render_gpu.c.KE_GPU_INVALID_HANDLE), view);
}

test "a texture target without a device, texture, format or size is refused and leaves nothing behind" {
    var dev: DeviceSub = undefined;
    try substituteDevice(&dev);
    defer dev.deinit();
    const valid = validParams();
    var cases = [_]Target{ valid, valid, valid, valid };
    cases[0].texture = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    cases[1].format = abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_INVALID;
    cases[2].width = 0;
    cases[3].height = 0;
    var h: abi_render_gpu.c.ke_gpu_render_target_handle = undefined;
    for (&cases) |*p| {
        try testing.expectError(error.InvalidArgument, R.check(createdOn(dev.api(), p, &h)));
        try testing.expect(h.ref == null);
    }
    try testing.expectError(error.InvalidArgument, R.check(createdOn(null, &valid, &h)));
    try dev.received(.destroy_texture_view).sameAs(dev.received(.create_texture_view));
    try heap.expectNoLeaks();
}

test "a texture target copies its texture at the present a read asked for and hands the pixels back" {
    var r: Readable = .{};
    try r.setUp();
    defer r.tearDown();
    var p = validParams();
    p.width = 4;
    p.height = 2;
    var h: abi_render_gpu.c.ke_gpu_render_target_handle = undefined;
    try R.check(createdOn(r.device.api(), &p, &h));
    const t = h.ref orelse return error.TestUnexpectedResult;
    var view: abi_render.c.ke_gpu_texture_view = undefined;
    var pixels: [4 * 2 * 4]u8 = undefined;
    var bytes: usize = 0;

    try R.check(t.*.acquire.?(t, &view));
    try R.check(t.*.present.?(t));
    try r.device.received(.create_buffer).never();

    try testing.expectError(error.Pending, R.check(t.*.read.?(t, &pixels, pixels.len, &bytes)));
    try r.device.received(.create_buffer).never();
    try R.check(t.*.acquire.?(t, &view));
    try R.check(t.*.present.?(t));
    try r.device.received(.create_buffer).times(1);
    try r.encoder.received(.copy_texture_to_buffer).times(1);
    try testing.expectEqual(@as(abi_render_gpu.c.ke_gpu_texture, 7), r.encoder.received(.copy_texture_to_buffer).lastArgs().?.@"1");

    try R.check(t.*.read.?(t, &pixels, pixels.len, &bytes));
    try testing.expectEqual(pixels.len, bytes);
    for (0..2) |y| {
        for (0..16) |x| try testing.expectEqual(@as(u8, @truncate(y * Readable.alignment + x)), pixels[y * 16 + x]);
    }

    try R.check(t.*.acquire.?(t, &view));
    try R.check(t.*.present.?(t));
    try r.device.received(.create_buffer).times(1);

    try testing.expectError(error.Pending, R.check(t.*.read.?(t, &pixels, pixels.len, &bytes)));
    try R.check(t.*.acquire.?(t, &view));
    try R.check(t.*.present.?(t));
    h.destroy.?(t);
    try r.device.received(.destroy_buffer).sameAs(r.device.received(.create_buffer));
    try heap.expectNoLeaks();
}

test "a texture target refuses a read into too small a capacity and a read of a null buffer" {
    var r: Readable = .{};
    try r.setUp();
    defer r.tearDown();
    const p = validParams();
    var h: abi_render_gpu.c.ke_gpu_render_target_handle = undefined;
    try R.check(createdOn(r.device.api(), &p, &h));
    const t = h.ref orelse return error.TestUnexpectedResult;
    defer h.destroy.?(t);
    var view: abi_render.c.ke_gpu_texture_view = undefined;
    var pixels: [64 * 32 * 4]u8 = undefined;
    var bytes: usize = 0;

    try testing.expectError(error.InvalidArgument, R.check(t.*.read.?(t, null, 0, &bytes)));
    try testing.expectError(error.Pending, R.check(t.*.read.?(t, &pixels, pixels.len, &bytes)));
    try R.check(t.*.acquire.?(t, &view));
    try R.check(t.*.present.?(t));
    try testing.expectError(error.OutOfMemory, R.check(t.*.read.?(t, &pixels, 10, &bytes)));
    try testing.expectEqual(pixels.len, bytes);
    try R.check(t.*.read.?(t, &pixels, pixels.len, &bytes));
}
