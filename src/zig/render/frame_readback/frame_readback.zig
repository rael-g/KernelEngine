//! The read-back of a presented frame that every render target able to copy its frame shares: a
//! request made through `read`, the copy recorded once the target presents, and the pixels handed
//! back when the device has mapped the staging buffer.

const std = @import("std");
const gpu = @import("abi_render_gpu").c;
const abi_result = @import("abi_result");

const R = @import("result").Result(.{});
const log = std.log.scoped(.frame_readback);

/// Bytes one texel of `format` takes in the staging buffer, or null for a format a frame is not read
/// back in: depth, stencil and compressed formats.
pub fn texelBytes(format: gpu.ke_gpu_texture_format) ?u32 {
    return switch (format) {
        gpu.KE_GPU_TEXTURE_FORMAT_R8_UNORM => 1,
        gpu.KE_GPU_TEXTURE_FORMAT_R16_FLOAT => 2,
        gpu.KE_GPU_TEXTURE_FORMAT_RGBA8_UNORM,
        gpu.KE_GPU_TEXTURE_FORMAT_RGBA8_SRGB,
        gpu.KE_GPU_TEXTURE_FORMAT_BGRA8_UNORM,
        gpu.KE_GPU_TEXTURE_FORMAT_R32_FLOAT,
        => 4,
        gpu.KE_GPU_TEXTURE_FORMAT_RGBA16_FLOAT, gpu.KE_GPU_TEXTURE_FORMAT_RG32_FLOAT => 8,
        gpu.KE_GPU_TEXTURE_FORMAT_RGBA32_FLOAT => 16,
        else => null,
    };
}

const Phase = enum { idle, requested, mapping, mapped, failed };

/// The read-back state of one render target, embedded in the target, which must not move while a
/// copy is in flight. The device is borrowed. `phase` moves idle, requested by `read`, mapping once
/// `capture` submitted the copy, mapped when the device delivered it, and back to idle when the
/// pixels were handed out; `failed` holds the code of a request that could not be served until
/// `read` reports it. `staging` is owned and exists in `mapping` and `mapped` only.
pub const Readback = struct {
    device: *gpu.ke_gpu_device,
    phase: Phase = .idle,
    staging: gpu.ke_gpu_buffer = gpu.KE_GPU_INVALID_HANDLE,
    padded_row: u32 = 0,
    width: u32 = 0,
    height: u32 = 0,
    texel_bytes: u32 = 0,
    delivered: bool = false,
    mapped_code: abi_result.c.ke_result = R.ok,
    failure: abi_result.c.ke_result = R.ok,

    pub fn init(device: *gpu.ke_gpu_device) Readback {
        return .{ .device = device };
    }

    /// Waits for a copy still in flight, so the device never calls back into freed memory, and
    /// releases the staging buffer.
    pub fn deinit(self: *Readback) void {
        if (self.phase == .mapping) {
            const queue = self.device.get_default_queue.?(self.device);
            while (!self.delivered) self.device.queue_wait_idle.?(self.device, queue);
        }
        self.release();
    }

    /// True between the first `read` of a request and the `capture` that serves it.
    pub fn requested(self: *const Readback) bool {
        return self.phase == .requested;
    }

    fn release(self: *Readback) void {
        if (self.staging != gpu.KE_GPU_INVALID_HANDLE) self.device.destroy_buffer.?(self.device, self.staging);
        self.staging = gpu.KE_GPU_INVALID_HANDLE;
        self.phase = .idle;
    }

    fn fail(self: *Readback, err: R.Error, comptime msg: []const u8) void {
        log.warn(msg, .{});
        self.release();
        self.failure = R.code(err);
        self.phase = .failed;
    }

    fn onMapped(result: abi_result.c.ke_result, _: gpu.ke_gpu_buffer, user: ?*anyopaque) callconv(.c) void {
        const self: *Readback = @ptrCast(@alignCast(user.?));
        self.mapped_code = result;
        self.delivered = true;
    }

    /// Runs once the frame's command buffers were submitted and only when `requested` is true:
    /// copies the `width` by `height` frame in `texture` into a new staging buffer, submits the
    /// copy and starts mapping the buffer. A copy that cannot be recorded leaves the request failed,
    /// and the next `read` reports why. The texture needs KE_GPU_TEXTURE_USAGE_COPY_SRC.
    pub fn capture(self: *Readback, texture: gpu.ke_gpu_texture, width: u32, height: u32, format: gpu.ke_gpu_texture_format) void {
        if (self.phase != .requested) return;
        const bytes = texelBytes(format) orelse return self.fail(error.NotSupported, "frame readback: the format has no texel size");
        const dev = self.device;
        var caps = std.mem.zeroes(gpu.ke_gpu_capabilities);
        dev.get_capabilities.?(dev, &caps);
        const align_to = @max(caps.copy_bytes_per_row_alignment, 1);
        const row = width * bytes;
        self.padded_row = (row + align_to - 1) / align_to * align_to;
        self.width = width;
        self.height = height;
        self.texel_bytes = bytes;
        const total: usize = @as(usize, self.padded_row) * height;

        var staging: gpu.ke_gpu_buffer = gpu.KE_GPU_INVALID_HANDLE;
        const made = dev.create_buffer.?(dev, &gpu.ke_gpu_buffer_desc{
            .label = "frame_readback.staging",
            .initial_data = null,
            .size = total,
            .usage = gpu.KE_GPU_BUFFER_USAGE_COPY_DST | gpu.KE_GPU_BUFFER_USAGE_MAP_READ,
            .mapped_at_creation = false,
        }, &staging);
        if (made != R.ok or staging == gpu.KE_GPU_INVALID_HANDLE) return self.fail(error.General, "frame readback: the staging buffer was refused");
        self.staging = staging;

        var encoder: gpu.ke_gpu_command_encoder_handle = .{ .ref = null, .destroy = null };
        if (dev.create_command_encoder.?(dev, "frame_readback.copy", &encoder) != R.ok or encoder.ref == null)
            return self.fail(error.General, "frame readback: no command encoder");
        const enc = encoder.ref.?;
        defer encoder.destroy.?(enc);
        if (enc.copy_texture_to_buffer.?(enc, texture, 0, 0, 0, staging, 0, self.padded_row, width, height) != R.ok)
            return self.fail(error.General, "frame readback: the copy was refused");
        var command: gpu.ke_gpu_command_buffer_handle = .{ .ref = null, .destroy = null };
        if (enc.finish.?(enc, &command) != R.ok or command.ref == null)
            return self.fail(error.General, "frame readback: the copy could not be finished");
        defer command.destroy.?(command.ref);
        var submitted = [_]?*gpu.ke_gpu_command_buffer{command.ref};
        dev.queue_submit.?(dev, dev.get_default_queue.?(dev), @ptrCast(&submitted), 1);
        self.delivered = false;
        self.mapped_code = R.ok;
        self.phase = .mapping;
        dev.map_buffer_read.?(dev, staging, 0, total, onMapped, self);
    }

    /// The `read` slot of a render target of `width` by `height` texels of `format`. See the
    /// contract for what each answer means.
    pub fn read(self: *Readback, format: gpu.ke_gpu_texture_format, out_pixels: ?[*]u8, capacity: usize, out_size: ?*usize) abi_result.c.ke_result {
        const out = out_pixels orelse return R.code(error.InvalidArgument);
        switch (self.phase) {
            .idle => {
                if (texelBytes(format) == null) {
                    log.warn("frame readback: the format has no texel size", .{});
                    return R.code(error.NotSupported);
                }
                self.phase = .requested;
                return R.code(error.Pending);
            },
            .requested => return R.code(error.Pending),
            .failed => {
                self.phase = .idle;
                return self.failure;
            },
            .mapping => {
                self.device.queue_poll.?(self.device, self.device.get_default_queue.?(self.device));
                if (!self.delivered) return R.code(error.Pending);
                if (self.mapped_code != R.ok) {
                    const code = self.mapped_code;
                    log.warn("frame readback: the staging buffer could not be mapped", .{});
                    self.release();
                    return code;
                }
                self.phase = .mapped;
            },
            .mapped => {},
        }
        const row = self.width * self.texel_bytes;
        const need: usize = @as(usize, row) * self.height;
        if (out_size) |s| s.* = need;
        if (capacity < need) {
            log.warn("frame readback: {d} bytes of capacity for an image of {d}", .{ capacity, need });
            return R.code(error.OutOfMemory);
        }
        const total: usize = @as(usize, self.padded_row) * self.height;
        const mapped: [*]const u8 = @ptrCast(self.device.map_buffer.?(self.device, self.staging, 0, total) orelse {
            self.release();
            log.warn("frame readback: the mapped range is unavailable", .{});
            return R.code(error.General);
        });
        for (0..self.height) |y| @memcpy(out[y * row ..][0..row], mapped[y * self.padded_row ..][0..row]);
        self.device.unmap_buffer.?(self.device, self.staging);
        self.release();
        return R.ok;
    }
};

const testing = std.testing;
const zsub = @import("zsub");

const DeviceSub = zsub.For(gpu.ke_gpu_device);
const EncoderSub = zsub.For(gpu.ke_gpu_command_encoder);

const image_width: u32 = 3;
const image_height: u32 = 2;
const padded: u32 = 256;

const Rig = struct {
    device: DeviceSub = undefined,
    encoder: EncoderSub = undefined,
    memory: [padded * image_height]u8 = undefined,
    on_ready: gpu.ke_gpu_buffer_mapped_func = null,
    user: ?*anyopaque = null,

    fn noopEncoder(_: [*c]gpu.ke_gpu_command_encoder) callconv(.c) void {}
    fn noopCommand(_: [*c]gpu.ke_gpu_command_buffer) callconv(.c) void {}

    fn capabilities(_: *Rig, args: DeviceSub.Args(.get_capabilities)) void {
        args.@"1".?.*.copy_bytes_per_row_alignment = padded;
    }
    fn mapStarted(rig: *Rig, args: DeviceSub.Args(.map_buffer_read)) void {
        rig.on_ready = args.@"4";
        rig.user = args.@"5";
    }
    fn mapped(rig: *Rig, _: DeviceSub.Args(.map_buffer)) ?*anyopaque {
        return &rig.memory;
    }
    fn waited(rig: *Rig, _: DeviceSub.Args(.queue_wait_idle)) void {
        rig.deliver(R.ok);
    }

    fn deliver(rig: *Rig, code: abi_result.c.ke_result) void {
        const callback = rig.on_ready orelse return;
        rig.on_ready = null;
        callback(code, 1, rig.user);
    }

    fn setUp(rig: *Rig) !void {
        try rig.device.init();
        try rig.encoder.init();
        for (&rig.memory, 0..) |*byte, i| byte.* = if (i % padded < image_width * 4) @truncate(i % padded) else 0xEE;
        _ = rig.device.when(.get_capabilities).doesWith(rig, capabilities);
        _ = rig.device.when(.create_buffer).writesFresh(2);
        _ = rig.device.when(.create_command_encoder).writes(2, .{ .ref = rig.encoder.api(), .destroy = noopEncoder });
        _ = rig.device.when(.get_default_queue).returns(1);
        _ = rig.device.when(.map_buffer_read).doesWith(rig, mapStarted);
        _ = rig.device.when(.map_buffer).doesWith(rig, mapped);
        _ = rig.device.when(.queue_wait_idle).doesWith(rig, waited);
        _ = rig.encoder.when(.finish).writes(1, .{ .ref = @ptrFromInt(8), .destroy = noopCommand });
    }

    fn tearDown(rig: *Rig) void {
        rig.encoder.deinit();
        rig.device.deinit();
    }
};

const rgba8 = gpu.KE_GPU_TEXTURE_FORMAT_RGBA8_UNORM;

test "a frame is copied only after a read asked for it, and its rows come back without padding" {
    var rig: Rig = .{};
    try rig.setUp();
    defer rig.tearDown();
    var rb = Readback.init(rig.device.api());
    var pixels: [image_width * image_height * 4]u8 = undefined;
    var size: usize = 0;

    rb.capture(7, image_width, image_height, rgba8);
    try rig.device.received(.create_buffer).never();

    try testing.expectError(error.Pending, R.check(rb.read(rgba8, &pixels, pixels.len, &size)));
    try rig.device.received(.create_buffer).never();
    try testing.expect(rb.requested());
    try testing.expectError(error.Pending, R.check(rb.read(rgba8, &pixels, pixels.len, &size)));

    rb.capture(7, image_width, image_height, rgba8);
    try rig.device.received(.create_buffer).times(1);
    try rig.encoder.received(.copy_texture_to_buffer).times(1);
    try testing.expectEqual(padded, rig.encoder.received(.copy_texture_to_buffer).lastArgs().?.@"7");
    try rig.device.received(.queue_submit).times(1);
    try rig.device.received(.map_buffer_read).times(1);

    try testing.expectError(error.Pending, R.check(rb.read(rgba8, &pixels, pixels.len, &size)));
    rig.deliver(R.ok);
    try R.check(rb.read(rgba8, &pixels, pixels.len, &size));
    try testing.expectEqual(pixels.len, size);
    for (0..image_height) |y| {
        for (0..image_width * 4) |x| try testing.expectEqual(@as(u8, @truncate(x)), pixels[y * image_width * 4 + x]);
    }
    try rig.device.received(.destroy_buffer).sameAs(rig.device.received(.create_buffer));

    try testing.expectError(error.Pending, R.check(rb.read(rgba8, &pixels, pixels.len, &size)));
    rb.capture(7, image_width, image_height, rgba8);
    try rig.device.received(.create_buffer).times(2);
    rb.deinit();
    try rig.device.received(.destroy_buffer).sameAs(rig.device.received(.create_buffer));
}

test "a capacity smaller than the image answers out of memory with the size needed and keeps the frame" {
    var rig: Rig = .{};
    try rig.setUp();
    defer rig.tearDown();
    var rb = Readback.init(rig.device.api());
    var pixels: [image_width * image_height * 4]u8 = undefined;
    var size: usize = 0;
    try testing.expectError(error.Pending, R.check(rb.read(rgba8, &pixels, pixels.len, &size)));
    rb.capture(7, image_width, image_height, rgba8);
    rig.deliver(R.ok);

    try testing.expectError(error.OutOfMemory, R.check(rb.read(rgba8, &pixels, pixels.len - 1, &size)));
    try testing.expectEqual(pixels.len, size);
    try rig.device.received(.destroy_buffer).never();
    try R.check(rb.read(rgba8, &pixels, pixels.len, &size));
    try rig.device.received(.destroy_buffer).times(1);
    rb.deinit();
}

test "a format with no texel size is not read back" {
    var rig: Rig = .{};
    try rig.setUp();
    defer rig.tearDown();
    var rb = Readback.init(rig.device.api());
    var pixels: [16]u8 = undefined;
    try testing.expectError(error.NotSupported, R.check(rb.read(gpu.KE_GPU_TEXTURE_FORMAT_D32_FLOAT, &pixels, pixels.len, null)));
    try testing.expectError(error.NotSupported, R.check(rb.read(gpu.KE_GPU_TEXTURE_FORMAT_BC1_RGBA_UNORM, &pixels, pixels.len, null)));
    try testing.expect(!rb.requested());
    try testing.expectError(error.InvalidArgument, R.check(rb.read(rgba8, null, 0, null)));
    rb.deinit();
}

test "a copy the device refuses is reported once by the next read and releases the staging buffer" {
    var rig: Rig = .{};
    try rig.setUp();
    defer rig.tearDown();
    _ = rig.encoder.when(.copy_texture_to_buffer).returns(R.code(error.InvalidArgument));
    var rb = Readback.init(rig.device.api());
    var pixels: [image_width * image_height * 4]u8 = undefined;
    try testing.expectError(error.Pending, R.check(rb.read(rgba8, &pixels, pixels.len, null)));
    rb.capture(7, image_width, image_height, rgba8);
    try rig.device.received(.map_buffer_read).never();
    try rig.device.received(.destroy_buffer).sameAs(rig.device.received(.create_buffer));
    try testing.expectError(error.General, R.check(rb.read(rgba8, &pixels, pixels.len, null)));
    try testing.expectError(error.Pending, R.check(rb.read(rgba8, &pixels, pixels.len, null)));
    rb.deinit();
}

test "a mapping the device fails is reported by the read that sees it" {
    var rig: Rig = .{};
    try rig.setUp();
    defer rig.tearDown();
    var rb = Readback.init(rig.device.api());
    var pixels: [image_width * image_height * 4]u8 = undefined;
    try testing.expectError(error.Pending, R.check(rb.read(rgba8, &pixels, pixels.len, null)));
    rb.capture(7, image_width, image_height, rgba8);
    rig.deliver(R.code(error.NotInitialized));
    try testing.expectError(error.NotInitialized, R.check(rb.read(rgba8, &pixels, pixels.len, null)));
    try rig.device.received(.destroy_buffer).sameAs(rig.device.received(.create_buffer));
    rb.deinit();
}

test "destroying a read-back waits for the map in flight" {
    var rig: Rig = .{};
    try rig.setUp();
    defer rig.tearDown();
    var rb = Readback.init(rig.device.api());
    var pixels: [image_width * image_height * 4]u8 = undefined;
    try testing.expectError(error.Pending, R.check(rb.read(rgba8, &pixels, pixels.len, null)));
    rb.capture(7, image_width, image_height, rgba8);
    rb.deinit();
    try rig.device.received(.queue_wait_idle).atLeast(1);
    try testing.expect(rig.on_ready == null);
    try rig.device.received(.destroy_buffer).sameAs(rig.device.received(.create_buffer));
}
