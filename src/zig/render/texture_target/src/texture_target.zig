//! A render target whose frame is a view of a texture the caller owns, so drawing into the target
//! draws into that texture.

const abi_render_gpu = @import("abi_render_gpu");
const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_gpu_render_target_texture").logFn };

const abi_gpu_render_target_texture_factory = @import("abi_gpu_render_target_texture_factory");
const abi_render = @import("abi_render");
const abi_part = @import("abi_part");
const abi_result = @import("abi_result");
const abi_settings = @import("abi_settings");
const part = @import("part");
const settings_schema = @import("settings_schema");

const frame_readback = @import("frame_readback");
const heap = @import("heap");
const gpa = heap.gpa;
const R = @import("result").Result(.{});
const log = std.log.scoped(.texture_target);

/// The state behind a texture-target handle, allocated by `ke_gpu_render_target_texture_create`
/// and freed by `destroy`. The `vtable` field is handed out, and its `handle` points back here.
/// The device is borrowed; `texture` and `view` are owned and released through it. `acquired` is true only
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

/// Runs through the handle's `destroy` field, not through the vtable. Releases the view and the
/// texture and frees the target, after which the handle's `ref` is dangling.
fn destroy(self: [*c]abi_render_gpu.c.ke_gpu_render_target) callconv(.c) void {
    const t = of(self);
    t.readback.deinit();
    t.device.destroy_texture_view.?(t.device, t.view);
    t.device.destroy_texture.?(t.device, t.texture);
    gpa.destroy(t);
}

/// What a person writes for the target in the project file: the size and format of the texture it
/// creates, which is the target's frame.
const TextureSettings = struct {
    width: u32 = 256,
    height: u32 = 256,
    format: enum { rgba8_unorm, rgba8_srgb, bgra8_unorm, rgba16_float, rgba32_float } = .rgba8_unorm,

    pub const ranges = .{ .width = .{ 1, 16384 }, .height = .{ 1, 16384 } };
};

fn formatOf(name: @FieldType(TextureSettings, "format")) abi_render_gpu.c.ke_gpu_texture_format {
    return switch (name) {
        .rgba8_unorm => abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA8_UNORM,
        .rgba8_srgb => abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA8_SRGB,
        .bgra8_unorm => abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_BGRA8_UNORM,
        .rgba16_float => abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA16_FLOAT,
        .rgba32_float => abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA32_FLOAT,
    };
}

/// Reads the settings, creates the texture and its color view, then allocates the target, so a failed
/// step undoes only what the steps before it made. Fails as an invalid argument when the device or the
/// settings are missing or the settings are refused, with the device's code when it yields no texture
/// or color view, and as out of memory when the allocation fails. A failure leaves the handle zeroed,
/// with no texture, view or target left allocated.
export fn ke_gpu_render_target_texture_create(
    device: ?*abi_render_gpu.c.ke_gpu_device,
    settings: ?*abi_settings.c.ke_settings,
    out_target: ?*abi_render_gpu.c.ke_gpu_render_target_handle,
) callconv(.c) abi_result.c.ke_result {
    const out = out_target orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    const dev = device orelse return R.code(error.InvalidArgument);
    const given = settings_schema.read(TextureSettings, settings orelse {
        log.warn("no settings", .{});
        return R.code(error.InvalidArgument);
    }) catch |err| return R.code(err);
    const texture_format = formatOf(given.format);
    var texture: abi_render_gpu.c.ke_gpu_texture = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    const created = dev.create_texture.?(dev, &abi_render_gpu.c.ke_gpu_texture_desc{
        .label = "texture_target.texture",
        .width = given.width,
        .height = given.height,
        .depth_or_array_layers = 1,
        .format = texture_format,
        .dimension = abi_render_gpu.c.KE_GPU_TEXTURE_DIM_2D,
        .usage = abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_COLOR_ATTACH | abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_COPY_SRC,
        .mip_level_count = 1,
        .sample_count = 1,
    }, &texture);
    if (created != R.ok) return created;
    var view: abi_render.c.ke_gpu_texture_view = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    const made = dev.create_texture_view.?(dev, texture, &abi_render_gpu.c.ke_gpu_texture_view_desc{
        .label = "texture_target.view",
        .format = texture_format,
        .dimension = abi_render_gpu.c.KE_GPU_TEXTURE_DIM_2D,
        .aspect = abi_render_gpu.c.KE_GPU_TEXTURE_ASPECT_COLOR,
        .base_mip_level = 0,
        .mip_level_count = 1,
        .base_array_layer = 0,
        .array_layer_count = 1,
    }, &view);
    if (made != R.ok) {
        dev.destroy_texture.?(dev, texture);
        return made;
    }
    const t = gpa.create(TextureTarget) catch |err| {
        dev.destroy_texture_view.?(dev, view);
        dev.destroy_texture.?(dev, texture);
        return R.code(err);
    };
    t.* = .{
        .vtable = .{ .handle = t, .acquire = acquire, .present = present, .size = size, .format = format, .read = read },
        .device = dev,
        .texture = texture,
        .readback = frame_readback.Readback.init(dev),
        .view = view,
        .width = given.width,
        .height = given.height,
        .format = texture_format,
        .acquired = false,
    };
    out.* = .{ .ref = &t.vtable, .destroy = destroy };
    return R.ok;
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_gpu_render_target_texture_create, .{ .name = "gpu_render_target_texture", .slots = &.{"device"}, .set_log = @ptrCast(&@import("log").Destination("ke_gpu_render_target_texture").setLogCallback) }),
};

/// The library's parts.
export fn ke_gpu_render_target_texture_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

const testing = std.testing;
const zsub = @import("zsub");

const DeviceSub = zsub.For(abi_render_gpu.c.ke_gpu_device);

fn substituteDevice(dev: *DeviceSub) !void {
    try dev.init();
    _ = dev.when(.create_texture).writesFresh(2);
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
    width: i64,
    height: i64,
    format: [:0]const u8,
};

fn createdOn(device: ?*abi_render_gpu.c.ke_gpu_device, p: *const Target, out: *abi_render_gpu.c.ke_gpu_render_target_handle) abi_result.c.ke_result {
    var fixed = settings_schema.Fixed.init(&.{
        .{ .key = "width", .value = .{ .int = p.width } },
        .{ .key = "height", .value = .{ .int = p.height } },
        .{ .key = "format", .value = .{ .string = p.format } },
    });
    return ke_gpu_render_target_texture_create(device, &fixed.api, out);
}

fn validParams() Target {
    return .{ .width = 64, .height = 32, .format = "rgba8_unorm" };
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

test "a texture target creates its own texture from its settings and releases it with the view" {
    var dev: DeviceSub = undefined;
    try substituteDevice(&dev);
    defer dev.deinit();
    var p = validParams();
    p.format = "bgra8_unorm";
    var h: abi_render_gpu.c.ke_gpu_render_target_handle = undefined;
    try R.check(createdOn(dev.api(), &p, &h));
    const t = h.ref orelse return error.TestUnexpectedResult;
    try testing.expectEqual(@as(abi_render_gpu.c.ke_gpu_texture_format, abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_BGRA8_UNORM), t.*.format.?(t));
    const desc = dev.received(.create_texture).lastArgs().?.@"1".?.*;
    try testing.expectEqual(@as(u32, 64), desc.width);
    try testing.expectEqual(@as(u32, 32), desc.height);
    try testing.expectEqual(abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_BGRA8_UNORM, desc.format);
    try testing.expect(desc.usage & abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_COLOR_ATTACH != 0);
    try testing.expect(desc.usage & abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_COPY_SRC != 0);
    h.destroy.?(t);
    try dev.received(.destroy_texture).sameAs(dev.received(.create_texture));
    try dev.received(.destroy_texture_view).sameAs(dev.received(.create_texture_view));
    try heap.expectNoLeaks();
}

test "a texture target without a device or settings, with a size or format out of range or a key it does not read is refused and leaves nothing behind" {
    var dev: DeviceSub = undefined;
    try substituteDevice(&dev);
    defer dev.deinit();
    const valid = validParams();
    var cases = [_]Target{ valid, valid, valid, valid };
    cases[0].format = "invalid";
    cases[1].format = "d32_float";
    cases[2].width = 0;
    cases[3].height = 0;
    var h: abi_render_gpu.c.ke_gpu_render_target_handle = undefined;
    for (&cases) |*p| {
        try testing.expectError(error.InvalidArgument, R.check(createdOn(dev.api(), p, &h)));
        try testing.expect(h.ref == null);
    }
    var unknown = settings_schema.Fixed.init(&.{.{ .key = "depth", .value = .{ .int = 1 } }});
    try testing.expectError(error.InvalidArgument, R.check(ke_gpu_render_target_texture_create(dev.api(), &unknown.api, &h)));
    try testing.expect(h.ref == null);
    try testing.expectError(error.InvalidArgument, R.check(ke_gpu_render_target_texture_create(dev.api(), null, &h)));
    try testing.expectError(error.InvalidArgument, R.check(createdOn(null, &valid, &h)));
    try dev.received(.create_texture).never();
    try heap.expectNoLeaks();
}

test "a texture target the device cannot give a texture or a view for leaves nothing behind" {
    var dev: DeviceSub = undefined;
    try substituteDevice(&dev);
    defer dev.deinit();
    var h: abi_render_gpu.c.ke_gpu_render_target_handle = undefined;
    const p = validParams();

    _ = dev.when(.create_texture_view).returns(R.code(error.General));
    try testing.expectError(error.General, R.check(createdOn(dev.api(), &p, &h)));
    try testing.expect(h.ref == null);
    try dev.received(.destroy_texture).sameAs(dev.received(.create_texture));

    _ = dev.when(.create_texture).returns(R.code(error.OutOfMemory));
    try testing.expectError(error.OutOfMemory, R.check(createdOn(dev.api(), &p, &h)));
    try testing.expect(h.ref == null);
    try dev.received(.destroy_texture).times(1);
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
    try testing.expect(r.encoder.received(.copy_texture_to_buffer).lastArgs().?.@"1" != abi_render_gpu.c.KE_GPU_INVALID_HANDLE);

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
