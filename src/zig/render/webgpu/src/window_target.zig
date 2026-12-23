//! The window render target of the webgpu provider: a `ke_gpu_render_target` whose frames are the
//! images of a window's surface.

const abi_render_gpu = @import("abi_render_gpu");
const std = @import("std");
const builtin = @import("builtin");
const dev_impl = @import("gpu_device_webgpu.zig");
const wgpu = dev_impl.wgpu;
const abi_gpu_device_webgpu_factory = @import("abi_gpu_device_webgpu_factory");
const abi_render = @import("abi_render");
const abi_result = @import("abi_result");
const abi_settings = @import("abi_settings");
const settings_schema = @import("settings_schema");
const frame_readback = @import("frame_readback");
const abi_window = @import("abi_window");
const gpa = dev_impl.gpa;
var device_ready: ?*@import("abi_completion").c.ke_completion = null;
const R = @import("result").Result(.{});
const log = std.log.scoped(.gpu_webgpu);

/// The state of one window render target. `ke_gpu_render_target_webgpu_window_create` allocates it
/// from `gpa` and hands out `vtable` as the target, with `handle` pointing back at it; the
/// `destroy` slot frees the frame, the surface and, on Linux, the display. `texture` and `view` are
/// null except between `acquire` and `present`. `width` and `height` are zero until the surface is
/// first configured, and afterwards hold the size it was last configured to. `display` is non-null
/// only on Linux, where it is the display the surface was made on. `usage` is what the surface is
/// configured to be used for, and includes copying from or to it only when the surface offers that. A
/// frame `read` asked for, on a surface that cannot be copied from, is drawn into `intermediate` (with
/// its `intermediate_view`, of `intermediate_size`, all invalid until first needed) and copied from
/// there, then copied to the surface when it can be and drawn onto it otherwise, with `blit_pipeline`,
/// `blit_layout` and `blit_sampler`, made on first use; `drawn` is true while the held frame goes to it.
/// `readback` serves `read` through `api`, the device's vtable.
const WindowTarget = struct {
    vtable: abi_render_gpu.c.ke_gpu_render_target,
    api: *abi_render_gpu.c.ke_gpu_device,
    readback: frame_readback.Readback,
    usage: wgpu.WGPUTextureUsage,
    intermediate: abi_render_gpu.c.ke_gpu_texture,
    intermediate_view: abi_render_gpu.c.ke_gpu_texture_view,
    intermediate_size: [2]u32,
    drawn: bool,
    blit_pipeline: abi_render_gpu.c.ke_gpu_pipeline,
    blit_layout: abi_render_gpu.c.ke_gpu_bind_group_layout,
    blit_sampler: abi_render_gpu.c.ke_gpu_sampler,
    device: *dev_impl.DeviceState,
    window: *abi_window.c.ke_window,
    surface: wgpu.WGPUSurface,
    display: ?*anyopaque,
    format: abi_render_gpu.c.ke_gpu_texture_format,
    wgpu_format: wgpu.WGPUTextureFormat,
    width: u32,
    height: u32,
    present_mode: wgpu.WGPUPresentMode,
    texture: wgpu.WGPUTexture,
    view: wgpu.WGPUTextureView,
};

const x11 = @import("c");

/// What `createSurface` returns: the surface and, on Linux, the display opened to create it. Once
/// the surface is released, the display is closed with `closeDisplay`.
const Surface = struct { surface: wgpu.WGPUSurface, display: ?*anyopaque };

fn closeDisplay(display: ?*anyopaque) void {
    if (builtin.os.tag != .linux) return;
    if (display) |d| _ = x11.XCloseDisplay(@ptrCast(d));
}

/// Sets no error itself: a null return means the window has no native handle, the instance refused
/// the surface, or the operating system is none of Windows, Linux or macOS, and the caller reports
/// it. On Linux a display opened here is closed when the surface cannot be made, and otherwise
/// travels in the returned `Surface` for the caller to close.
fn createSurface(instance: wgpu.WGPUInstance, window: *abi_window.c.ke_window) ?Surface {
    const native = window.get_native_handle.?(window) orelse return null;
    switch (builtin.os.tag) {
        .windows => {
            const GetModuleHandleW = @extern(*const fn (?[*:0]const u16) callconv(.winapi) ?std.os.windows.HMODULE, .{ .name = "GetModuleHandleW" });
            const src = wgpu.WGPUSurfaceSourceWindowsHWND{
                .chain = .{ .next = null, .sType = wgpu.WGPUSType_SurfaceSourceWindowsHWND },
                .hinstance = GetModuleHandleW(null),
                .hwnd = native,
            };
            const desc = wgpu.WGPUSurfaceDescriptor{ .nextInChain = @ptrCast(&src), .label = .{ .data = null, .length = 0 } };
            const surface = wgpu.wgpuInstanceCreateSurface(instance, &desc) orelse return null;
            return .{ .surface = surface, .display = null };
        },
        .linux => {
            const display = x11.XOpenDisplay(null) orelse return null;
            const src = wgpu.WGPUSurfaceSourceXlibWindow{
                .chain = .{ .next = null, .sType = wgpu.WGPUSType_SurfaceSourceXlibWindow },
                .display = display,
                .window = @intFromPtr(native),
            };
            const desc = wgpu.WGPUSurfaceDescriptor{ .nextInChain = @ptrCast(&src), .label = .{ .data = null, .length = 0 } };
            const surface = wgpu.wgpuInstanceCreateSurface(instance, &desc) orelse {
                _ = x11.XCloseDisplay(display);
                return null;
            };
            return .{ .surface = surface, .display = display };
        },
        .macos => {
            const src = wgpu.WGPUSurfaceSourceMetalLayer{
                .chain = .{ .next = null, .sType = wgpu.WGPUSType_SurfaceSourceMetalLayer },
                .layer = native,
            };
            const desc = wgpu.WGPUSurfaceDescriptor{ .nextInChain = @ptrCast(&src), .label = .{ .data = null, .length = 0 } };
            const surface = wgpu.wgpuInstanceCreateSurface(instance, &desc) orelse return null;
            return .{ .surface = surface, .display = null };
        },
        else => return null,
    }
}

fn of(self: [*c]abi_render_gpu.c.ke_gpu_render_target) *WindowTarget {
    return @ptrCast(@alignCast(self.*.handle));
}

/// Logs `msg` and returns the code of `err`.
fn fail(err: R.Error, comptime msg: []const u8) abi_result.c.ke_result {
    log.warn(msg, .{});
    return R.code(err);
}

/// Called by the factory for a non-empty window, by `acquire` when the window size differs from the
/// cached one, and by `acquire` again after a texture is refused. Afterwards `width` and `height`
/// hold the configured size, which `size` reports.
fn configure(t: *WindowTarget, width: u32, height: u32) void {
    const config = wgpu.WGPUSurfaceConfiguration{
        .nextInChain = null,
        .device = t.device.device,
        .format = t.wgpu_format,
        .usage = t.usage,
        .viewFormatCount = 0,
        .viewFormats = null,
        .alphaMode = wgpu.WGPUCompositeAlphaMode_Auto,
        .width = width,
        .height = height,
        .presentMode = t.present_mode,
    };
    wgpu.wgpuSurfaceConfigure(t.surface, &config);
    t.width = width;
    t.height = height;
}

/// Reads the window's client size, with negative values clamped to zero.
fn windowSize(t: *WindowTarget) [2]u32 {
    var w: i32 = 0;
    var h: i32 = 0;
    t.window.get_size.?(t.window, &w, &h);
    return .{ @intCast(@max(w, 0)), @intCast(@max(h, 0)) };
}

/// Releases the held frame, the view before the texture it was created from, and clears both
/// fields. With no frame held it does nothing. `present` and `destroy` are the callers.
fn releaseFrame(t: *WindowTarget) void {
    if (t.view) |v| wgpu.wgpuTextureViewRelease(v);
    if (t.texture) |tex| wgpu.wgpuTextureRelease(tex);
    t.view = null;
    t.texture = null;
}

/// Begins a frame and writes its view, which stays valid until `present`. The surface is
/// configured lazily to the window's size, by this call whenever the size changes. An empty window
/// succeeds writing the invalid handle, so the caller skips the frame. A timed-out, outdated or
/// lost texture is not a failure either: the surface is configured again and the invalid handle is
/// written. A failure after the surface produced a texture releases that texture and leaves no
/// frame held.
fn acquire(self: [*c]abi_render_gpu.c.ke_gpu_render_target, out_view: ?*abi_render.c.ke_gpu_texture_view) callconv(.c) abi_result.c.ke_result {
    const out = out_view orelse return R.code(error.InvalidArgument);
    out.* = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    const t = of(self);
    if (t.view != null) return fail(error.InvalidArgument, "window target: a frame is already acquired");
    const area = windowSize(t);
    if (area[0] == 0 or area[1] == 0) return R.ok;
    if (area[0] != t.width or area[1] != t.height) configure(t, area[0], area[1]);

    var st = std.mem.zeroes(wgpu.WGPUSurfaceTexture);
    wgpu.wgpuSurfaceGetCurrentTexture(t.surface, &st);
    switch (st.status) {
        wgpu.WGPUSurfaceGetCurrentTextureStatus_SuccessOptimal,
        wgpu.WGPUSurfaceGetCurrentTextureStatus_SuccessSuboptimal,
        => {},
        wgpu.WGPUSurfaceGetCurrentTextureStatus_Timeout,
        wgpu.WGPUSurfaceGetCurrentTextureStatus_Outdated,
        wgpu.WGPUSurfaceGetCurrentTextureStatus_Lost,
        => {
            if (st.texture) |tex| wgpu.wgpuTextureRelease(tex);
            configure(t, area[0], area[1]);
            return R.ok;
        },
        else => {
            if (st.texture) |tex| wgpu.wgpuTextureRelease(tex);
            return fail(error.NotInitialized, "window target: the surface has no texture to draw into");
        },
    }
    const view = wgpu.wgpuTextureCreateView(st.texture, null) orelse {
        wgpu.wgpuTextureRelease(st.texture);
        return fail(error.NotInitialized, "window target: the surface texture has no view");
    };
    t.texture = st.texture;
    t.view = view;
    out.* = @intFromPtr(view);
    if (t.readback.requested() and t.usage & wgpu.WGPUTextureUsage_CopySrc == 0 and ensureIntermediate(t)) {
        t.drawn = true;
        out.* = t.intermediate_view;
    }
    return R.ok;
}

/// Makes sure `intermediate` exists at the size of the surface, replacing one of another size.
/// Returns false, logging why, when the device refuses it.
fn ensureIntermediate(t: *WindowTarget) bool {
    if (t.intermediate != abi_render_gpu.c.KE_GPU_INVALID_HANDLE and t.intermediate_size[0] == t.width and t.intermediate_size[1] == t.height) return true;
    releaseIntermediate(t);
    const dev = t.api;
    var texture: abi_render_gpu.c.ke_gpu_texture = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    if (dev.create_texture.?(dev, &abi_render_gpu.c.ke_gpu_texture_desc{
        .label = "window_target.intermediate",
        .width = t.width,
        .height = t.height,
        .depth_or_array_layers = 1,
        .format = t.format,
        .dimension = abi_render_gpu.c.KE_GPU_TEXTURE_DIM_2D,
        .usage = abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_COLOR_ATTACH | abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_COPY_SRC | abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_SAMPLED,
        .mip_level_count = 1,
        .sample_count = 1,
    }, &texture) != R.ok) {
        log.warn("window target: the intermediate texture was refused", .{});
        return false;
    }
    var view: abi_render_gpu.c.ke_gpu_texture_view = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    if (dev.create_texture_view.?(dev, texture, &abi_render_gpu.c.ke_gpu_texture_view_desc{
        .label = "window_target.intermediate.view",
        .format = t.format,
        .dimension = abi_render_gpu.c.KE_GPU_TEXTURE_DIM_2D,
        .aspect = abi_render_gpu.c.KE_GPU_TEXTURE_ASPECT_COLOR,
        .base_mip_level = 0,
        .mip_level_count = 1,
        .base_array_layer = 0,
        .array_layer_count = 1,
    }, &view) != R.ok) {
        log.warn("window target: the intermediate texture has no view", .{});
        dev.destroy_texture.?(dev, texture);
        return false;
    }
    t.intermediate = texture;
    t.intermediate_view = view;
    t.intermediate_size = .{ t.width, t.height };
    return true;
}

fn releaseIntermediate(t: *WindowTarget) void {
    if (t.intermediate == abi_render_gpu.c.KE_GPU_INVALID_HANDLE) return;
    t.api.destroy_texture_view.?(t.api, t.intermediate_view);
    t.api.destroy_texture.?(t.api, t.intermediate);
    t.intermediate = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    t.intermediate_view = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
}

/// Copies the held frame when `read` asked for it, which has to happen before the surface presents
/// it, from the intermediate texture when the frame was drawn there. A frame that cannot be copied
/// leaves the request failed and is presented all the same.
fn captureHeld(t: *WindowTarget) void {
    const texture = t.texture orelse return;
    t.readback.capture(if (t.drawn) t.intermediate else @intFromPtr(texture), t.width, t.height, t.format);
}

const source_binding: u32 = 0;
const sampler_binding: u32 = 1;

const blit_shader = "@group(0) @binding(" ++ std.fmt.comptimePrint("{d}", .{source_binding}) ++ ") var src: texture_2d<f32>;\n" ++
    "@group(0) @binding(" ++ std.fmt.comptimePrint("{d}", .{sampler_binding}) ++ ") var smp: sampler;\n" ++
    \\struct Fragment { @builtin(position) position: vec4<f32>, @location(0) uv: vec2<f32> };
    \\@vertex fn vs_main(@builtin(vertex_index) index: u32) -> Fragment {
    \\    var corners = array<vec2<f32>, 3>(vec2<f32>(-1.0, -1.0), vec2<f32>(3.0, -1.0), vec2<f32>(-1.0, 3.0));
    \\    var out: Fragment;
    \\    out.position = vec4<f32>(corners[index], 0.0, 1.0);
    \\    out.uv = vec2<f32>((corners[index].x + 1.0) * 0.5, (1.0 - corners[index].y) * 0.5);
    \\    return out;
    \\}
    \\@fragment fn fs_main(in: Fragment) -> @location(0) vec4<f32> { return textureSample(src, smp, in.uv); }
;

fn releaseBlit(t: *WindowTarget) void {
    const dev = t.api;
    if (t.blit_pipeline != abi_render_gpu.c.KE_GPU_INVALID_HANDLE) dev.destroy_pipeline.?(dev, t.blit_pipeline);
    if (t.blit_layout != abi_render_gpu.c.KE_GPU_INVALID_HANDLE) dev.destroy_bind_group_layout.?(dev, t.blit_layout);
    if (t.blit_sampler != abi_render_gpu.c.KE_GPU_INVALID_HANDLE) dev.destroy_sampler.?(dev, t.blit_sampler);
    t.blit_pipeline = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    t.blit_layout = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    t.blit_sampler = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
}

/// Makes the pipeline that draws the intermediate texture over the surface, with its layout and
/// sampler, once. Returns false, logging why and leaving nothing made, when the device refuses one.
fn ensureBlit(t: *WindowTarget) bool {
    if (t.blit_pipeline != abi_render_gpu.c.KE_GPU_INVALID_HANDLE) return true;
    const dev = t.api;
    var module: abi_render_gpu.c.ke_gpu_shader_module = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    if (dev.create_shader_module.?(dev, &abi_render_gpu.c.ke_gpu_shader_module_desc{ .label = "window_target.blit", .code = blit_shader.ptr, .byte_size = blit_shader.len }, &module) != R.ok) {
        log.warn("window target: the blit shader was refused", .{});
        return false;
    }
    defer dev.destroy_shader_module.?(dev, module);
    const entries = [_]abi_render_gpu.c.ke_gpu_bind_group_layout_entry{
        .{ .binding = source_binding, .visibility = abi_render_gpu.c.KE_GPU_SHADER_STAGE_FRAGMENT, .type = abi_render_gpu.c.KE_GPU_BINDING_TYPE_TEXTURE, .has_dynamic_offset = false, .view_dimension = abi_render_gpu.c.KE_GPU_TEXTURE_DIM_2D },
        .{ .binding = sampler_binding, .visibility = abi_render_gpu.c.KE_GPU_SHADER_STAGE_FRAGMENT, .type = abi_render_gpu.c.KE_GPU_BINDING_TYPE_SAMPLER, .has_dynamic_offset = false, .view_dimension = abi_render_gpu.c.KE_GPU_TEXTURE_DIM_2D },
    };
    if (dev.create_bind_group_layout.?(dev, &abi_render_gpu.c.ke_gpu_bind_group_layout_desc{ .label = "window_target.blit", .entry_count = entries.len, .entries = &entries }, &t.blit_layout) != R.ok) {
        log.warn("window target: the blit layout was refused", .{});
        return false;
    }
    if (dev.create_sampler.?(dev, &abi_render_gpu.c.ke_gpu_sampler_desc{
        .label = "window_target.blit",
        .min_filter = abi_render_gpu.c.KE_GPU_FILTER_NEAREST,
        .mag_filter = abi_render_gpu.c.KE_GPU_FILTER_NEAREST,
        .mipmap_filter = abi_render_gpu.c.KE_GPU_SAMPLER_MIPMAP_NEAREST,
        .address_mode_u = abi_render_gpu.c.KE_GPU_ADDRESS_MODE_CLAMP_TO_EDGE,
        .address_mode_v = abi_render_gpu.c.KE_GPU_ADDRESS_MODE_CLAMP_TO_EDGE,
        .address_mode_w = abi_render_gpu.c.KE_GPU_ADDRESS_MODE_CLAMP_TO_EDGE,
        .lod_min_clamp = 0,
        .lod_max_clamp = 1,
        .compare = 0,
        .max_anisotropy = 1,
    }, &t.blit_sampler) != R.ok) {
        log.warn("window target: the blit sampler was refused", .{});
        releaseBlit(t);
        return false;
    }
    var pipeline_desc = std.mem.zeroes(abi_render_gpu.c.ke_gpu_render_pipeline_desc);
    pipeline_desc.label = "window_target.blit";
    pipeline_desc.vertex_module = module;
    pipeline_desc.fragment_module = module;
    pipeline_desc.vertex_entry = "vs_main";
    pipeline_desc.fragment_entry = "fs_main";
    pipeline_desc.primitive_topology = abi_render_gpu.c.KE_GPU_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST;
    pipeline_desc.cull_mode = abi_render_gpu.c.KE_GPU_CULL_MODE_NONE;
    pipeline_desc.blend_state = .{ .blend_enabled = false, .src_color = abi_render_gpu.c.KE_GPU_BLEND_FACTOR_ONE, .dst_color = abi_render_gpu.c.KE_GPU_BLEND_FACTOR_ZERO, .color_op = abi_render_gpu.c.KE_GPU_BLEND_OP_ADD, .src_alpha = abi_render_gpu.c.KE_GPU_BLEND_FACTOR_ONE, .dst_alpha = abi_render_gpu.c.KE_GPU_BLEND_FACTOR_ZERO, .alpha_op = abi_render_gpu.c.KE_GPU_BLEND_OP_ADD, .write_mask = 0x0F };
    pipeline_desc.bind_group_layouts[0] = t.blit_layout;
    pipeline_desc.bind_group_layout_count = 1;
    pipeline_desc.color_target_formats[0] = t.format;
    pipeline_desc.color_target_count = 1;
    if (dev.create_render_pipeline.?(dev, &pipeline_desc, &t.blit_pipeline) != R.ok) {
        log.warn("window target: the blit pipeline was refused", .{});
        releaseBlit(t);
        return false;
    }
    return true;
}

/// Records, on `enc`, a pass over the surface view that draws the intermediate texture across it.
fn drawBlit(t: *WindowTarget, enc: *abi_render_gpu.c.ke_gpu_command_encoder, surface_view: abi_render_gpu.c.ke_gpu_texture_view) void {
    const dev = t.api;
    const entries = [_]abi_render_gpu.c.ke_gpu_bind_group_entry{
        .{ .binding = source_binding, .type = abi_render_gpu.c.KE_GPU_BINDING_TYPE_TEXTURE, .buffer = abi_render_gpu.c.KE_GPU_INVALID_HANDLE, .buffer_offset = 0, .buffer_size = 0, .texture_view = t.intermediate_view, .sampler = abi_render_gpu.c.KE_GPU_INVALID_HANDLE },
        .{ .binding = sampler_binding, .type = abi_render_gpu.c.KE_GPU_BINDING_TYPE_SAMPLER, .buffer = abi_render_gpu.c.KE_GPU_INVALID_HANDLE, .buffer_offset = 0, .buffer_size = 0, .texture_view = abi_render_gpu.c.KE_GPU_INVALID_HANDLE, .sampler = t.blit_sampler },
    };
    var group: abi_render_gpu.c.ke_gpu_bind_group = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    if (dev.create_bind_group.?(dev, &abi_render_gpu.c.ke_gpu_bind_group_desc{ .label = "window_target.blit", .layout = t.blit_layout, .entry_count = entries.len, .entries = &entries }, &group) != R.ok) {
        log.warn("window target: the blit bind group was refused", .{});
        return;
    }
    defer dev.destroy_bind_group.?(dev, group);
    const attachment = abi_render_gpu.c.ke_gpu_color_attachment{
        .view = surface_view,
        .load_op = abi_render_gpu.c.KE_GPU_LOAD_OP_CLEAR,
        .store_op = abi_render_gpu.c.KE_GPU_STORE_OP_STORE,
        .clear_value = std.mem.zeroes(abi_render_gpu.c.ke_gpu_clear_value),
    };
    const pass = enc.begin_render_pass.?(enc, &abi_render_gpu.c.ke_gpu_render_pass_desc{ .label = "window_target.blit", .color_attachments = &[_]abi_render_gpu.c.ke_gpu_color_attachment{attachment}, .color_attachment_count = 1, .depth_stencil_attachment = null }) orelse return;
    pass.set_pipeline.?(pass, t.blit_pipeline);
    pass.set_bind_group.?(pass, 0, group, null, 0);
    pass.draw.?(pass, 3, 1, 0, 0);
    pass.end.?(pass);
}

/// Puts a frame drawn into the intermediate texture on the surface, by a copy when the surface can be
/// copied to and by a draw otherwise, so the window shows it too. Clears `drawn`.
fn blitDrawn(t: *WindowTarget) void {
    if (!t.drawn) return;
    t.drawn = false;
    const texture = t.texture orelse return;
    const copy = t.usage & wgpu.WGPUTextureUsage_CopyDst != 0;
    const surface_view: abi_render_gpu.c.ke_gpu_texture_view = if (t.view) |v| @intFromPtr(v) else abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    if (!copy and (surface_view == abi_render_gpu.c.KE_GPU_INVALID_HANDLE or !ensureBlit(t))) return;
    const dev = t.api;
    var encoder: abi_render_gpu.c.ke_gpu_command_encoder_handle = .{ .ref = null, .destroy = null };
    if (dev.create_command_encoder.?(dev, "window_target.blit", &encoder) != R.ok or encoder.ref == null) return;
    const enc = encoder.ref.?;
    defer encoder.destroy.?(enc);
    if (copy) enc.copy_texture_to_texture.?(enc, t.intermediate, @intFromPtr(texture), t.width, t.height) else drawBlit(t, enc, surface_view);
    var command: abi_render_gpu.c.ke_gpu_command_buffer_handle = .{ .ref = null, .destroy = null };
    if (enc.finish.?(enc, &command) != R.ok or command.ref == null) return;
    defer command.destroy.?(command.ref);
    var submitted = [_]?*abi_render_gpu.c.ke_gpu_command_buffer{command.ref};
    dev.queue_submit.?(dev, dev.get_default_queue.?(dev), @ptrCast(&submitted), 1);
}

/// Presents the held frame and releases it. A frame `read` asked for is copied first. The result of
/// the surface's present is discarded, so a failed present is not reported, and the frame is released
/// either way.
fn present(self: [*c]abi_render_gpu.c.ke_gpu_render_target) callconv(.c) abi_result.c.ke_result {
    const t = of(self);
    if (t.view == null) return fail(error.InvalidArgument, "window target: no frame is acquired");
    captureHeld(t);
    blitDrawn(t);
    _ = wgpu.wgpuSurfacePresent(t.surface);
    releaseFrame(t);
    return R.ok;
}

/// Reports the cached `width` and `height` without asking the window. Those fields change only in
/// `configure`.
fn size(self: [*c]abi_render_gpu.c.ke_gpu_render_target, out_w: [*c]u32, out_h: [*c]u32) callconv(.c) void {
    const t = of(self);
    if (out_w != null) out_w.* = t.width;
    if (out_h != null) out_h.* = t.height;
}

/// Reports the format `chooseFormat` picked at creation.
fn format(self: [*c]abi_render_gpu.c.ke_gpu_render_target) callconv(.c) abi_render_gpu.c.ke_gpu_texture_format {
    return of(self).format;
}

/// Answers through the shared read-back of the frames this target presents.
fn read(self: [*c]abi_render_gpu.c.ke_gpu_render_target, out_pixels: [*c]u8, capacity: usize, out_size: [*c]usize) callconv(.c) abi_result.c.ke_result {
    if (self == null) return R.code(error.InvalidArgument);
    const t = of(self);
    return t.readback.read(t.format, out_pixels, capacity, if (out_size == null) null else out_size);
}

/// The function behind the `destroy` slot of the factory's handle. It releases a held frame before
/// the surface it was drawn from, and closes the display last, after the surface made on it is
/// gone.
fn destroy(self: [*c]abi_render_gpu.c.ke_gpu_render_target) callconv(.c) void {
    const t = of(self);
    t.readback.deinit();
    releaseIntermediate(t);
    releaseBlit(t);
    releaseFrame(t);
    wgpu.wgpuSurfaceUnconfigure(t.surface);
    wgpu.wgpuSurfaceRelease(t.surface);
    closeDisplay(t.display);
    gpa.destroy(t);
}

const Choice = struct { ke_format: abi_render_gpu.c.ke_gpu_texture_format, wgpu_format: wgpu.WGPUTextureFormat, usage: wgpu.WGPUTextureUsage };

/// The usage to configure a surface with: drawing into it, and copying from and to it when it offers that.
fn usageOf(caps: wgpu.WGPUSurfaceCapabilities) wgpu.WGPUTextureUsage {
    return wgpu.WGPUTextureUsage_RenderAttachment | (caps.usages & (wgpu.WGPUTextureUsage_CopySrc | wgpu.WGPUTextureUsage_CopyDst));
}

/// Returns the first format in the surface's listing that is BGRA8 or RGBA8, so the order the
/// driver lists them decides between the two. Returns null when the capabilities cannot be read
/// or neither format is listed. The capabilities are freed before it returns.
fn chooseFormat(surface: wgpu.WGPUSurface, adapter: wgpu.WGPUAdapter) ?Choice {
    var caps = std.mem.zeroes(wgpu.WGPUSurfaceCapabilities);
    if (wgpu.wgpuSurfaceGetCapabilities(surface, adapter, &caps) != wgpu.WGPUStatus_Success) return null;
    defer wgpu.wgpuSurfaceCapabilitiesFreeMembers(caps);
    var i: usize = 0;
    while (i < caps.formatCount) : (i += 1) {
        switch (caps.formats[i]) {
            wgpu.WGPUTextureFormat_BGRA8Unorm => return .{ .ke_format = abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_BGRA8_UNORM, .wgpu_format = caps.formats[i], .usage = usageOf(caps) },
            wgpu.WGPUTextureFormat_RGBA8Unorm => return .{ .ke_format = abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA8_UNORM, .wgpu_format = caps.formats[i], .usage = usageOf(caps) },
            else => {},
        }
    }
    return null;
}

/// The WebGPU present mode for the one asked for, when the surface offers it on this adapter.
fn presentModeOf(surface: wgpu.WGPUSurface, adapter: wgpu.WGPUAdapter, mode: abi_render_gpu.c.ke_gpu_present_mode) ?wgpu.WGPUPresentMode {
    const wanted: wgpu.WGPUPresentMode = switch (mode) {
        abi_render_gpu.c.KE_GPU_PRESENT_MODE_FIFO => wgpu.WGPUPresentMode_Fifo,
        abi_render_gpu.c.KE_GPU_PRESENT_MODE_MAILBOX => wgpu.WGPUPresentMode_Mailbox,
        abi_render_gpu.c.KE_GPU_PRESENT_MODE_IMMEDIATE => wgpu.WGPUPresentMode_Immediate,
        else => return null,
    };
    var caps = std.mem.zeroes(wgpu.WGPUSurfaceCapabilities);
    if (wgpu.wgpuSurfaceGetCapabilities(surface, adapter, &caps) != wgpu.WGPUStatus_Success) return null;
    defer wgpu.wgpuSurfaceCapabilitiesFreeMembers(caps);
    for (caps.presentModes[0..caps.presentModeCount]) |offered| {
        if (offered == wanted) return wanted;
    }
    return null;
}

/// The exported factory, applying `config` as given or the defaults of every field when it is null.
/// Every failure leaves the handle zeroed, logging why, and releases the surface and display made
/// so far, so nothing is left allocated. A device is refused unless its `get_default_queue` slot is
/// the function this provider installs, and a present mode its settings name no value of is refused.
/// The target's settings: the contract's key, with this implementation's default.
const TargetSettings = struct {
    present_mode: enum { fifo, mailbox, immediate } = .fifo,
};

pub export fn ke_gpu_render_target_webgpu_window_create(
    device_in: ?*abi_render_gpu.c.ke_gpu_device,
    window: ?*abi_window.c.ke_window,
    settings: ?*abi_settings.c.ke_settings,
    out_target: ?*abi_render_gpu.c.ke_gpu_render_target_handle,
) callconv(.c) abi_result.c.ke_result {
    const out = out_target orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    const parsed = settings_schema.read(TargetSettings, settings orelse return fail(error.InvalidArgument, "window target: no settings")) catch |err| return R.code(err);
    const given = .{ .present_mode = @as(abi_render_gpu.c.ke_gpu_present_mode, switch (parsed.present_mode) {
        .fifo => abi_render_gpu.c.KE_GPU_PRESENT_MODE_FIFO,
        .mailbox => abi_render_gpu.c.KE_GPU_PRESENT_MODE_MAILBOX,
        .immediate => abi_render_gpu.c.KE_GPU_PRESENT_MODE_IMMEDIATE,
    }) };
    const device = device_in orelse return fail(error.InvalidArgument, "window target: the device was not created by ke_gpu_device_webgpu_create");
    if (device.get_default_queue != dev_impl.getDefaultQueue) {
        return fail(error.InvalidArgument, "window target: the device was not created by ke_gpu_device_webgpu_create");
    }
    const win = window orelse {
        return fail(error.InvalidArgument, "window target: window is required");
    };
    const ds = dev_impl.state(device);
    const created = createSurface(ds.instance, win) orelse {
        return fail(error.NotInitialized, "window target: the window has no surface");
    };
    const surface = created.surface;
    const choice = chooseFormat(surface, ds.adapter) orelse {
        wgpu.wgpuSurfaceRelease(surface);
        closeDisplay(created.display);
        return fail(error.NotSupported, "window target: the surface offers no RGBA8 or BGRA8 format on this adapter");
    };
    const present_mode = presentModeOf(surface, ds.adapter, given.present_mode) orelse {
        wgpu.wgpuSurfaceRelease(surface);
        closeDisplay(created.display);
        return fail(error.NotSupported, "window target: the surface does not offer the present mode asked for");
    };
    const t = gpa.create(WindowTarget) catch {
        wgpu.wgpuSurfaceRelease(surface);
        closeDisplay(created.display);
        return fail(error.OutOfMemory, "window target: out of memory");
    };
    t.* = .{
        .vtable = .{ .handle = t, .acquire = acquire, .present = present, .size = size, .format = format, .read = read },
        .api = device,
        .readback = frame_readback.Readback.init(device),
        .usage = choice.usage,
        .intermediate = abi_render_gpu.c.KE_GPU_INVALID_HANDLE,
        .intermediate_view = abi_render_gpu.c.KE_GPU_INVALID_HANDLE,
        .intermediate_size = .{ 0, 0 },
        .drawn = false,
        .blit_pipeline = abi_render_gpu.c.KE_GPU_INVALID_HANDLE,
        .blit_layout = abi_render_gpu.c.KE_GPU_INVALID_HANDLE,
        .blit_sampler = abi_render_gpu.c.KE_GPU_INVALID_HANDLE,
        .device = ds,
        .window = win,
        .surface = surface,
        .display = created.display,
        .format = choice.ke_format,
        .wgpu_format = choice.wgpu_format,
        .width = 0,
        .height = 0,
        .present_mode = present_mode,
        .texture = null,
        .view = null,
    };
    const initial = windowSize(t);
    if (initial[0] != 0 and initial[1] != 0) configure(t, initial[0], initial[1]);
    out.* = .{ .ref = &t.vtable, .destroy = destroy };
    return R.ok;
}

/// Frees a target that the factory abandons before configuring its surface. It releases the surface
/// and display and frees the target, without the unconfigure and frame release that `destroy` runs.
fn destroyUnconfigured(t: *WindowTarget) void {
    wgpu.wgpuSurfaceRelease(t.surface);
    closeDisplay(t.display);
    gpa.destroy(t);
}

test "a window target refuses a device it did not come from, a missing window and an unknown present mode" {
    var unknown_mode = settings_schema.Fixed.init(&.{.{ .key = "present_mode", .value = .{ .string = "vsync" } }});
    var target: abi_render_gpu.c.ke_gpu_render_target_handle = undefined;
    var foreign = std.mem.zeroes(abi_render_gpu.c.ke_gpu_device);
    try std.testing.expectEqual(R.code(error.InvalidArgument), ke_gpu_render_target_webgpu_window_create(&foreign, null, null, &target));
    try std.testing.expect(target.ref == null);
    try std.testing.expectEqual(R.code(error.InvalidArgument), ke_gpu_render_target_webgpu_window_create(&foreign, null, &unknown_mode.api, &target));
    try std.testing.expect(target.ref == null);

    var handle: abi_render_gpu.c.ke_gpu_device_handle = undefined;
    var no_settings = settings_schema.Fixed.init(&.{});
    if (dev_impl.ke_gpu_device_webgpu_create(null, &no_settings.api, &device_ready, &handle) != R.ok) return error.SkipZigTest;
    const dev = handle.ref;
    defer handle.destroy.?(dev);
    try std.testing.expectEqual(R.code(error.InvalidArgument), ke_gpu_render_target_webgpu_window_create(dev, null, null, &target));
}

const zsub = @import("zsub");
const DeviceSub = zsub.For(abi_render_gpu.c.ke_gpu_device);
const EncoderSub = zsub.For(abi_render_gpu.c.ke_gpu_command_encoder);
const PassSub = zsub.For(abi_render_gpu.c.ke_gpu_render_pass);

const Readable = struct {
    device: DeviceSub = undefined,
    encoder: EncoderSub = undefined,
    pass: PassSub = undefined,
    target: WindowTarget = undefined,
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

    fn setUp(r: *Readable, usage: wgpu.WGPUTextureUsage) !void {
        try r.device.init();
        try r.encoder.init();
        try r.pass.init();
        _ = r.device.when(.create_shader_module).writesFresh(2);
        _ = r.device.when(.create_bind_group_layout).writesFresh(2);
        _ = r.device.when(.create_sampler).writesFresh(2);
        _ = r.device.when(.create_render_pipeline).writesFresh(2);
        _ = r.device.when(.create_bind_group).writesFresh(2);
        _ = r.encoder.when(.begin_render_pass).returns(r.pass.api());
        r.target.blit_pipeline = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
        r.target.blit_layout = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
        r.target.blit_sampler = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
        r.target.view = null;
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
        r.target.api = r.device.api();
        r.target.readback = frame_readback.Readback.init(r.device.api());
        r.target.usage = usage;
        r.target.format = abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA8_UNORM;
        r.target.width = 4;
        r.target.height = 2;
        r.target.texture = null;
        r.target.intermediate = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
        r.target.intermediate_view = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
        r.target.intermediate_size = .{ 0, 0 };
        r.target.drawn = false;
        _ = r.device.when(.create_texture).writesFresh(2);
        _ = r.device.when(.create_texture_view).writesFresh(3);
        r.target.vtable = .{ .handle = &r.target, .acquire = acquire, .present = present, .size = size, .format = format, .read = read };
    }

    fn tearDown(r: *Readable) void {
        r.target.readback.deinit();
        releaseIntermediate(&r.target);
        releaseBlit(&r.target);
        r.pass.deinit();
        r.encoder.deinit();
        r.device.deinit();
    }
};

test "a window target whose surface cannot be copied from draws a requested frame into an intermediate texture, copies the read from it and then to the surface" {
    var r: Readable = .{};
    try r.setUp(wgpu.WGPUTextureUsage_RenderAttachment | wgpu.WGPUTextureUsage_CopyDst);
    defer r.tearDown();
    const self = &r.target.vtable;
    var pixels: [4 * 2 * 4]u8 = undefined;
    r.target.texture = @ptrFromInt(0x40);

    try std.testing.expect(ensureIntermediate(&r.target));
    try std.testing.expect(ensureIntermediate(&r.target));
    try r.device.received(.create_texture).times(1);
    r.target.drawn = true;

    try std.testing.expectError(error.Pending, R.check(read(self, &pixels, pixels.len, null)));
    captureHeld(&r.target);
    try std.testing.expectEqual(r.target.intermediate, r.encoder.received(.copy_texture_to_buffer).lastArgs().?.@"1");
    blitDrawn(&r.target);
    try std.testing.expect(!r.target.drawn);
    try r.encoder.received(.copy_texture_to_texture).times(1);
    const blit = r.encoder.received(.copy_texture_to_texture).lastArgs().?;
    try std.testing.expectEqual(r.target.intermediate, blit.@"1");
    try std.testing.expectEqual(@as(abi_render_gpu.c.ke_gpu_texture, 0x40), blit.@"2");
    try R.check(read(self, &pixels, pixels.len, null));

    r.target.width = 8;
    try std.testing.expect(ensureIntermediate(&r.target));
    try r.device.received(.create_texture).times(2);
    try r.device.received(.destroy_texture).times(1);
    r.target.texture = null;
}

test "a window target that cannot be copied to draws a frame held in the intermediate texture onto the surface" {
    var r: Readable = .{};
    try r.setUp(wgpu.WGPUTextureUsage_RenderAttachment);
    defer r.tearDown();
    r.target.texture = @ptrFromInt(0x40);
    r.target.view = @ptrFromInt(0x50);
    r.target.drawn = true;
    try std.testing.expect(ensureIntermediate(&r.target));
    blitDrawn(&r.target);
    try std.testing.expect(!r.target.drawn);
    try r.encoder.received(.copy_texture_to_texture).never();
    try r.device.received(.create_render_pipeline).times(1);
    try r.encoder.received(.begin_render_pass).times(1);
    try r.pass.received(.draw).times(1);
    try r.pass.received(.end).times(1);
    try r.device.received(.queue_submit).times(1);
    try r.device.received(.destroy_bind_group).sameAs(r.device.received(.create_bind_group));

    r.target.drawn = true;
    blitDrawn(&r.target);
    try r.device.received(.create_render_pipeline).times(1);
    try r.pass.received(.draw).times(2);
    r.target.texture = null;
    r.target.view = null;
}

test "a window target with no surface view shows nothing of a drawn frame and makes no pipeline" {
    var r: Readable = .{};
    try r.setUp(wgpu.WGPUTextureUsage_RenderAttachment);
    defer r.tearDown();
    r.target.texture = @ptrFromInt(0x40);
    r.target.drawn = true;
    blitDrawn(&r.target);
    try std.testing.expect(!r.target.drawn);
    try r.device.received(.create_render_pipeline).never();
    r.target.texture = null;
}

test "a window target copies the held frame only after a read asked for it, and hands the pixels back" {
    var r: Readable = .{};
    try r.setUp(wgpu.WGPUTextureUsage_RenderAttachment | wgpu.WGPUTextureUsage_CopySrc);
    defer r.tearDown();
    const self = &r.target.vtable;
    var pixels: [4 * 2 * 4]u8 = undefined;
    var bytes: usize = 0;
    r.target.texture = @ptrFromInt(0x40);

    captureHeld(&r.target);
    try r.device.received(.create_buffer).never();

    try std.testing.expectError(error.Pending, R.check(read(self, &pixels, pixels.len, &bytes)));
    r.target.texture = null;
    captureHeld(&r.target);
    try r.device.received(.create_buffer).never();
    r.target.texture = @ptrFromInt(0x40);
    captureHeld(&r.target);
    try r.device.received(.create_buffer).times(1);
    try r.encoder.received(.copy_texture_to_buffer).times(1);
    try std.testing.expectEqual(@as(abi_render_gpu.c.ke_gpu_texture, 0x40), r.encoder.received(.copy_texture_to_buffer).lastArgs().?.@"1");

    try R.check(read(self, &pixels, pixels.len, &bytes));
    try std.testing.expectEqual(pixels.len, bytes);
    for (0..2) |y| {
        for (0..16) |x| try std.testing.expectEqual(@as(u8, @truncate(y * Readable.alignment + x)), pixels[y * 16 + x]);
    }
    try r.device.received(.destroy_buffer).sameAs(r.device.received(.create_buffer));
    r.target.texture = null;
}

test "the blit pipeline is accepted by a real device" {
    var handle: abi_render_gpu.c.ke_gpu_device_handle = undefined;
    var no_settings = settings_schema.Fixed.init(&.{});
    if (@import("gpu_device_webgpu.zig").ke_gpu_device_webgpu_create(null, &no_settings.api, &device_ready, &handle) != R.ok) return error.SkipZigTest;
    defer handle.destroy.?(handle.ref);
    var target: WindowTarget = undefined;
    target.api = handle.ref.?;
    target.format = abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA8_UNORM;
    target.blit_pipeline = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    target.blit_layout = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    target.blit_sampler = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    try std.testing.expect(ensureBlit(&target));
    try std.testing.expect(ensureBlit(&target));
    releaseBlit(&target);
}
