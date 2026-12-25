//! The WebGPU backend of the `ke_gpu_device` contract, on wgpu-native, with its error types and the
//! factory that creates it.

const abi_render_gpu = @import("abi_render_gpu");
const std = @import("std");
const abi_part = @import("abi_part");
const part = @import("part");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_gpu_device_webgpu").logFn };

comptime {
    _ = @import("window_target.zig");
}
const builtin = @import("builtin");
pub const wgpu = @import("c");
const abi_gpu_device_webgpu_factory = @import("abi_gpu_device_webgpu_factory");
const abi_render = @import("abi_render");
const abi_result = @import("abi_result");
const abi_settings = @import("abi_settings");
const settings_schema = @import("settings_schema");
const abi_completion = @import("abi_completion");
const abi_async = @import("abi_async");
const R = @import("result").Result(.{});
const log = std.log.scoped(.gpu_webgpu);

const GpuError = error{
    OutOfMemory,
    NoAdapter,
    DeviceCreationFailed,
};

/// Created by `createDeviceState`, reached from the vtable through its handle, and freed by
/// `deviceDestroy`. `async` is borrowed and never freed here. Only the first
/// `pending_compiles_count` entries of `pending_compiles` are live.
pub const DeviceState = struct {
    instance: wgpu.WGPUInstance,
    adapter: wgpu.WGPUAdapter,
    device: wgpu.WGPUDevice,
    queue: wgpu.WGPUQueue,
    async: ?*abi_async.c.ke_async,
    pending_compiles: [MAX_PENDING_COMPILES]?*abi_completion.c.ke_completion,
    pending_compiles_count: u32,
};

const MAX_PENDING_COMPILES = 64;
const copy_row_alignment: u32 = 256;

fn ptr(dev: [*c]abi_render_gpu.c.ke_gpu_device) *abi_render_gpu.c.ke_gpu_device {
    return @ptrCast(dev);
}

/// The vtable's handle points at a `DeviceState`; this recovers it for any slot of the vtable.
pub fn state(dev: [*c]abi_render_gpu.c.ke_gpu_device) *DeviceState {
    return @ptrCast(@alignCast(ptr(dev).handle));
}

/// The code a `GpuError` is reported as: allocation failure as out of memory, a missing adapter or
/// a failed device as not initialised.
fn codeOf(err: GpuError) abi_result.c.ke_result {
    return switch (err) {
        GpuError.OutOfMemory => R.code(error.OutOfMemory),
        GpuError.NoAdapter, GpuError.DeviceCreationFailed => R.code(error.NotInitialized),
    };
}

fn toWgpuTextureFormat(f: abi_render_gpu.c.ke_gpu_texture_format) wgpu.WGPUTextureFormat {
    return switch (f) {
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA8_UNORM => wgpu.WGPUTextureFormat_RGBA8Unorm,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA8_SRGB => wgpu.WGPUTextureFormat_RGBA8UnormSrgb,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_BGRA8_UNORM => wgpu.WGPUTextureFormat_BGRA8Unorm,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA16_FLOAT => wgpu.WGPUTextureFormat_RGBA16Float,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_R32_FLOAT => wgpu.WGPUTextureFormat_R32Float,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_R16_FLOAT => wgpu.WGPUTextureFormat_R16Float,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_D16_UNORM => wgpu.WGPUTextureFormat_Depth16Unorm,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_D24_UNORM_S8_UINT => wgpu.WGPUTextureFormat_Depth24PlusStencil8,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_D32_FLOAT => wgpu.WGPUTextureFormat_Depth32Float,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_D32_FLOAT_S8_UINT => wgpu.WGPUTextureFormat_Depth32FloatStencil8,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA32_FLOAT => wgpu.WGPUTextureFormat_RGBA32Float,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RG32_FLOAT => wgpu.WGPUTextureFormat_RG32Float,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_R8_UNORM => wgpu.WGPUTextureFormat_R8Unorm,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_BC1_RGBA_UNORM => wgpu.WGPUTextureFormat_BC1RGBAUnorm,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_BC3_RGBA_UNORM => wgpu.WGPUTextureFormat_BC3RGBAUnorm,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_BC5_RG_UNORM => wgpu.WGPUTextureFormat_BC5RGUnorm,
        abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_BC7_RGBA_UNORM => wgpu.WGPUTextureFormat_BC7RGBAUnorm,
        else => wgpu.WGPUTextureFormat_Undefined,
    };
}

fn toWgpuTextureDimension(d: abi_render_gpu.c.ke_gpu_texture_dimension) wgpu.WGPUTextureDimension {
    return switch (d) {
        abi_render_gpu.c.KE_GPU_TEXTURE_DIM_1D => wgpu.WGPUTextureDimension_1D,
        abi_render_gpu.c.KE_GPU_TEXTURE_DIM_2D, abi_render_gpu.c.KE_GPU_TEXTURE_DIM_CUBE => wgpu.WGPUTextureDimension_2D,
        abi_render_gpu.c.KE_GPU_TEXTURE_DIM_3D => wgpu.WGPUTextureDimension_3D,
        else => wgpu.WGPUTextureDimension_2D,
    };
}

fn toWgpuTextureViewDimension(d: abi_render_gpu.c.ke_gpu_texture_dimension) wgpu.WGPUTextureViewDimension {
    return switch (d) {
        abi_render_gpu.c.KE_GPU_TEXTURE_DIM_1D => wgpu.WGPUTextureViewDimension_1D,
        abi_render_gpu.c.KE_GPU_TEXTURE_DIM_2D => wgpu.WGPUTextureViewDimension_2D,
        abi_render_gpu.c.KE_GPU_TEXTURE_DIM_3D => wgpu.WGPUTextureViewDimension_3D,
        abi_render_gpu.c.KE_GPU_TEXTURE_DIM_CUBE => wgpu.WGPUTextureViewDimension_Cube,
        else => wgpu.WGPUTextureViewDimension_2D,
    };
}

fn toWgpuTextureAspect(a: abi_render.c.ke_gpu_texture_aspect) wgpu.WGPUTextureAspect {
    if (a & abi_render_gpu.c.KE_GPU_TEXTURE_ASPECT_DEPTH != 0) return wgpu.WGPUTextureAspect_DepthOnly;
    if (a & abi_render_gpu.c.KE_GPU_TEXTURE_ASPECT_STENCIL != 0) return wgpu.WGPUTextureAspect_StencilOnly;
    return wgpu.WGPUTextureAspect_All;
}

fn toWgpuLoadOp(op: abi_render_gpu.c.ke_gpu_load_op) wgpu.WGPULoadOp {
    return switch (op) {
        abi_render_gpu.c.KE_GPU_LOAD_OP_LOAD => wgpu.WGPULoadOp_Load,
        abi_render_gpu.c.KE_GPU_LOAD_OP_CLEAR => wgpu.WGPULoadOp_Clear,
        abi_render_gpu.c.KE_GPU_LOAD_OP_DONT_CARE => wgpu.WGPULoadOp_Clear,
        else => wgpu.WGPULoadOp_Undefined,
    };
}

fn toWgpuStoreOp(op: abi_render_gpu.c.ke_gpu_store_op) wgpu.WGPUStoreOp {
    return switch (op) {
        abi_render_gpu.c.KE_GPU_STORE_OP_STORE => wgpu.WGPUStoreOp_Store,
        abi_render_gpu.c.KE_GPU_STORE_OP_DONT_CARE => wgpu.WGPUStoreOp_Discard,
        else => wgpu.WGPUStoreOp_Discard,
    };
}

fn toWgpuPrimitiveTopology(t: abi_render_gpu.c.ke_gpu_primitive_topology) wgpu.WGPUPrimitiveTopology {
    return switch (t) {
        abi_render_gpu.c.KE_GPU_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST => wgpu.WGPUPrimitiveTopology_TriangleList,
        abi_render_gpu.c.KE_GPU_PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP => wgpu.WGPUPrimitiveTopology_TriangleStrip,
        abi_render_gpu.c.KE_GPU_PRIMITIVE_TOPOLOGY_LINE_LIST => wgpu.WGPUPrimitiveTopology_LineList,
        abi_render_gpu.c.KE_GPU_PRIMITIVE_TOPOLOGY_LINE_STRIP => wgpu.WGPUPrimitiveTopology_LineStrip,
        abi_render_gpu.c.KE_GPU_PRIMITIVE_TOPOLOGY_POINT_LIST => wgpu.WGPUPrimitiveTopology_PointList,
        else => wgpu.WGPUPrimitiveTopology_TriangleList,
    };
}

fn toWgpuCullMode(m: abi_render_gpu.c.ke_gpu_cull_mode) wgpu.WGPUCullMode {
    return switch (m) {
        abi_render_gpu.c.KE_GPU_CULL_MODE_NONE => wgpu.WGPUCullMode_None,
        abi_render_gpu.c.KE_GPU_CULL_MODE_FRONT => wgpu.WGPUCullMode_Front,
        abi_render_gpu.c.KE_GPU_CULL_MODE_BACK => wgpu.WGPUCullMode_Back,
        else => wgpu.WGPUCullMode_None,
    };
}

fn toWgpuFrontFace(f: abi_render_gpu.c.ke_gpu_front_face) wgpu.WGPUFrontFace {
    return switch (f) {
        abi_render_gpu.c.KE_GPU_FRONT_FACE_CCW => wgpu.WGPUFrontFace_CCW,
        abi_render_gpu.c.KE_GPU_FRONT_FACE_CW => wgpu.WGPUFrontFace_CW,
        else => wgpu.WGPUFrontFace_CCW,
    };
}

fn toWgpuVertexFormat(f: abi_render_gpu.c.ke_gpu_vertex_format) wgpu.WGPUVertexFormat {
    return switch (f) {
        abi_render_gpu.c.KE_GPU_VERTEX_FORMAT_FLOAT32X2 => wgpu.WGPUVertexFormat_Float32x2,
        abi_render_gpu.c.KE_GPU_VERTEX_FORMAT_FLOAT32X3 => wgpu.WGPUVertexFormat_Float32x3,
        abi_render_gpu.c.KE_GPU_VERTEX_FORMAT_FLOAT32X4 => wgpu.WGPUVertexFormat_Float32x4,
        abi_render_gpu.c.KE_GPU_VERTEX_FORMAT_SINT16X2 => wgpu.WGPUVertexFormat_Sint16x2,
        abi_render_gpu.c.KE_GPU_VERTEX_FORMAT_SINT16X4 => wgpu.WGPUVertexFormat_Sint16x4,
        abi_render_gpu.c.KE_GPU_VERTEX_FORMAT_UINT8X4_UNORM => wgpu.WGPUVertexFormat_Unorm8x4,
        abi_render_gpu.c.KE_GPU_VERTEX_FORMAT_UINT8X4 => wgpu.WGPUVertexFormat_Uint8x4,
        else => wgpu.WGPUVertexFormat_Float32x4,
    };
}

fn toWgpuBlendFactor(f: abi_render_gpu.c.ke_gpu_blend_factor) wgpu.WGPUBlendFactor {
    return switch (f) {
        abi_render_gpu.c.KE_GPU_BLEND_FACTOR_ZERO => wgpu.WGPUBlendFactor_Zero,
        abi_render_gpu.c.KE_GPU_BLEND_FACTOR_ONE => wgpu.WGPUBlendFactor_One,
        abi_render_gpu.c.KE_GPU_BLEND_FACTOR_SRC_ALPHA => wgpu.WGPUBlendFactor_SrcAlpha,
        abi_render_gpu.c.KE_GPU_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA => wgpu.WGPUBlendFactor_OneMinusSrcAlpha,
        abi_render_gpu.c.KE_GPU_BLEND_FACTOR_DST_ALPHA => wgpu.WGPUBlendFactor_DstAlpha,
        abi_render_gpu.c.KE_GPU_BLEND_FACTOR_ONE_MINUS_DST_ALPHA => wgpu.WGPUBlendFactor_OneMinusDstAlpha,
        abi_render_gpu.c.KE_GPU_BLEND_FACTOR_SRC_COLOR => wgpu.WGPUBlendFactor_Src,
        abi_render_gpu.c.KE_GPU_BLEND_FACTOR_ONE_MINUS_SRC_COLOR => wgpu.WGPUBlendFactor_OneMinusSrc,
        abi_render_gpu.c.KE_GPU_BLEND_FACTOR_DST_COLOR => wgpu.WGPUBlendFactor_Dst,
        abi_render_gpu.c.KE_GPU_BLEND_FACTOR_ONE_MINUS_DST_COLOR => wgpu.WGPUBlendFactor_OneMinusDst,
        else => wgpu.WGPUBlendFactor_Zero,
    };
}

fn toWgpuBlendOp(op: abi_render_gpu.c.ke_gpu_blend_op) wgpu.WGPUBlendOperation {
    return switch (op) {
        abi_render_gpu.c.KE_GPU_BLEND_OP_ADD => wgpu.WGPUBlendOperation_Add,
        abi_render_gpu.c.KE_GPU_BLEND_OP_SUBTRACT => wgpu.WGPUBlendOperation_Subtract,
        abi_render_gpu.c.KE_GPU_BLEND_OP_REVERSE_SUBTRACT => wgpu.WGPUBlendOperation_ReverseSubtract,
        abi_render_gpu.c.KE_GPU_BLEND_OP_MIN => wgpu.WGPUBlendOperation_Min,
        abi_render_gpu.c.KE_GPU_BLEND_OP_MAX => wgpu.WGPUBlendOperation_Max,
        else => wgpu.WGPUBlendOperation_Add,
    };
}

fn toWgpuCompareFunction(f: abi_render_gpu.c.ke_gpu_compare_function) wgpu.WGPUCompareFunction {
    return switch (f) {
        abi_render_gpu.c.KE_GPU_COMPARE_UNDEFINED => wgpu.WGPUCompareFunction_Undefined,
        abi_render_gpu.c.KE_GPU_COMPARE_NEVER => wgpu.WGPUCompareFunction_Never,
        abi_render_gpu.c.KE_GPU_COMPARE_LESS => wgpu.WGPUCompareFunction_Less,
        abi_render_gpu.c.KE_GPU_COMPARE_EQUAL => wgpu.WGPUCompareFunction_Equal,
        abi_render_gpu.c.KE_GPU_COMPARE_LESS_EQUAL => wgpu.WGPUCompareFunction_LessEqual,
        abi_render_gpu.c.KE_GPU_COMPARE_GREATER => wgpu.WGPUCompareFunction_Greater,
        abi_render_gpu.c.KE_GPU_COMPARE_NOT_EQUAL => wgpu.WGPUCompareFunction_NotEqual,
        abi_render_gpu.c.KE_GPU_COMPARE_GREATER_EQUAL => wgpu.WGPUCompareFunction_GreaterEqual,
        abi_render_gpu.c.KE_GPU_COMPARE_ALWAYS => wgpu.WGPUCompareFunction_Always,
        else => wgpu.WGPUCompareFunction_Undefined,
    };
}

fn toWgpuFilter(f: abi_render_gpu.c.ke_gpu_filter) wgpu.WGPUFilterMode {
    return switch (f) {
        abi_render_gpu.c.KE_GPU_FILTER_NEAREST => wgpu.WGPUFilterMode_Nearest,
        abi_render_gpu.c.KE_GPU_FILTER_LINEAR => wgpu.WGPUFilterMode_Linear,
        else => wgpu.WGPUFilterMode_Undefined,
    };
}

fn toWgpuMipmapFilter(f: abi_render_gpu.c.ke_gpu_sampler_mipmap_filter) wgpu.WGPUMipmapFilterMode {
    return switch (f) {
        abi_render_gpu.c.KE_GPU_SAMPLER_MIPMAP_NEAREST => wgpu.WGPUMipmapFilterMode_Nearest,
        abi_render_gpu.c.KE_GPU_SAMPLER_MIPMAP_LINEAR => wgpu.WGPUMipmapFilterMode_Linear,
        else => wgpu.WGPUMipmapFilterMode_Undefined,
    };
}

/// WebGPU has no border colour, so a clamp to the border samples the edge.
fn toWgpuAddressMode(m: abi_render_gpu.c.ke_gpu_address_mode) wgpu.WGPUAddressMode {
    return switch (m) {
        abi_render_gpu.c.KE_GPU_ADDRESS_MODE_REPEAT => wgpu.WGPUAddressMode_Repeat,
        abi_render_gpu.c.KE_GPU_ADDRESS_MODE_MIRRORED_REPEAT => wgpu.WGPUAddressMode_MirrorRepeat,
        abi_render_gpu.c.KE_GPU_ADDRESS_MODE_CLAMP_TO_EDGE => wgpu.WGPUAddressMode_ClampToEdge,
        abi_render_gpu.c.KE_GPU_ADDRESS_MODE_CLAMP_TO_BORDER => wgpu.WGPUAddressMode_ClampToEdge,
        else => wgpu.WGPUAddressMode_Undefined,
    };
}

fn toWgpuStencilOp(op: abi_render_gpu.c.ke_gpu_stencil_op) wgpu.WGPUStencilOperation {
    return switch (op) {
        abi_render_gpu.c.KE_GPU_STENCIL_OP_KEEP => wgpu.WGPUStencilOperation_Keep,
        abi_render_gpu.c.KE_GPU_STENCIL_OP_ZERO => wgpu.WGPUStencilOperation_Zero,
        abi_render_gpu.c.KE_GPU_STENCIL_OP_REPLACE => wgpu.WGPUStencilOperation_Replace,
        abi_render_gpu.c.KE_GPU_STENCIL_OP_INVERT => wgpu.WGPUStencilOperation_Invert,
        abi_render_gpu.c.KE_GPU_STENCIL_OP_INCREMENT_CLAMP => wgpu.WGPUStencilOperation_IncrementClamp,
        abi_render_gpu.c.KE_GPU_STENCIL_OP_DECREMENT_CLAMP => wgpu.WGPUStencilOperation_DecrementClamp,
        else => wgpu.WGPUStencilOperation_Keep,
    };
}

fn toWgpuVertexStepMode(m: abi_render_gpu.c.ke_gpu_vertex_step_mode) wgpu.WGPUVertexStepMode {
    return switch (m) {
        abi_render_gpu.c.KE_GPU_VERTEX_STEP_MODE_VERTEX => wgpu.WGPUVertexStepMode_Vertex,
        abi_render_gpu.c.KE_GPU_VERTEX_STEP_MODE_INSTANCE => wgpu.WGPUVertexStepMode_Instance,
        else => wgpu.WGPUVertexStepMode_Vertex,
    };
}

const heap = @import("heap");
pub const gpa = heap.gpa;

/// The adapter and device are read from locals that the request callbacks write, immediately after
/// each request call, so each request is expected to have finished inside its call.
fn createDeviceState(instance_flags: wgpu.WGPUInstanceFlag) GpuError!*DeviceState {
    const s = gpa.create(DeviceState) catch return GpuError.OutOfMemory;
    errdefer gpa.destroy(s);
    s.async = null;
    s.pending_compiles = [_]?*abi_completion.c.ke_completion{null} ** MAX_PENDING_COMPILES;
    s.pending_compiles_count = 0;

    var extras = std.mem.zeroes(wgpu.WGPUInstanceExtras);
    extras.chain.sType = wgpu.WGPUSType_InstanceExtras;
    extras.flags = instance_flags;
    const instance_desc = wgpu.WGPUInstanceDescriptor{ .nextInChain = if (instance_flags != wgpu.WGPUInstanceFlag_Default) &extras.chain else null };
    s.instance = wgpu.wgpuCreateInstance(&instance_desc) orelse
        return GpuError.DeviceCreationFailed;
    errdefer wgpu.wgpuInstanceRelease(s.instance);

    const adapter_opts = wgpu.WGPURequestAdapterOptions{
        .nextInChain = null,
        .compatibleSurface = null,
        .powerPreference = wgpu.WGPUPowerPreference_HighPerformance,
        .backendType = wgpu.WGPUBackendType_Undefined,
        .forceFallbackAdapter = 0,
    };
    var adapter: wgpu.WGPUAdapter = null;
    _ = wgpu.wgpuInstanceRequestAdapter(s.instance, &adapter_opts, .{
        .mode = wgpu.WGPUCallbackMode_AllowSpontaneous,
        .callback = adapterCallback,
        .userdata1 = @ptrCast(&adapter),
        .userdata2 = null,
    });
    s.adapter = adapter orelse return GpuError.NoAdapter;
    errdefer wgpu.wgpuAdapterRelease(s.adapter);

    var wgpu_device: wgpu.WGPUDevice = null;
    _ = wgpu.wgpuAdapterRequestDevice(s.adapter, null, .{
        .mode = wgpu.WGPUCallbackMode_AllowSpontaneous,
        .callback = deviceCallback,
        .userdata1 = @ptrCast(&wgpu_device),
        .userdata2 = null,
    });
    s.device = wgpu_device orelse return GpuError.DeviceCreationFailed;
    errdefer wgpu.wgpuDeviceRelease(s.device);

    s.queue = wgpu.wgpuDeviceGetQueue(s.device);

    return s;
}

/// Builds the vtable half of the device with the state as its handle. On failure the factory
/// releases the state.
fn createDeviceVtable(s: *DeviceState) GpuError!*abi_render_gpu.c.ke_gpu_device {
    const dev = gpa.create(abi_render_gpu.c.ke_gpu_device) catch return GpuError.OutOfMemory;
    dev.* = .{
        .handle = s,
        .get_default_queue = getDefaultQueue,
        .queue_submit = queueSubmit,
        .queue_poll = queuePoll,
        .queue_wait_idle = queueWaitIdle,
        .create_buffer = createBuffer,
        .create_texture = createTexture,
        .create_texture_view = createTextureView,
        .create_sampler = createSampler,
        .create_shader_module = createShaderModule,
        .create_render_pipeline = createRenderPipeline,
        .create_compute_pipeline = createComputePipeline,
        .create_bind_group_layout = createBindGroupLayout,
        .create_bind_group = createBindGroup,
        .destroy_buffer = destroyBuffer,
        .destroy_texture = destroyTexture,
        .destroy_texture_view = destroyTextureView,
        .destroy_sampler = destroySampler,
        .destroy_shader_module = destroyShaderModule,
        .destroy_pipeline = destroyPipeline,
        .destroy_bind_group_layout = destroyBindGroupLayout,
        .destroy_bind_group = destroyBindGroup,
        .create_command_encoder = createCommandEncoder,
        .write_buffer = writeBuffer,
        .map_buffer = mapBuffer,
        .map_buffer_write = mapBufferWrite,
        .unmap_buffer = unmapBuffer,
        .get_capabilities = getCapabilities,
        .shader_language = shaderLanguage,
        .get_ndc_convention = getNdcConvention,
        .create_render_pipeline_async = createRenderPipelineAsync,
        .flush_pipeline_compiles = flushPipelineCompiles,
        .map_buffer_read = mapBufferRead,
        .destroy_compute_pipeline = destroyComputePipeline,
    };
    return dev;
}

/// Applies `config` as given, or the defaults of every field when it is null; `async` is
/// borrowed, kept by the state and never freed here. Creates the wgpu instance, adapter, device and
/// queue, then the vtable whose handle is the `DeviceState`. A failed creation fails as not
/// initialised or out of memory, logging why, and leaves the handle zeroed, with every object
/// created on the way already released. The written `destroy` releases the wgpu objects and the
/// state without waiting for compiles still listed.
/// The device's settings: the contract's keys, with this implementation's defaults.
const DeviceSettings = struct {
    enable_validation: bool = false,
    debug_labels: bool = false,
};

pub export fn ke_gpu_device_webgpu_create(
    async: ?*abi_async.c.ke_async,
    settings: ?*abi_settings.c.ke_settings,
    out_ready: ?*?*abi_completion.c.ke_completion,
    out_device: ?*abi_render_gpu.c.ke_gpu_device_handle,
) abi_result.c.ke_result {
    const out = out_device orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    const ready = out_ready orelse return R.code(error.InvalidArgument);
    ready.* = null;
    const given = settings_schema.read(DeviceSettings, settings orelse {
        log.warn("gpu device: no settings", .{});
        return R.code(error.InvalidArgument);
    }) catch |err| return R.code(err);
    var instance_flags: wgpu.WGPUInstanceFlag = wgpu.WGPUInstanceFlag_Default;
    if (given.enable_validation) instance_flags |= wgpu.WGPUInstanceFlag_Validation;
    if (given.debug_labels) instance_flags |= wgpu.WGPUInstanceFlag_Debug;
    const s = createDeviceState(instance_flags) catch |err| {
        log.warn("webgpu: device initialisation failed: {s}", .{@errorName(err)});
        return codeOf(err);
    };
    s.async = async;

    const dev = createDeviceVtable(s) catch |err| {
        wgpu.wgpuQueueRelease(s.queue);
        wgpu.wgpuDeviceRelease(s.device);
        wgpu.wgpuAdapterRelease(s.adapter);
        wgpu.wgpuInstanceRelease(s.instance);
        gpa.destroy(s);
        return codeOf(err);
    };

    out.* = .{ .ref = dev, .destroy = deviceDestroy };
    ready.* = &finished;
    return R.ok;
}

/// The completion the factory hands out: the device is ready before the factory returns, so it is
/// finished from the start, with nothing to free when it is released.
var finished: abi_completion.c.ke_completion = .{ .handle = null, .poll = finishedPoll, .wait = finishedWait, .release = finishedRelease };

/// Slot `poll` of `finished`.
fn finishedPoll(_: ?*abi_completion.c.ke_completion, out_result: ?*abi_result.c.ke_result) callconv(.c) bool {
    if (out_result) |r| r.* = R.ok;
    return true;
}

/// Slot `wait` of `finished`.
fn finishedWait(_: ?*abi_completion.c.ke_completion) callconv(.c) abi_result.c.ke_result {
    return R.ok;
}

/// Slot `release` of `finished`.
fn finishedRelease(_: ?*abi_completion.c.ke_completion) callconv(.c) void {}

/// The destroy slot of the factory's owner wrapper. It cancels the compiles still listed in
/// `pending_compiles` and waits for them and for the device's own work, so every callback given to the
/// device has run before the device is released.
fn deviceDestroy(dev: [*c]abi_render_gpu.c.ke_gpu_device) callconv(.c) void {
    const s = state(dev);
    if (s.async) |async| {
        for (s.pending_compiles[0..s.pending_compiles_count]) |completion| _ = async.cancel.?(async, completion);
    }
    flushPipelineCompiles(dev);
    queueWaitIdle(dev, 0);
    wgpu.wgpuQueueRelease(s.queue);
    wgpu.wgpuDeviceRelease(s.device);
    wgpu.wgpuAdapterRelease(s.adapter);
    wgpu.wgpuInstanceRelease(s.instance);
    gpa.destroy(s);
    gpa.destroy(ptr(dev));
}

/// Runs inside the adapter request made by `createDeviceState`. The status is ignored, so a failed
/// request leaves the local null.
fn adapterCallback(
    _: wgpu.WGPURequestAdapterStatus,
    adapter: wgpu.WGPUAdapter,
    _: wgpu.WGPUStringView,
    userdata1: ?*anyopaque,
    _: ?*anyopaque,
) callconv(.c) void {
    const out: *wgpu.WGPUAdapter = @ptrCast(@alignCast(userdata1));
    out.* = adapter;
}

/// Runs inside the device request made by `createDeviceState`. As with the adapter, a failure is
/// seen only as a null device.
fn deviceCallback(
    _: wgpu.WGPURequestDeviceStatus,
    device: wgpu.WGPUDevice,
    _: wgpu.WGPUStringView,
    userdata1: ?*anyopaque,
    _: ?*anyopaque,
) callconv(.c) void {
    const out: *wgpu.WGPUDevice = @ptrCast(@alignCast(userdata1));
    out.* = device;
}

/// Returns the wgpu queue of the device, stored as the handle.
pub fn getDefaultQueue(dev: [*c]abi_render_gpu.c.ke_gpu_device) callconv(.c) abi_render.c.ke_gpu_queue {
    return @intFromPtr(state(dev).queue);
}

/// Submits at most as many command buffers as its local array holds. Any beyond that are dropped
/// with no error set.
fn queueSubmit(
    _: [*c]abi_render_gpu.c.ke_gpu_device,
    q: abi_render.c.ke_gpu_queue,
    cmds: [*c]const ?*abi_render_gpu.c.ke_gpu_command_buffer,
    cmd_count: u32,
) callconv(.c) void {
    if (cmd_count == 0) return;
    var buf: [64]wgpu.WGPUCommandBuffer = undefined;
    const n = @min(cmd_count, buf.len);
    for (0..n) |i| buf[i] = @ptrCast(cmds[i].?.handle);
    wgpu.wgpuQueueSubmit(@ptrFromInt(q), @intCast(n), &buf);
}

/// Called by `queuePoll` and by `createRenderPipelineAsync` before it checks the pending list. A
/// finished compile is released and removed; removal moves the last pending entry into the freed
/// slot, so pending compiles are not kept in submission order.
fn reapCompletedCompiles(s: *DeviceState) void {
    var i: u32 = 0;
    while (i < s.pending_compiles_count) {
        const completion = s.pending_compiles[i].?;
        var code: abi_result.c.ke_result = R.ok;
        if (completion.poll.?(completion, &code)) {
            completion.release.?(completion);
            s.pending_compiles_count -= 1;
            s.pending_compiles[i] = s.pending_compiles[s.pending_compiles_count];
            continue;
        }
        i += 1;
    }
}

/// Reaps the finished compile tasks, then pumps the wgpu event loop without blocking, so the
/// callbacks of completed work fire on the calling thread.
fn queuePoll(dev: [*c]abi_render_gpu.c.ke_gpu_device, _: abi_render.c.ke_gpu_queue) callconv(.c) void {
    const s = state(dev);
    reapCompletedCompiles(s);
    _ = wgpu.wgpuDevicePoll(s.device, 0, null);
}

/// Blocks the caller until the wgpu device has no work in flight.
fn queueWaitIdle(dev: [*c]abi_render_gpu.c.ke_gpu_device, _: abi_render.c.ke_gpu_queue) callconv(.c) void {
    _ = wgpu.wgpuDevicePoll(state(dev).device, 1, null);
}

fn mapBufferUsage(ke_usage: abi_render.c.ke_gpu_buffer_usage) wgpu.WGPUBufferUsage {
    var u: wgpu.WGPUBufferUsage = wgpu.WGPUBufferUsage_None;
    if (ke_usage & abi_render_gpu.c.KE_GPU_BUFFER_USAGE_MAP_READ != 0) u |= wgpu.WGPUBufferUsage_MapRead;
    if (ke_usage & abi_render_gpu.c.KE_GPU_BUFFER_USAGE_MAP_WRITE != 0) u |= wgpu.WGPUBufferUsage_MapWrite;
    if (ke_usage & abi_render_gpu.c.KE_GPU_BUFFER_USAGE_COPY_SRC != 0) u |= wgpu.WGPUBufferUsage_CopySrc;
    if (ke_usage & abi_render_gpu.c.KE_GPU_BUFFER_USAGE_COPY_DST != 0) u |= wgpu.WGPUBufferUsage_CopyDst;
    if (ke_usage & abi_render_gpu.c.KE_GPU_BUFFER_USAGE_INDEX != 0) u |= wgpu.WGPUBufferUsage_Index;
    if (ke_usage & abi_render_gpu.c.KE_GPU_BUFFER_USAGE_VERTEX != 0) u |= wgpu.WGPUBufferUsage_Vertex;
    if (ke_usage & abi_render_gpu.c.KE_GPU_BUFFER_USAGE_UNIFORM != 0) u |= wgpu.WGPUBufferUsage_Uniform;
    if (ke_usage & abi_render_gpu.c.KE_GPU_BUFFER_USAGE_STORAGE != 0) u |= wgpu.WGPUBufferUsage_Storage;
    if (ke_usage & abi_render_gpu.c.KE_GPU_BUFFER_USAGE_INDIRECT != 0) u |= wgpu.WGPUBufferUsage_Indirect;
    return u;
}

fn mapTextureUsage(ke_usage: abi_render.c.ke_gpu_texture_usage) wgpu.WGPUTextureUsage {
    var u: wgpu.WGPUTextureUsage = wgpu.WGPUTextureUsage_None;
    if (ke_usage & abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_COPY_SRC != 0) u |= wgpu.WGPUTextureUsage_CopySrc;
    if (ke_usage & abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_COPY_DST != 0) u |= wgpu.WGPUTextureUsage_CopyDst;
    if (ke_usage & abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_SAMPLED != 0) u |= wgpu.WGPUTextureUsage_TextureBinding;
    if (ke_usage & abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_STORAGE != 0) u |= wgpu.WGPUTextureUsage_StorageBinding;
    if (ke_usage & abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_COLOR_ATTACH != 0) u |= wgpu.WGPUTextureUsage_RenderAttachment;
    if (ke_usage & abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_DEPTH_ATTACH != 0) u |= wgpu.WGPUTextureUsage_RenderAttachment;
    return u;
}

fn mapShaderStage(ke_stage: abi_render.c.ke_gpu_shader_stage) wgpu.WGPUShaderStage {
    var s: wgpu.WGPUShaderStage = wgpu.WGPUShaderStage_None;
    if (ke_stage & abi_render_gpu.c.KE_GPU_SHADER_STAGE_VERTEX != 0) s |= wgpu.WGPUShaderStage_Vertex;
    if (ke_stage & abi_render_gpu.c.KE_GPU_SHADER_STAGE_FRAGMENT != 0) s |= wgpu.WGPUShaderStage_Fragment;
    if (ke_stage & abi_render_gpu.c.KE_GPU_SHADER_STAGE_COMPUTE != 0) s |= wgpu.WGPUShaderStage_Compute;
    return s;
}

fn labelView(label: [*c]const u8) wgpu.WGPUStringView {
    return .{ .data = label, .length = if (label == null) 0 else wgpu.WGPU_STRLEN };
}

/// Opens a labeled group on the raw render pass; the label is copied by wgpu.
fn rpPushDebugGroup(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass, label: [*c]const u8) callconv(.c) void {
    wgpu.wgpuRenderPassEncoderPushDebugGroup(@ptrCast(rp.*.handle), labelView(label));
}
/// Closes the innermost debug group of the raw render pass.
fn rpPopDebugGroup(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass) callconv(.c) void {
    wgpu.wgpuRenderPassEncoderPopDebugGroup(@ptrCast(rp.*.handle));
}
/// Inserts a labeled marker into the raw render pass.
fn rpInsertDebugMarker(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass, label: [*c]const u8) callconv(.c) void {
    wgpu.wgpuRenderPassEncoderInsertDebugMarker(@ptrCast(rp.*.handle), labelView(label));
}
/// Opens a labeled group on the raw compute pass; the label is copied by wgpu.
fn cpPushDebugGroup(cp: [*c]abi_render_gpu.c.ke_gpu_compute_pass, label: [*c]const u8) callconv(.c) void {
    wgpu.wgpuComputePassEncoderPushDebugGroup(@ptrCast(cp.*.handle), labelView(label));
}
/// Closes the innermost debug group of the raw compute pass.
fn cpPopDebugGroup(cp: [*c]abi_render_gpu.c.ke_gpu_compute_pass) callconv(.c) void {
    wgpu.wgpuComputePassEncoderPopDebugGroup(@ptrCast(cp.*.handle));
}
/// Inserts a labeled marker into the raw compute pass.
fn cpInsertDebugMarker(cp: [*c]abi_render_gpu.c.ke_gpu_compute_pass, label: [*c]const u8) callconv(.c) void {
    wgpu.wgpuComputePassEncoderInsertDebugMarker(@ptrCast(cp.*.handle), labelView(label));
}
/// Opens a labeled group on the raw command encoder; the label is copied by wgpu.
fn encPushDebugGroup(enc: [*c]abi_render_gpu.c.ke_gpu_command_encoder, label: [*c]const u8) callconv(.c) void {
    wgpu.wgpuCommandEncoderPushDebugGroup(@ptrCast(enc.*.handle), labelView(label));
}
/// Closes the innermost debug group of the raw command encoder.
fn encPopDebugGroup(enc: [*c]abi_render_gpu.c.ke_gpu_command_encoder) callconv(.c) void {
    wgpu.wgpuCommandEncoderPopDebugGroup(@ptrCast(enc.*.handle));
}
/// Inserts a labeled marker into the raw command encoder.
fn encInsertDebugMarker(enc: [*c]abi_render_gpu.c.ke_gpu_command_encoder, label: [*c]const u8) callconv(.c) void {
    wgpu.wgpuCommandEncoderInsertDebugMarker(@ptrCast(enc.*.handle), labelView(label));
}

/// Creates the buffer inside a validation error scope that is polled before returning; a
/// captured message releases the buffer, fails as general, logging the message, and writes
/// the invalid handle. Initial data is copied in with a queue write only after the error scope has
/// passed, so a rejected buffer receives no data.
fn createBuffer(dev: [*c]abi_render_gpu.c.ke_gpu_device, p: [*c]const abi_render_gpu.c.ke_gpu_buffer_desc, out: ?*abi_render.c.ke_gpu_buffer) callconv(.c) abi_result.c.ke_result {
    const o = out orelse return R.code(error.InvalidArgument);
    o.* = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    const pp = @as(*const abi_render_gpu.c.ke_gpu_buffer_desc, @ptrCast(p));
    const s = state(dev);
    var usage = mapBufferUsage(pp.usage);
    if (pp.initial_data != null) usage |= wgpu.WGPUBufferUsage_CopyDst;
    const desc = wgpu.WGPUBufferDescriptor{
        .nextInChain = null,
        .label = labelView(pp.label),
        .usage = usage,
        .size = pp.size,
        .mappedAtCreation = if (pp.mapped_at_creation) 1 else 0,
    };

    pushScope(s.device);
    const buf: wgpu.WGPUBuffer = wgpu.wgpuDeviceCreateBuffer(s.device, &desc);
    if (scopeFailed(s.device, buf != null, "buffer")) {
        if (buf != null) wgpu.wgpuBufferRelease(buf);
        return R.code(error.General);
    }
    const handle = buf.?;
    if (pp.initial_data != null) wgpu.wgpuQueueWriteBuffer(s.queue, handle, 0, pp.initial_data, pp.size);
    o.* = @intFromPtr(handle);
    return R.ok;
}

/// Shares the error scope protocol of `createBuffer`. A repack buffer that cannot be allocated
/// returns the texture with the layers from that one on not uploaded.
fn createTexture(dev: [*c]abi_render_gpu.c.ke_gpu_device, p: [*c]const abi_render_gpu.c.ke_gpu_texture_desc, out: ?*abi_render.c.ke_gpu_texture) callconv(.c) abi_result.c.ke_result {
    const o = out orelse return R.code(error.InvalidArgument);
    o.* = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    const pp = @as(*const abi_render_gpu.c.ke_gpu_texture_desc, @ptrCast(p));
    const s = state(dev);
    var usage = mapTextureUsage(pp.usage);
    if (pp.initial_data != null) usage |= wgpu.WGPUTextureUsage_CopyDst;
    const fmt = toWgpuTextureFormat(pp.format);
    const desc = wgpu.WGPUTextureDescriptor{
        .nextInChain = null,
        .label = labelView(pp.label),
        .usage = usage,
        .dimension = toWgpuTextureDimension(pp.dimension),
        .size = .{ .width = pp.width, .height = pp.height, .depthOrArrayLayers = if (pp.depth_or_array_layers == 0) 1 else pp.depth_or_array_layers },
        .format = fmt,
        .mipLevelCount = if (pp.mip_level_count == 0) 1 else pp.mip_level_count,
        .sampleCount = if (pp.sample_count == 0) 1 else pp.sample_count,
        .viewFormatCount = 0,
        .viewFormats = null,
    };
    pushScope(s.device);
    const made: wgpu.WGPUTexture = wgpu.wgpuDeviceCreateTexture(s.device, &desc);
    if (scopeFailed(s.device, made != null, "texture")) {
        if (made != null) wgpu.wgpuTextureRelease(made);
        return R.code(error.General);
    }
    const tex = made.?;
    if (pp.initial_data != null) {
        const bytes_per_pixel: u32 = 4;
        const unaligned_bpr: u32 = pp.width * bytes_per_pixel;
        const bytes_per_row: u32 = std.mem.alignForward(u32, unaligned_bpr, copy_row_alignment);
        const face_bytes: usize = @as(usize, unaligned_bpr) * pp.height;
        const layers: u32 = if (pp.depth_or_array_layers == 0) 1 else pp.depth_or_array_layers;
        const src_bytes: [*]const u8 = @ptrCast(pp.initial_data);
        const layout = wgpu.WGPUTexelCopyBufferLayout{
            .offset = 0,
            .bytesPerRow = bytes_per_row,
            .rowsPerImage = pp.height,
        };
        const extent = wgpu.WGPUExtent3D{ .width = pp.width, .height = pp.height, .depthOrArrayLayers = 1 };
        var layer: u32 = 0;
        while (layer < layers) : (layer += 1) {
            const dst = wgpu.WGPUTexelCopyTextureInfo{
                .texture = tex,
                .mipLevel = 0,
                .origin = .{ .x = 0, .y = 0, .z = layer },
                .aspect = wgpu.WGPUTextureAspect_All,
            };
            const src_off = @as(usize, layer) * face_bytes;
            if (bytes_per_row == unaligned_bpr) {
                wgpu.wgpuQueueWriteTexture(s.queue, &dst, src_bytes + src_off, face_bytes, &layout, &extent);
            } else {
                const staging_size = bytes_per_row * pp.height;
                const staging = std.heap.page_allocator.alloc(u8, staging_size) catch {
                    o.* = @intFromPtr(tex);
                    return R.ok;
                };
                defer std.heap.page_allocator.free(staging);
                for (0..pp.height) |row| {
                    const so = src_off + row * unaligned_bpr;
                    const do = row * bytes_per_row;
                    @memcpy(staging[do .. do + unaligned_bpr], src_bytes[so .. so + unaligned_bpr]);
                }
                wgpu.wgpuQueueWriteTexture(s.queue, &dst, staging.ptr, staging_size, &layout, &extent);
            }
        }
    }
    o.* = @intFromPtr(tex);
    return R.ok;
}

/// Shares the error scope protocol of `createBuffer`.
fn createTextureView(dev: [*c]abi_render_gpu.c.ke_gpu_device, tex: abi_render.c.ke_gpu_texture, p: [*c]const abi_render_gpu.c.ke_gpu_texture_view_desc, out: ?*abi_render.c.ke_gpu_texture_view) callconv(.c) abi_result.c.ke_result {
    const o = out orelse return R.code(error.InvalidArgument);
    o.* = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    const pp = @as(*const abi_render_gpu.c.ke_gpu_texture_view_desc, @ptrCast(p));
    const desc = wgpu.WGPUTextureViewDescriptor{
        .nextInChain = null,
        .label = labelView(pp.label),
        .format = toWgpuTextureFormat(pp.format),
        .dimension = toWgpuTextureViewDimension(pp.dimension),
        .aspect = toWgpuTextureAspect(pp.aspect),
        .baseMipLevel = pp.base_mip_level,
        .mipLevelCount = if (pp.mip_level_count == 0) 1 else pp.mip_level_count,
        .baseArrayLayer = pp.base_array_layer,
        .arrayLayerCount = if (pp.array_layer_count == 0) 1 else pp.array_layer_count,
    };
    const wgpu_tex: wgpu.WGPUTexture = @ptrFromInt(tex);
    const device = state(dev).device;
    pushScope(device);
    const view = wgpu.wgpuTextureCreateView(wgpu_tex, &desc);
    if (scopeFailed(device, view != null, "texture view")) {
        if (view != null) wgpu.wgpuTextureViewRelease(view);
        return R.code(error.General);
    }
    o.* = @intFromPtr(view);
    return R.ok;
}

/// Returns the sampler as a handle, with each filter and address mode translated to wgpu's.
/// Shares the error scope protocol of `createBuffer`.
fn createSampler(dev: [*c]abi_render_gpu.c.ke_gpu_device, p: [*c]const abi_render_gpu.c.ke_gpu_sampler_desc, out: ?*abi_render.c.ke_gpu_sampler) callconv(.c) abi_result.c.ke_result {
    const o = out orelse return R.code(error.InvalidArgument);
    o.* = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    const pp = @as(*const abi_render_gpu.c.ke_gpu_sampler_desc, @ptrCast(p));
    const desc = wgpu.WGPUSamplerDescriptor{
        .nextInChain = null,
        .label = labelView(pp.label),
        .addressModeU = toWgpuAddressMode(pp.address_mode_u),
        .addressModeV = toWgpuAddressMode(pp.address_mode_v),
        .addressModeW = toWgpuAddressMode(pp.address_mode_w),
        .magFilter = toWgpuFilter(pp.mag_filter),
        .minFilter = toWgpuFilter(pp.min_filter),
        .mipmapFilter = toWgpuMipmapFilter(pp.mipmap_filter),
        .lodMinClamp = pp.lod_min_clamp,
        .lodMaxClamp = pp.lod_max_clamp,
        .compare = toWgpuCompareFunction(pp.compare),
        .maxAnisotropy = pp.max_anisotropy,
    };
    const device = state(dev).device;
    pushScope(device);
    const sampler = wgpu.wgpuDeviceCreateSampler(device, &desc);
    if (scopeFailed(device, sampler != null, "sampler")) {
        if (sampler != null) wgpu.wgpuSamplerRelease(sampler);
        return R.code(error.General);
    }
    o.* = @intFromPtr(sampler);
    return R.ok;
}

/// Answers WGSL; `createShaderModule` also accepts SPIR-V by its magic number.
fn shaderLanguage(_: [*c]abi_render_gpu.c.ke_gpu_device) callconv(.c) abi_render_gpu.c.ke_gpu_shader_language {
    return abi_render_gpu.c.KE_GPU_SHADER_LANG_WGSL;
}

/// Answers depth zero to one, no y flip and a left-handed clip space.
fn getNdcConvention(_: [*c]abi_render_gpu.c.ke_gpu_device) callconv(.c) abi_render_gpu.c.ke_ndc_convention {
    return .{ .z_zero_to_one = true, .y_flip = false };
}

const SPIRV_MAGIC: u32 = 0x07230203;

/// Lives on the caller's stack for one error scope. `popErrorCallback` writes it during the poll
/// that follows the pop, so the caller reads it only after that poll. The message is cut to fit
/// `buf`.
const ScopeError = struct {
    captured: bool,
    buf: [512]u8,
};

/// Each error it is given sets `captured` and replaces the message, so the last error the scope
/// reports is the one kept.
fn popErrorCallback(
    _: wgpu.WGPUPopErrorScopeStatus,
    etype: wgpu.WGPUErrorType,
    message: wgpu.WGPUStringView,
    ud1: ?*anyopaque,
    _: ?*anyopaque,
) callconv(.c) void {
    const se: *ScopeError = @ptrCast(@alignCast(ud1));
    if (etype == wgpu.WGPUErrorType_NoError) return;
    se.captured = true;
    if (message.data != null and message.length > 0) {
        const n = @min(message.length, se.buf.len - 1);
        @memcpy(se.buf[0..n], message.data[0..n]);
        se.buf[n] = 0;
    } else {
        se.buf[0] = 0;
    }
}

/// Opens the validation error scope that `scopeFailed` closes.
fn pushScope(device: wgpu.WGPUDevice) void {
    wgpu.wgpuDevicePushErrorScope(device, wgpu.WGPUErrorFilter_Validation);
}

/// Closes the scope `pushScope` opened and polls the device until its result is in. Answers true,
/// logging what `what` names and the reason, when the scope captured a validation message or when
/// `made` is false, which is wgpu returning no object.
fn scopeFailed(device: wgpu.WGPUDevice, made: bool, comptime what: []const u8) bool {
    var se = ScopeError{ .captured = false, .buf = undefined };
    _ = wgpu.wgpuDevicePopErrorScope(device, .{
        .nextInChain = null,
        .mode = wgpu.WGPUCallbackMode_AllowSpontaneous,
        .callback = popErrorCallback,
        .userdata1 = &se,
        .userdata2 = null,
    });
    _ = wgpu.wgpuDevicePoll(device, 1, null);
    if (se.captured) {
        log.warn(what ++ " rejected: {s}", .{std.mem.sliceTo(&se.buf, 0)});
        return true;
    }
    if (!made) {
        log.warn(what ++ " rejected: wgpu returned no object", .{});
        return true;
    }
    return false;
}

/// Reads the code as SPIR-V when it is at least four bytes long and its first word is
/// `SPIRV_MAGIC`, otherwise as WGSL. The module is created inside a validation error scope that
/// is polled before returning; a captured error releases the module and fails as general, logging the message.
fn createShaderModule(dev: [*c]abi_render_gpu.c.ke_gpu_device, p: [*c]const abi_render_gpu.c.ke_gpu_shader_module_desc, out: ?*abi_render.c.ke_gpu_shader_module) callconv(.c) abi_result.c.ke_result {
    const o = out orelse return R.code(error.InvalidArgument);
    o.* = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    const pp = @as(*const abi_render_gpu.c.ke_gpu_shader_module_desc, @ptrCast(p));
    const device = state(dev).device;

    const is_spirv = pp.byte_size >= 4 and
        @as(*align(1) const u32, @ptrCast(pp.code)).* == SPIRV_MAGIC;

    var desc = wgpu.WGPUShaderModuleDescriptor{
        .nextInChain = null,
        .label = labelView(pp.label),
    };
    var spirv: wgpu.WGPUShaderSourceSPIRV = undefined;
    const wgsl = wgpu.WGPUShaderSourceWGSL{
        .chain = .{ .next = null, .sType = wgpu.WGPUSType_ShaderSourceWGSL },
        .code = .{ .data = @ptrCast(pp.code), .length = if (pp.byte_size != 0) pp.byte_size else wgpu.WGPU_STRLEN },
    };
    if (is_spirv) {
        spirv = .{
            .chain = .{ .next = null, .sType = wgpu.WGPUSType_ShaderSourceSPIRV },
            .codeSize = @intCast(pp.byte_size / 4),
            .code = @ptrCast(@alignCast(pp.code)),
        };
        desc.nextInChain = @ptrCast(&spirv);
    } else {
        desc.nextInChain = @ptrCast(&wgsl);
    }

    pushScope(device);
    const handle = wgpu.wgpuDeviceCreateShaderModule(device, &desc);
    if (scopeFailed(device, handle != null, "shader module")) {
        if (handle != null) wgpu.wgpuShaderModuleRelease(handle);
        return R.code(error.General);
    }
    o.* = @intFromPtr(handle);
    return R.ok;
}

/// Every pointer in `desc` points into this struct, so it must not move until `desc` has been
/// consumed. `pipeline_layout` is created by `buildRenderPipelineDescriptor` and released by its
/// caller.
const RenderPipelineDescBuild = struct {
    desc: wgpu.WGPURenderPipelineDescriptor,
    pipeline_layout: wgpu.WGPUPipelineLayout,
    wgpu_attrs: [32]wgpu.WGPUVertexAttribute,
    wgpu_bufs: [8]wgpu.WGPUVertexBufferLayout,
    color_targets: [8]wgpu.WGPUColorTargetState,
    wgpu_blend: wgpu.WGPUBlendState,
    ds_state: wgpu.WGPUDepthStencilState,
    frag_state: wgpu.WGPUFragmentState,
    bgl_handles: [4]wgpu.WGPUBindGroupLayout,
};

/// Fills `build` in place. Attributes and vertex buffers beyond the fixed capacities of the arrays
/// in `build` are dropped with no error.
fn buildRenderPipelineDescriptor(dev: [*c]abi_render_gpu.c.ke_gpu_device, p: [*c]const abi_render_gpu.c.ke_gpu_render_pipeline_desc, build: *RenderPipelineDescBuild) void {
    const pp = @as(*const abi_render_gpu.c.ke_gpu_render_pipeline_desc, @ptrCast(p));

    var attr_offset: usize = 0;
    const buf_count = @min(pp.vertex_buffer_count, build.wgpu_bufs.len);

    for (0..buf_count) |bi| {
        const src_buf = @as(*const abi_render_gpu.c.ke_gpu_vertex_buffer_layout, @ptrCast(&pp.vertex_buffers.?[bi]));
        const ac = @min(src_buf.attribute_count, 32 - attr_offset);
        for (0..ac) |ai| {
            const src_a = @as(*const abi_render_gpu.c.ke_gpu_vertex_attribute, @ptrCast(&src_buf.attributes.?[ai]));
            build.wgpu_attrs[attr_offset + ai] = .{
                .format = toWgpuVertexFormat(src_a.format),
                .offset = src_a.offset,
                .shaderLocation = src_a.shader_location,
            };
        }
        build.wgpu_bufs[bi] = .{
            .arrayStride = src_buf.stride,
            .stepMode = toWgpuVertexStepMode(src_buf.step_mode),
            .attributeCount = ac,
            .attributes = &build.wgpu_attrs[attr_offset],
        };
        attr_offset += ac;
    }

    const target_count = @min(@max(pp.color_target_count, 1), 8);
    const bs = pp.blend_state;
    build.wgpu_blend = .{
        .color = .{
            .srcFactor = toWgpuBlendFactor(bs.src_color),
            .dstFactor = toWgpuBlendFactor(bs.dst_color),
            .operation = toWgpuBlendOp(bs.color_op),
        },
        .alpha = .{
            .srcFactor = toWgpuBlendFactor(bs.src_alpha),
            .dstFactor = toWgpuBlendFactor(bs.dst_alpha),
            .operation = toWgpuBlendOp(bs.alpha_op),
        },
    };
    for (0..target_count) |ti| {
        const fmt = pp.color_target_formats[ti];
        build.color_targets[ti] = .{
            .nextInChain = null,
            .format = toWgpuTextureFormat(fmt),
            .blend = if (bs.blend_enabled) &build.wgpu_blend else null,
            .writeMask = pp.blend_state.write_mask,
        };
    }
    build.frag_state = .{
        .nextInChain = null,
        .module = @ptrFromInt(pp.fragment_module),
        .entryPoint = .{ .data = if (pp.fragment_entry != null) pp.fragment_entry else "main", .length = wgpu.WGPU_STRLEN },
        .constantCount = 0,
        .constants = null,
        .targetCount = target_count,
        .targets = &build.color_targets,
    };

    const ds = pp.depth_stencil;
    build.ds_state = .{
        .nextInChain = null,
        .format = wgpu.WGPUTextureFormat_Depth32Float,
        .depthWriteEnabled = @intFromBool(ds.depth_write_enabled),
        .depthCompare = toWgpuCompareFunction(ds.depth_compare),
        .stencilFront = .{
            .compare = toWgpuCompareFunction(ds.stencil_front_compare),
            .failOp = toWgpuStencilOp(ds.stencil_front_fail),
            .depthFailOp = toWgpuStencilOp(ds.stencil_front_depth_fail),
            .passOp = toWgpuStencilOp(ds.stencil_front_pass),
        },
        .stencilBack = .{
            .compare = toWgpuCompareFunction(ds.stencil_back_compare),
            .failOp = toWgpuStencilOp(ds.stencil_back_fail),
            .depthFailOp = toWgpuStencilOp(ds.stencil_back_depth_fail),
            .passOp = toWgpuStencilOp(ds.stencil_back_pass),
        },
        .stencilReadMask = ds.stencil_read_mask,
        .stencilWriteMask = ds.stencil_write_mask,
        .depthBias = 0,
        .depthBiasSlopeScale = 0.0,
        .depthBiasClamp = 0.0,
    };

    build.pipeline_layout = null;
    if (pp.bind_group_layout_count > 0) {
        const bgl_count = @min(pp.bind_group_layout_count, build.bgl_handles.len);
        for (0..bgl_count) |i| build.bgl_handles[i] = @ptrFromInt(pp.bind_group_layouts[i]);
        const layout_desc = wgpu.WGPUPipelineLayoutDescriptor{
            .nextInChain = null,
            .label = labelView(pp.label),
            .bindGroupLayoutCount = bgl_count,
            .bindGroupLayouts = &build.bgl_handles,
        };
        build.pipeline_layout = wgpu.wgpuDeviceCreatePipelineLayout(state(dev).device, &layout_desc);
    }

    build.desc = .{
        .nextInChain = null,
        .label = labelView(pp.label),
        .layout = build.pipeline_layout,
        .vertex = .{
            .nextInChain = null,
            .module = @ptrFromInt(pp.vertex_module),
            .entryPoint = .{ .data = if (pp.vertex_entry != null) pp.vertex_entry else "main", .length = wgpu.WGPU_STRLEN },
            .constantCount = 0,
            .constants = null,
            .bufferCount = buf_count,
            .buffers = if (buf_count > 0) &build.wgpu_bufs else null,
        },
        .primitive = .{
            .nextInChain = null,
            .topology = toWgpuPrimitiveTopology(pp.primitive_topology),
            .stripIndexFormat = wgpu.WGPUIndexFormat_Undefined,
            .frontFace = toWgpuFrontFace(pp.front_face),
            .cullMode = toWgpuCullMode(pp.cull_mode),
        },
        .depthStencil = if (ds.depth_test_enabled) &build.ds_state else null,
        .multisample = .{
            .nextInChain = null,
            .count = 1,
            .mask = 0xFFFFFFFF,
            .alphaToCoverageEnabled = if (pp.alpha_to_coverage_enabled) 1 else 0,
        },
        .fragment = &build.frag_state,
    };
}

fn colorTargetsDeclared(p: [*c]const abi_render_gpu.c.ke_gpu_render_pipeline_desc) bool {
    if (p.*.fragment_module == abi_render_gpu.c.KE_GPU_INVALID_HANDLE) return true;
    const count = @min(@max(p.*.color_target_count, 1), 8);
    for (p.*.color_target_formats[0..count]) |f| {
        if (toWgpuTextureFormat(f) == wgpu.WGPUTextureFormat_Undefined) return false;
    }
    return true;
}

/// Compiles on the calling thread and never submits to the async system. A fragment target with no
/// mappable format fails as an invalid argument; otherwise it shares the error scope protocol of
/// `createBuffer`.
fn createRenderPipeline(dev: [*c]abi_render_gpu.c.ke_gpu_device, p: [*c]const abi_render_gpu.c.ke_gpu_render_pipeline_desc, out: ?*abi_render.c.ke_gpu_pipeline) callconv(.c) abi_result.c.ke_result {
    const o = out orelse return R.code(error.InvalidArgument);
    o.* = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    if (!colorTargetsDeclared(p)) {
        log.warn("render pipeline rejected: a color target has no format", .{});
        return R.code(error.InvalidArgument);
    }
    var build: RenderPipelineDescBuild = undefined;
    buildRenderPipelineDescriptor(dev, p, &build);
    defer if (build.pipeline_layout != null) wgpu.wgpuPipelineLayoutRelease(build.pipeline_layout);
    const device = state(dev).device;
    pushScope(device);
    const pipeline = wgpu.wgpuDeviceCreateRenderPipeline(device, &build.desc);
    if (scopeFailed(device, pipeline != null, "render pipeline")) {
        if (pipeline != null) wgpu.wgpuRenderPipelineRelease(pipeline);
        return R.code(error.General);
    }
    o.* = @intFromPtr(pipeline);
    return R.ok;
}

/// Copies the text into `gpa`, null-terminated. Null input and a failed copy both yield null; the
/// failed copy sets no error.
fn ownedText(text: [*c]const u8) ?[:0]u8 {
    if (text == null) return null;
    return gpa.dupeZ(u8, std.mem.span(text)) catch null;
}

/// Created by `createRenderPipelineAsync` and freed by `runAsyncCompileJob` on the worker that runs
/// it. It owns the copied names, takes one reference to each shader module it names, and holds the
/// raw `device` without a reference of its own.
const AsyncCompileJob = struct {
    label: ?[:0]u8,
    vertex_entry: ?[:0]u8,
    fragment_entry: ?[:0]u8,
    device: wgpu.WGPUDevice,
    build: RenderPipelineDescBuild,
    on_ready: *const fn (abi_result.c.ke_result, abi_render.c.ke_gpu_pipeline, ?*anyopaque) callconv(.c) void,
    user: ?*anyopaque,
};

extern "kernel32" fn Sleep(dwMilliseconds: c_ulong) callconv(.winapi) void;
extern "c" fn usleep(usec: c_uint) c_int;

/// The delay a job sleeps before compiling: zero unless "KE_PSO_ASYNC_DELAY_MS" parses to a
/// positive number of milliseconds. With "KE_PSO_ASYNC_DELAY_BLEND_ONLY" also set, the delay
/// applies only to a pipeline whose first colour target blends.
fn debugAsyncDelayMs(build: *const RenderPipelineDescBuild) u64 {
    const raw = std.c.getenv("KE_PSO_ASYNC_DELAY_MS") orelse return 0;
    const ms = std.fmt.parseInt(u64, std.mem.span(raw), 10) catch 0;
    if (ms == 0) return 0;
    if (std.c.getenv("KE_PSO_ASYNC_DELAY_BLEND_ONLY") != null) {
        const blend_enabled = build.frag_state.targetCount > 0 and build.color_targets[0].blend != null;
        if (!blend_enabled) return 0;
    }
    return ms;
}

fn debugSleepMs(ms: u64) void {
    if (ms == 0) return;
    if (builtin.target.os.tag == .windows) {
        Sleep(@intCast(ms));
    } else {
        _ = usleep(@intCast(ms * 1000));
    }
}

/// Runs on a task pool worker as the task body. It calls `on_ready` once, then frees the job and
/// its copies.
fn runAsyncCompileJob(data: ?*anyopaque, status: abi_result.c.ke_result, _: ?*abi_async.c.ke_async_ctx, _: ?[*]const abi_result.c.ke_result, _: u32) callconv(.c) abi_result.c.ke_result {
    const job: *AsyncCompileJob = @ptrCast(@alignCast(data.?));
    const on_ready = job.on_ready;
    const user = job.user;
    if (status != R.ok) {
        freeAsyncCompileJob(job);
        on_ready(status, abi_render_gpu.c.KE_GPU_INVALID_HANDLE, user);
        return status;
    }
    debugSleepMs(debugAsyncDelayMs(&job.build));
    const pipeline = wgpu.wgpuDeviceCreateRenderPipeline(job.device, &job.build.desc);
    freeAsyncCompileJob(job);
    reportPipeline(on_ready, pipeline, user);
    return @intCast(abi_result.c.KE_OK);
}

fn reportPipeline(on_ready: *const fn (abi_result.c.ke_result, abi_render.c.ke_gpu_pipeline, ?*anyopaque) callconv(.c) void, pipeline: wgpu.WGPURenderPipeline, user: ?*anyopaque) void {
    if (pipeline == null) {
        log.warn("the device could not compile a render pipeline", .{});
        on_ready(R.code(error.General), abi_render_gpu.c.KE_GPU_INVALID_HANDLE, user);
        return;
    }
    on_ready(R.ok, @intFromPtr(pipeline), user);
}

fn freeAsyncCompileJob(job: *AsyncCompileJob) void {
    if (job.build.pipeline_layout != null) wgpu.wgpuPipelineLayoutRelease(job.build.pipeline_layout);
    if (job.build.desc.vertex.module) |m| wgpu.wgpuShaderModuleRelease(m);
    if (job.build.frag_state.module) |m| wgpu.wgpuShaderModuleRelease(m);
    if (job.label) |l| gpa.free(l);
    if (job.vertex_entry) |e| gpa.free(e);
    if (job.fragment_entry) |e| gpa.free(e);
    gpa.destroy(job);
}

/// Compiles a render pipeline off the caller's thread and reports it through `on_ready`, which
/// receives the pipeline or the invalid handle when it did not compile. With an async system and room
/// in `pending_compiles`, the parameters are copied into an `AsyncCompileJob`, submitted as an
/// operation and listed, and the callback comes later from the worker that compiled; a submission
/// the system refuses calls back at once with the invalid handle. With no
/// async system, with the list full, or when a fragment target has no mappable format, the compile
/// runs inline or fails inline and the callback has fired before this returns. A job that cannot
/// be allocated calls back at once with the invalid handle. A null `on_ready` does nothing.
fn createRenderPipelineAsync(dev: [*c]abi_render_gpu.c.ke_gpu_device, p: [*c]const abi_render_gpu.c.ke_gpu_render_pipeline_desc, on_ready: abi_render_gpu.c.ke_gpu_pipeline_ready_func, user: ?*anyopaque) callconv(.c) void {
    const cb = on_ready orelse return;
    const s = state(dev);
    if (!colorTargetsDeclared(p)) {
        cb(R.code(error.InvalidArgument), abi_render_gpu.c.KE_GPU_INVALID_HANDLE, user);
        return;
    }

    const async = s.async orelse {
        var build: RenderPipelineDescBuild = undefined;
        buildRenderPipelineDescriptor(dev, p, &build);
        defer if (build.pipeline_layout != null) wgpu.wgpuPipelineLayoutRelease(build.pipeline_layout);
        const pipeline = wgpu.wgpuDeviceCreateRenderPipeline(s.device, &build.desc);
        reportPipeline(cb, pipeline, user);
        return;
    };

    reapCompletedCompiles(s);
    if (s.pending_compiles_count >= MAX_PENDING_COMPILES) {
        var build: RenderPipelineDescBuild = undefined;
        buildRenderPipelineDescriptor(dev, p, &build);
        defer if (build.pipeline_layout != null) wgpu.wgpuPipelineLayoutRelease(build.pipeline_layout);
        const pipeline = wgpu.wgpuDeviceCreateRenderPipeline(s.device, &build.desc);
        reportPipeline(cb, pipeline, user);
        return;
    }

    const job = gpa.create(AsyncCompileJob) catch {
        cb(R.code(error.OutOfMemory), abi_render_gpu.c.KE_GPU_INVALID_HANDLE, user);
        return;
    };
    job.device = s.device;
    job.on_ready = cb;
    job.user = user;
    buildRenderPipelineDescriptor(dev, p, &job.build);
    job.label = ownedText(p.*.label);
    job.vertex_entry = ownedText(p.*.vertex_entry);
    job.fragment_entry = ownedText(p.*.fragment_entry);
    job.build.desc.label = labelView(if (job.label) |l| l.ptr else null);
    if (job.vertex_entry) |e| job.build.desc.vertex.entryPoint.data = e.ptr;
    if (job.fragment_entry) |e| job.build.frag_state.entryPoint.data = e.ptr;
    if (job.build.desc.vertex.module) |m| wgpu.wgpuShaderModuleAddRef(m);
    if (job.build.frag_state.module) |m| wgpu.wgpuShaderModuleAddRef(m);
    var completion: ?*abi_completion.c.ke_completion = null;
    R.check(async.submit.?(async, "gpu.compile_render_pipeline", runAsyncCompileJob, job, null, 0, &completion)) catch |err| {
        log.warn("compiling a render pipeline was refused by the async system: {t}", .{err});
        freeAsyncCompileJob(job);
        cb(R.code(err), abi_render_gpu.c.KE_GPU_INVALID_HANDLE, user);
        return;
    };
    s.pending_compiles[s.pending_compiles_count] = completion;
    s.pending_compiles_count += 1;
}

/// Waits for every compile still listed in `pending_compiles`, so every callback has run when it
/// returns, and then releases them and empties the list. Called on the thread that created the
/// async system.
fn flushPipelineCompiles(dev: [*c]abi_render_gpu.c.ke_gpu_device) callconv(.c) void {
    const s = state(dev);
    var i: u32 = 0;
    while (i < s.pending_compiles_count) : (i += 1) {
        const completion = s.pending_compiles[i].?;
        _ = completion.wait.?(completion);
        completion.release.?(completion);
    }
    s.pending_compiles_count = 0;
}

/// Compiles on the calling thread. The pipeline is released with `destroyComputePipeline`. Shares
/// the error scope protocol of `createBuffer`.
fn createComputePipeline(dev: [*c]abi_render_gpu.c.ke_gpu_device, p: [*c]const abi_render_gpu.c.ke_gpu_compute_pipeline_desc, out: ?*abi_render.c.ke_gpu_pipeline) callconv(.c) abi_result.c.ke_result {
    const o = out orelse return R.code(error.InvalidArgument);
    o.* = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    const pp = @as(*const abi_render_gpu.c.ke_gpu_compute_pipeline_desc, @ptrCast(p));

    var pipeline_layout: wgpu.WGPUPipelineLayout = null;
    if (pp.bind_group_layout_count > 0) {
        var bgl_handles: [4]wgpu.WGPUBindGroupLayout = undefined;
        const bgl_count = @min(pp.bind_group_layout_count, bgl_handles.len);
        for (0..bgl_count) |i| bgl_handles[i] = @ptrFromInt(pp.bind_group_layouts[i]);
        const layout_desc = wgpu.WGPUPipelineLayoutDescriptor{
            .nextInChain = null,
            .label = labelView(pp.label),
            .bindGroupLayoutCount = bgl_count,
            .bindGroupLayouts = &bgl_handles,
        };
        pipeline_layout = wgpu.wgpuDeviceCreatePipelineLayout(state(dev).device, &layout_desc);
    }
    defer if (pipeline_layout != null) wgpu.wgpuPipelineLayoutRelease(pipeline_layout);

    const desc = wgpu.WGPUComputePipelineDescriptor{
        .nextInChain = null,
        .label = labelView(pp.label),
        .layout = pipeline_layout,
        .compute = .{
            .nextInChain = null,
            .module = @ptrFromInt(pp.compute_module),
            .entryPoint = .{ .data = if (pp.compute_entry != null) pp.compute_entry else "main", .length = wgpu.WGPU_STRLEN },
            .constantCount = 0,
            .constants = null,
        },
    };
    const device = state(dev).device;
    pushScope(device);
    const pipeline = wgpu.wgpuDeviceCreateComputePipeline(device, &desc);
    if (scopeFailed(device, pipeline != null, "compute pipeline")) {
        if (pipeline != null) wgpu.wgpuComputePipelineRelease(pipeline);
        return R.code(error.General);
    }
    o.* = @intFromPtr(pipeline);
    return R.ok;
}

/// Maps each binding type to a wgpu layout entry; entries beyond the local capacity are
/// dropped with no error. A storage texture is fixed to write-only RGBA8 2D. Shares the error
/// scope protocol of `createBuffer`.
fn createBindGroupLayout(dev: [*c]abi_render_gpu.c.ke_gpu_device, p: [*c]const abi_render_gpu.c.ke_gpu_bind_group_layout_desc, out: ?*abi_render.c.ke_gpu_bind_group_layout) callconv(.c) abi_result.c.ke_result {
    const o = out orelse return R.code(error.InvalidArgument);
    o.* = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    const pp = @as(*const abi_render_gpu.c.ke_gpu_bind_group_layout_desc, @ptrCast(p));
    const n = @min(pp.entry_count, 32);
    var entries: [32]wgpu.WGPUBindGroupLayoutEntry = undefined;
    for (0..n) |i| {
        const src = @as(*const abi_render_gpu.c.ke_gpu_bind_group_layout_entry, @ptrCast(&pp.entries.?[i]));
        entries[i] = std.mem.zeroes(wgpu.WGPUBindGroupLayoutEntry);
        entries[i].binding = src.binding;
        entries[i].visibility = mapShaderStage(src.visibility);
        switch (src.type) {
            abi_render_gpu.c.KE_GPU_BINDING_TYPE_BUFFER => {
                entries[i].buffer.type = wgpu.WGPUBufferBindingType_Uniform;
                entries[i].buffer.hasDynamicOffset = if (src.has_dynamic_offset) 1 else 0;
                entries[i].buffer.minBindingSize = 0;
            },
            abi_render_gpu.c.KE_GPU_BINDING_TYPE_STORAGE_BUFFER => {
                entries[i].buffer.type = wgpu.WGPUBufferBindingType_Storage;
                entries[i].buffer.hasDynamicOffset = if (src.has_dynamic_offset) 1 else 0;
                entries[i].buffer.minBindingSize = 0;
            },
            abi_render_gpu.c.KE_GPU_BINDING_TYPE_READONLY_STORAGE_BUFFER => {
                entries[i].buffer.type = wgpu.WGPUBufferBindingType_ReadOnlyStorage;
                entries[i].buffer.hasDynamicOffset = if (src.has_dynamic_offset) 1 else 0;
                entries[i].buffer.minBindingSize = 0;
            },
            abi_render_gpu.c.KE_GPU_BINDING_TYPE_SAMPLER => {
                entries[i].sampler.type = wgpu.WGPUSamplerBindingType_Filtering;
            },
            abi_render_gpu.c.KE_GPU_BINDING_TYPE_TEXTURE => {
                entries[i].texture.sampleType = wgpu.WGPUTextureSampleType_Float;
                entries[i].texture.viewDimension = if (src.view_dimension == abi_render_gpu.c.KE_GPU_TEXTURE_DIM_CUBE)
                    wgpu.WGPUTextureViewDimension_Cube
                else
                    wgpu.WGPUTextureViewDimension_2D;
                entries[i].texture.multisampled = 0;
            },
            abi_render_gpu.c.KE_GPU_BINDING_TYPE_DEPTH_TEXTURE => {
                entries[i].texture.sampleType = wgpu.WGPUTextureSampleType_UnfilterableFloat;
                entries[i].texture.viewDimension = wgpu.WGPUTextureViewDimension_2D;
                entries[i].texture.multisampled = 0;
            },
            abi_render_gpu.c.KE_GPU_BINDING_TYPE_STORAGE_TEXTURE => {
                entries[i].storageTexture.access = wgpu.WGPUStorageTextureAccess_WriteOnly;
                entries[i].storageTexture.format = wgpu.WGPUTextureFormat_RGBA8Unorm;
                entries[i].storageTexture.viewDimension = wgpu.WGPUTextureViewDimension_2D;
            },
            else => {},
        }
    }
    const desc = wgpu.WGPUBindGroupLayoutDescriptor{
        .nextInChain = null,
        .label = labelView(pp.label),
        .entryCount = n,
        .entries = if (n > 0) &entries else null,
    };
    const device = state(dev).device;
    pushScope(device);
    const layout = wgpu.wgpuDeviceCreateBindGroupLayout(device, &desc);
    if (scopeFailed(device, layout != null, "bind group layout")) {
        if (layout != null) wgpu.wgpuBindGroupLayoutRelease(layout);
        return R.code(error.General);
    }
    o.* = @intFromPtr(layout);
    return R.ok;
}

/// Shares the error scope protocol of `createBuffer`: a validation error captured while the group
/// is made releases it and fails as general, logging the message.
/// Entries beyond the capacity of the local entry array are dropped with no error.
fn createBindGroup(dev: [*c]abi_render_gpu.c.ke_gpu_device, p: [*c]const abi_render_gpu.c.ke_gpu_bind_group_desc, out: ?*abi_render.c.ke_gpu_bind_group) callconv(.c) abi_result.c.ke_result {
    const o = out orelse return R.code(error.InvalidArgument);
    o.* = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    const pp = @as(*const abi_render_gpu.c.ke_gpu_bind_group_desc, @ptrCast(p));
    const n = @min(pp.entry_count, 32);
    var entries: [32]wgpu.WGPUBindGroupEntry = undefined;
    for (0..n) |i| {
        const src = @as(*const abi_render_gpu.c.ke_gpu_bind_group_entry, @ptrCast(&pp.entries.?[i]));
        entries[i] = std.mem.zeroes(wgpu.WGPUBindGroupEntry);
        entries[i].binding = src.binding;
        switch (src.type) {
            abi_render_gpu.c.KE_GPU_BINDING_TYPE_BUFFER, abi_render_gpu.c.KE_GPU_BINDING_TYPE_STORAGE_BUFFER, abi_render_gpu.c.KE_GPU_BINDING_TYPE_READONLY_STORAGE_BUFFER => {
                entries[i].buffer = @ptrFromInt(src.buffer);
                entries[i].offset = src.buffer_offset;
                entries[i].size = src.buffer_size;
            },
            abi_render_gpu.c.KE_GPU_BINDING_TYPE_SAMPLER => {
                entries[i].sampler = @ptrFromInt(src.sampler);
            },
            abi_render_gpu.c.KE_GPU_BINDING_TYPE_TEXTURE, abi_render_gpu.c.KE_GPU_BINDING_TYPE_DEPTH_TEXTURE, abi_render_gpu.c.KE_GPU_BINDING_TYPE_STORAGE_TEXTURE => {
                entries[i].textureView = @ptrFromInt(src.texture_view);
            },
            else => {},
        }
    }
    const desc = wgpu.WGPUBindGroupDescriptor{
        .nextInChain = null,
        .label = labelView(pp.label),
        .layout = @ptrFromInt(pp.layout),
        .entryCount = n,
        .entries = if (n > 0) &entries else null,
    };
    const s = state(dev);

    pushScope(s.device);
    const bg: wgpu.WGPUBindGroup = wgpu.wgpuDeviceCreateBindGroup(s.device, &desc);
    if (scopeFailed(s.device, bg != null, "bind group")) {
        if (bg != null) wgpu.wgpuBindGroupRelease(bg);
        return R.code(error.General);
    }
    o.* = @intFromPtr(bg);
    return R.ok;
}

/// Destroys the buffer's GPU memory and drops the handle's reference.
fn destroyBuffer(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_buffer) callconv(.c) void {
    wgpu.wgpuBufferDestroy(@ptrFromInt(h));
    wgpu.wgpuBufferRelease(@ptrFromInt(h));
}
/// Destroys the texture's GPU memory and drops the handle's reference.
fn destroyTexture(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_texture) callconv(.c) void {
    wgpu.wgpuTextureDestroy(@ptrFromInt(h));
    wgpu.wgpuTextureRelease(@ptrFromInt(h));
}
/// Drops the handle's reference to the view.
fn destroyTextureView(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_texture_view) callconv(.c) void {
    wgpu.wgpuTextureViewRelease(@ptrFromInt(h));
}
/// Drops the handle's reference to the sampler.
fn destroySampler(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_sampler) callconv(.c) void {
    wgpu.wgpuSamplerRelease(@ptrFromInt(h));
}
/// Drops the handle's reference to the shader module.
fn destroyShaderModule(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_shader_module) callconv(.c) void {
    wgpu.wgpuShaderModuleRelease(@ptrFromInt(h));
}
/// Drops the reference to a render pipeline; a compute pipeline needs `destroyComputePipeline`.
fn destroyPipeline(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_pipeline) callconv(.c) void {
    wgpu.wgpuRenderPipelineRelease(@ptrFromInt(h));
}
/// Drops the reference to a compute pipeline.
fn destroyComputePipeline(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_pipeline) callconv(.c) void {
    wgpu.wgpuComputePipelineRelease(@ptrFromInt(h));
}
/// Drops the handle's reference to the layout.
fn destroyBindGroupLayout(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_bind_group_layout) callconv(.c) void {
    wgpu.wgpuBindGroupLayoutRelease(@ptrFromInt(h));
}
/// Drops the handle's reference to the bind group.
fn destroyBindGroup(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_bind_group) callconv(.c) void {
    wgpu.wgpuBindGroupRelease(@ptrFromInt(h));
}

/// Records the command on the raw render pass.
fn rpSetPipeline(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass, pipe: abi_render.c.ke_gpu_pipeline) callconv(.c) void {
    wgpu.wgpuRenderPassEncoderSetPipeline(@ptrCast(rp.*.handle), @ptrFromInt(pipe));
}
/// Records the command on the raw render pass; the offsets are read during the call.
fn rpSetBindGroup(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass, group_index: u32, bg: abi_render.c.ke_gpu_bind_group, dynamic_offsets: [*c]const u32, dyn_count: u32) callconv(.c) void {
    wgpu.wgpuRenderPassEncoderSetBindGroup(@ptrCast(rp.*.handle), group_index, @ptrFromInt(bg), dyn_count, dynamic_offsets);
}
/// Records the command on the raw render pass, binding the buffer from the offset to its end.
fn rpSetVertexBuffer(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass, slot: u32, b: abi_render.c.ke_gpu_buffer, offset: usize) callconv(.c) void {
    wgpu.wgpuRenderPassEncoderSetVertexBuffer(@ptrCast(rp.*.handle), slot, @ptrFromInt(b), offset, wgpu.WGPU_WHOLE_SIZE);
}
/// Records the command on the raw render pass, binding the buffer from the offset to its end.
fn rpSetIndexBuffer(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass, b: abi_render.c.ke_gpu_buffer, fmt: abi_render_gpu.c.ke_gpu_index_format, offset: usize) callconv(.c) void {
    const wfmt: wgpu.WGPUIndexFormat = switch (fmt) {
        abi_render_gpu.c.KE_GPU_INDEX_FORMAT_UINT16 => wgpu.WGPUIndexFormat_Uint16,
        abi_render_gpu.c.KE_GPU_INDEX_FORMAT_UINT32 => wgpu.WGPUIndexFormat_Uint32,
        else => wgpu.WGPUIndexFormat_Undefined,
    };
    wgpu.wgpuRenderPassEncoderSetIndexBuffer(@ptrCast(rp.*.handle), @ptrFromInt(b), wfmt, offset, wgpu.WGPU_WHOLE_SIZE);
}
/// Records the command on the raw render pass.
fn rpSetViewport(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass, x: f32, y: f32, w: f32, h: f32, min_d: f32, max_d: f32) callconv(.c) void {
    wgpu.wgpuRenderPassEncoderSetViewport(@ptrCast(rp.*.handle), x, y, w, h, min_d, max_d);
}
/// Records the command on the raw render pass.
fn rpSetScissor(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass, x: i32, y: i32, w: u32, h: u32) callconv(.c) void {
    wgpu.wgpuRenderPassEncoderSetScissorRect(@ptrCast(rp.*.handle), @intCast(x), @intCast(y), w, h);
}
/// Records the command on the raw render pass.
fn rpDraw(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass, vert_count: u32, inst_count: u32, first_vert: u32, first_inst: u32) callconv(.c) void {
    wgpu.wgpuRenderPassEncoderDraw(@ptrCast(rp.*.handle), vert_count, inst_count, first_vert, first_inst);
}
/// Records the command on the raw render pass.
fn rpDrawIndexed(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass, idx_count: u32, inst_count: u32, first_idx: u32, base_vert: i32, first_inst: u32) callconv(.c) void {
    wgpu.wgpuRenderPassEncoderDrawIndexed(@ptrCast(rp.*.handle), idx_count, inst_count, first_idx, base_vert, first_inst);
}
/// Records the command on the raw render pass.
fn rpDrawIndirect(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass, indirect_buf: abi_render.c.ke_gpu_buffer, offset: usize) callconv(.c) void {
    wgpu.wgpuRenderPassEncoderDrawIndirect(@ptrCast(rp.*.handle), @ptrFromInt(indirect_buf), offset);
}
/// Ends the raw pass, releases it and frees the wrapper `encBeginRenderPass` allocated, so the
/// wrapper must not be used afterwards.
fn rpEnd(rp: [*c]abi_render_gpu.c.ke_gpu_render_pass) callconv(.c) void {
    wgpu.wgpuRenderPassEncoderEnd(@ptrCast(rp.*.handle));
    wgpu.wgpuRenderPassEncoderRelease(@ptrCast(rp.*.handle));
    gpa.destroy(@as(*abi_render_gpu.c.ke_gpu_render_pass, @ptrCast(rp)));
}

/// Records the command on the raw compute pass.
fn cpSetPipeline(cp: [*c]abi_render_gpu.c.ke_gpu_compute_pass, pipe: abi_render.c.ke_gpu_pipeline) callconv(.c) void {
    wgpu.wgpuComputePassEncoderSetPipeline(@ptrCast(cp.*.handle), @ptrFromInt(pipe));
}
/// Records the command on the raw compute pass; the offsets are read during the call.
fn cpSetBindGroup(cp: [*c]abi_render_gpu.c.ke_gpu_compute_pass, group_index: u32, bg: abi_render.c.ke_gpu_bind_group, dynamic_offsets: [*c]const u32, dyn_count: u32) callconv(.c) void {
    wgpu.wgpuComputePassEncoderSetBindGroup(@ptrCast(cp.*.handle), group_index, @ptrFromInt(bg), dyn_count, dynamic_offsets);
}
/// Records the command on the raw compute pass.
fn cpDispatch(cp: [*c]abi_render_gpu.c.ke_gpu_compute_pass, x: u32, y: u32, z: u32) callconv(.c) void {
    wgpu.wgpuComputePassEncoderDispatchWorkgroups(@ptrCast(cp.*.handle), x, y, z);
}
/// Records the command on the raw compute pass.
fn cpDispatchIndirect(cp: [*c]abi_render_gpu.c.ke_gpu_compute_pass, indirect_buf: abi_render.c.ke_gpu_buffer, offset: usize) callconv(.c) void {
    wgpu.wgpuComputePassEncoderDispatchWorkgroupsIndirect(@ptrCast(cp.*.handle), @ptrFromInt(indirect_buf), offset);
}
/// Ends the raw pass, releases it and frees the wrapper `encBeginComputePass` allocated, so the
/// wrapper must not be used afterwards.
fn cpEnd(cp: [*c]abi_render_gpu.c.ke_gpu_compute_pass) callconv(.c) void {
    wgpu.wgpuComputePassEncoderEnd(@ptrCast(cp.*.handle));
    wgpu.wgpuComputePassEncoderRelease(@ptrCast(cp.*.handle));
    gpa.destroy(@as(*abi_render_gpu.c.ke_gpu_compute_pass, @ptrCast(cp)));
}

/// The `destroy` of the handle `encFinish` returns: releases the raw command buffer and frees its
/// wrapper, whether or not it was submitted.
fn cmdBufDestroy(cmd: [*c]abi_render_gpu.c.ke_gpu_command_buffer) callconv(.c) void {
    wgpu.wgpuCommandBufferRelease(@ptrCast(cmd.*.handle));
    gpa.destroy(@as(*abi_render_gpu.c.ke_gpu_command_buffer, @ptrCast(cmd)));
}

/// Copies the attachments into local arrays, so the caller's params need not outlive the call.
/// Failure is reported as a null pointer with no error set.
fn encBeginRenderPass(enc: [*c]abi_render_gpu.c.ke_gpu_command_encoder, p: [*c]const abi_render_gpu.c.ke_gpu_render_pass_desc) callconv(.c) [*c]abi_render_gpu.c.ke_gpu_render_pass {
    const pp = @as(*const abi_render_gpu.c.ke_gpu_render_pass_desc, @ptrCast(p));

    var color_attachments: [8]wgpu.WGPURenderPassColorAttachment = undefined;
    const color_count = @min(pp.color_attachment_count, color_attachments.len);
    for (0..color_count) |i| {
        const ca = @as(*const abi_render_gpu.c.ke_gpu_color_attachment, @ptrCast(&pp.color_attachments.?[i]));
        color_attachments[i] = .{
            .nextInChain = null,
            .view = @ptrFromInt(ca.view),
            .depthSlice = wgpu.WGPU_DEPTH_SLICE_UNDEFINED,
            .resolveTarget = null,
            .loadOp = toWgpuLoadOp(ca.load_op),
            .storeOp = toWgpuStoreOp(ca.store_op),
            .clearValue = .{ .r = ca.clear_value.color[0], .g = ca.clear_value.color[1], .b = ca.clear_value.color[2], .a = ca.clear_value.color[3] },
        };
    }

    var ds_attach: wgpu.WGPURenderPassDepthStencilAttachment = undefined;
    const has_ds = pp.depth_stencil_attachment != null;
    if (has_ds) {
        const dsa = @as(*const abi_render_gpu.c.ke_gpu_depth_stencil_attachment, @ptrCast(pp.depth_stencil_attachment));
        const depth_ro = dsa.depth_read_only;
        ds_attach = .{
            .view = @ptrFromInt(dsa.view),
            .depthLoadOp = if (depth_ro) wgpu.WGPULoadOp_Undefined else toWgpuLoadOp(dsa.depth_load_op),
            .depthStoreOp = if (depth_ro) wgpu.WGPUStoreOp_Undefined else toWgpuStoreOp(dsa.depth_store_op),
            .depthClearValue = dsa.clear_depth,
            .depthReadOnly = if (depth_ro) 1 else 0,
            .stencilLoadOp = wgpu.WGPULoadOp_Undefined,
            .stencilStoreOp = if (dsa.stencil_read_only) wgpu.WGPUStoreOp_Undefined else toWgpuStoreOp(dsa.stencil_store_op),
            .stencilClearValue = dsa.clear_stencil,
            .stencilReadOnly = if (dsa.stencil_read_only) 1 else 0,
        };
    }

    const rp_desc = wgpu.WGPURenderPassDescriptor{
        .nextInChain = null,
        .label = labelView(pp.label),
        .colorAttachmentCount = color_count,
        .colorAttachments = if (color_count > 0) &color_attachments else null,
        .depthStencilAttachment = if (has_ds) &ds_attach else null,
        .occlusionQuerySet = null,
        .timestampWrites = null,
    };

    const raw = wgpu.wgpuCommandEncoderBeginRenderPass(@ptrCast(enc.*.handle), &rp_desc) orelse return null;
    const rp = gpa.create(abi_render_gpu.c.ke_gpu_render_pass) catch return null;
    rp.* = .{
        .handle = raw,
        .set_pipeline = rpSetPipeline,
        .set_bind_group = rpSetBindGroup,
        .set_vertex_buffer = rpSetVertexBuffer,
        .set_index_buffer = rpSetIndexBuffer,
        .set_viewport = rpSetViewport,
        .set_scissor = rpSetScissor,
        .draw = rpDraw,
        .draw_indexed = rpDrawIndexed,
        .draw_indirect = rpDrawIndirect,
        .end = rpEnd,
        .push_debug_group = rpPushDebugGroup,
        .pop_debug_group = rpPopDebugGroup,
        .insert_debug_marker = rpInsertDebugMarker,
    };
    return rp;
}

/// Wraps a raw compute pass in a wrapper from `gpa` that `cpEnd` frees. A failed pass or wrapper
/// allocation is reported as a null pointer with no error set.
fn encBeginComputePass(enc: [*c]abi_render_gpu.c.ke_gpu_command_encoder, label: [*c]const u8) callconv(.c) [*c]abi_render_gpu.c.ke_gpu_compute_pass {
    const desc = wgpu.WGPUComputePassDescriptor{ .nextInChain = null, .label = labelView(label), .timestampWrites = null };
    const raw = wgpu.wgpuCommandEncoderBeginComputePass(@ptrCast(enc.*.handle), &desc) orelse return null;
    const cp = gpa.create(abi_render_gpu.c.ke_gpu_compute_pass) catch return null;
    cp.* = .{
        .handle = raw,
        .set_pipeline = cpSetPipeline,
        .set_bind_group = cpSetBindGroup,
        .dispatch = cpDispatch,
        .dispatch_indirect = cpDispatchIndirect,
        .end = cpEnd,
        .push_debug_group = cpPushDebugGroup,
        .pop_debug_group = cpPopDebugGroup,
        .insert_debug_marker = cpInsertDebugMarker,
    };
    return cp;
}

/// Records the copy on the raw encoder; wgpu validates the ranges.
fn encCopyBufferToBuffer(enc: [*c]abi_render_gpu.c.ke_gpu_command_encoder, src: abi_render.c.ke_gpu_buffer, src_off: usize, dst: abi_render.c.ke_gpu_buffer, dst_off: usize, size: usize) callconv(.c) void {
    wgpu.wgpuCommandEncoderCopyBufferToBuffer(@ptrCast(enc.*.handle), @ptrFromInt(src), src_off, @ptrFromInt(dst), dst_off, size);
}

fn rowPitchValid(bytes_per_row: u32) bool {
    if (bytes_per_row % copy_row_alignment == 0) return true;
    log.warn("bytes_per_row {d} is not a multiple of the copy row alignment {d}", .{ bytes_per_row, copy_row_alignment });
    return false;
}

/// Refuses a row pitch that is not a multiple of `copy_row_alignment`: it fails as an invalid
/// argument and records nothing.
fn encCopyBufferToTexture(enc: [*c]abi_render_gpu.c.ke_gpu_command_encoder, src: abi_render.c.ke_gpu_buffer, src_off: usize, bytes_per_row: u32, dst: abi_render.c.ke_gpu_texture, x: u32, y: u32, z: u32, width: u32, height: u32) callconv(.c) abi_result.c.ke_result {
    if (!rowPitchValid(bytes_per_row)) return R.code(error.InvalidArgument);
    const src_info = wgpu.WGPUTexelCopyBufferInfo{
        .layout = .{ .offset = src_off, .bytesPerRow = bytes_per_row, .rowsPerImage = height },
        .buffer = @ptrFromInt(src),
    };
    const dst_info = wgpu.WGPUTexelCopyTextureInfo{
        .texture = @ptrFromInt(dst),
        .mipLevel = 0,
        .origin = .{ .x = x, .y = y, .z = z },
        .aspect = wgpu.WGPUTextureAspect_All,
    };
    const extent = wgpu.WGPUExtent3D{ .width = width, .height = height, .depthOrArrayLayers = 1 };
    wgpu.wgpuCommandEncoderCopyBufferToTexture(@ptrCast(enc.*.handle), &src_info, &dst_info, &extent);
    return R.ok;
}

/// Refuses a row pitch that is not a multiple of `copy_row_alignment`, as `encCopyBufferToTexture`
/// does.
fn encCopyTextureToBuffer(enc: [*c]abi_render_gpu.c.ke_gpu_command_encoder, src: abi_render.c.ke_gpu_texture, x: u32, y: u32, z: u32, dst: abi_render.c.ke_gpu_buffer, dst_off: usize, bytes_per_row: u32, width: u32, height: u32) callconv(.c) abi_result.c.ke_result {
    if (!rowPitchValid(bytes_per_row)) return R.code(error.InvalidArgument);
    const src_info = wgpu.WGPUTexelCopyTextureInfo{
        .texture = @ptrFromInt(src),
        .mipLevel = 0,
        .origin = .{ .x = x, .y = y, .z = z },
        .aspect = wgpu.WGPUTextureAspect_All,
    };
    const dst_info = wgpu.WGPUTexelCopyBufferInfo{
        .layout = .{ .offset = dst_off, .bytesPerRow = bytes_per_row, .rowsPerImage = height },
        .buffer = @ptrFromInt(dst),
    };
    const extent = wgpu.WGPUExtent3D{ .width = width, .height = height, .depthOrArrayLayers = 1 };
    wgpu.wgpuCommandEncoderCopyTextureToBuffer(@ptrCast(enc.*.handle), &src_info, &dst_info, &extent);
    return R.ok;
}

/// Not checked against `copy_row_alignment` and reports no error. The copy always starts at the
/// origin of both textures and covers mip level zero.
fn encCopyTextureToTexture(enc: [*c]abi_render_gpu.c.ke_gpu_command_encoder, src: abi_render.c.ke_gpu_texture, dst: abi_render.c.ke_gpu_texture, width: u32, height: u32) callconv(.c) void {
    const src_info = wgpu.WGPUTexelCopyTextureInfo{
        .texture = @ptrFromInt(src),
        .mipLevel = 0,
        .origin = .{ .x = 0, .y = 0, .z = 0 },
        .aspect = wgpu.WGPUTextureAspect_All,
    };
    const dst_info = wgpu.WGPUTexelCopyTextureInfo{
        .texture = @ptrFromInt(dst),
        .mipLevel = 0,
        .origin = .{ .x = 0, .y = 0, .z = 0 },
        .aspect = wgpu.WGPUTextureAspect_All,
    };
    const extent = wgpu.WGPUExtent3D{ .width = width, .height = height, .depthOrArrayLayers = 1 };
    wgpu.wgpuCommandEncoderCopyTextureToTexture(@ptrCast(enc.*.handle), &src_info, &dst_info, &extent);
}

/// Finishes the raw encoder into a command buffer wrapper that `cmdBufDestroy` frees. A finish
/// wgpu refuses fails as general and a wrapper that cannot be allocated as out of memory, each
/// leaving the handle zeroed.
fn encFinish(enc: [*c]abi_render_gpu.c.ke_gpu_command_encoder, out_buffer: ?*abi_render_gpu.c.ke_gpu_command_buffer_handle) callconv(.c) abi_result.c.ke_result {
    const out = out_buffer orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    const desc = wgpu.WGPUCommandBufferDescriptor{ .nextInChain = null, .label = .{ .data = null, .length = 0 } };
    const raw = wgpu.wgpuCommandEncoderFinish(@ptrCast(enc.*.handle), &desc) orelse {
        log.warn("finishing an encoder failed: wgpu returned no command buffer", .{});
        return R.code(error.General);
    };
    const cmd = gpa.create(abi_render_gpu.c.ke_gpu_command_buffer) catch {
        wgpu.wgpuCommandBufferRelease(raw);
        return R.code(error.OutOfMemory);
    };
    cmd.* = .{ .handle = raw };
    out.* = .{ .ref = cmd, .destroy = cmdBufDestroy };
    return R.ok;
}

/// The `destroy` of the handle `createCommandEncoder` returns: releases the raw encoder and frees
/// its wrapper.
fn encDestroy(enc: [*c]abi_render_gpu.c.ke_gpu_command_encoder) callconv(.c) void {
    wgpu.wgpuCommandEncoderRelease(@ptrCast(enc.*.handle));
    gpa.destroy(@as(*abi_render_gpu.c.ke_gpu_command_encoder, @ptrCast(enc)));
}

/// Wraps a raw wgpu encoder in a wrapper from `gpa` that `encDestroy` frees. `p` may be null. An
/// encoder wgpu refuses fails as general and a wrapper that cannot be allocated as out of memory,
/// each leaving the handle zeroed.
fn createCommandEncoder(dev: [*c]abi_render_gpu.c.ke_gpu_device, label: [*c]const u8, out_encoder: ?*abi_render_gpu.c.ke_gpu_command_encoder_handle) callconv(.c) abi_result.c.ke_result {
    const out = out_encoder orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    const desc = wgpu.WGPUCommandEncoderDescriptor{ .nextInChain = null, .label = labelView(label) };
    const raw = wgpu.wgpuDeviceCreateCommandEncoder(state(dev).device, &desc) orelse {
        log.warn("creating a command encoder failed: wgpu returned no encoder", .{});
        return R.code(error.General);
    };
    const enc = gpa.create(abi_render_gpu.c.ke_gpu_command_encoder) catch {
        wgpu.wgpuCommandEncoderRelease(raw);
        return R.code(error.OutOfMemory);
    };
    enc.* = .{
        .handle = raw,
        .begin_render_pass = encBeginRenderPass,
        .begin_compute_pass = encBeginComputePass,
        .copy_buffer_to_buffer = encCopyBufferToBuffer,
        .copy_buffer_to_texture = encCopyBufferToTexture,
        .copy_texture_to_texture = encCopyTextureToTexture,
        .copy_texture_to_buffer = encCopyTextureToBuffer,
        .finish = encFinish,
        .push_debug_group = encPushDebugGroup,
        .pop_debug_group = encPopDebugGroup,
        .insert_debug_marker = encInsertDebugMarker,
    };
    out.* = .{ .ref = enc, .destroy = encDestroy };
    return R.ok;
}

/// Queues a write that wgpu applies before the next submit; the data is copied during the call.
fn writeBuffer(dev: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_buffer, offset: u64, data: ?*const anyopaque, size: usize) callconv(.c) void {
    wgpu.wgpuQueueWriteBuffer(state(dev).queue, @ptrFromInt(h), offset, data, size);
}

/// Returns the mapped range of a buffer created with `mapped_at_creation` or mapped by
/// `mapBufferRead`, or null when it is not mapped. Valid until `unmapBuffer`.
fn mapBuffer(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_buffer, offset: usize, size: usize) callconv(.c) ?*anyopaque {
    const buffer: wgpu.WGPUBuffer = @ptrFromInt(h);
    if (wgpu.wgpuBufferGetMappedRange(buffer, offset, size)) |range| return range;
    return @constCast(wgpu.wgpuBufferGetConstMappedRange(buffer, offset, size));
}

/// Owned by `mapBufferRead` until `mapReadDone` frees it. The wgpu callback receives only this
/// request, so it is where the caller's callback and user pointer are kept.
const MapReadRequest = struct {
    buffer: abi_render.c.ke_gpu_buffer,
    on_ready: *const fn (abi_result.c.ke_result, abi_render.c.ke_gpu_buffer, ?*anyopaque) callconv(.c) void,
    user: ?*anyopaque,
};

/// The wgpu callback of `mapBufferRead`: reports success only for a successful map status to the
/// caller's callback, then frees the request.
fn mapReadDone(status: wgpu.WGPUMapAsyncStatus, _: wgpu.WGPUStringView, userdata1: ?*anyopaque, _: ?*anyopaque) callconv(.c) void {
    const req: *MapReadRequest = @ptrCast(@alignCast(userdata1.?));
    if (status != wgpu.WGPUMapAsyncStatus_Success) log.warn("mapping a buffer for reading failed", .{});
    req.on_ready(if (status == wgpu.WGPUMapAsyncStatus_Success) R.ok else R.code(error.General), req.buffer, req.user);
    gpa.destroy(req);
}

/// The callback runs from device event processing, since the request uses the allow-process-events
/// mode. The one exception is a request that cannot be allocated: the callback then runs at once
/// with false.
fn mapBufferRead(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_buffer, offset: usize, size: usize, on_ready: abi_render_gpu.c.ke_gpu_buffer_mapped_func, user: ?*anyopaque) callconv(.c) void {
    const cb = on_ready orelse return;
    const req = gpa.create(MapReadRequest) catch {
        cb(R.code(error.OutOfMemory), h, user);
        return;
    };
    req.* = .{ .buffer = h, .on_ready = cb, .user = user };
    _ = wgpu.wgpuBufferMapAsync(@ptrFromInt(h), wgpu.WGPUMapMode_Read, offset, size, .{
        .nextInChain = null,
        .mode = wgpu.WGPUCallbackMode_AllowProcessEvents,
        .callback = mapReadDone,
        .userdata1 = req,
        .userdata2 = null,
    });
}
/// Returns the writable mapped range of a buffer, or null when it is not mapped.
fn mapBufferWrite(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_buffer, offset: usize, size: usize) callconv(.c) ?*anyopaque {
    return wgpu.wgpuBufferGetMappedRange(@ptrFromInt(h), offset, size);
}
/// Unmaps the buffer; any pointer returned by `mapBuffer` or `mapBufferWrite` is invalid after.
fn unmapBuffer(_: [*c]abi_render_gpu.c.ke_gpu_device, h: abi_render.c.ke_gpu_buffer) callconv(.c) void {
    wgpu.wgpuBufferUnmap(@ptrFromInt(h));
}

/// A failed adapter limits query leaves `out` zeroed and sets no error.
fn getCapabilities(dev: [*c]abi_render_gpu.c.ke_gpu_device, out: [*c]abi_render_gpu.c.ke_gpu_capabilities) callconv(.c) void {
    const p = @as(*abi_render_gpu.c.ke_gpu_capabilities, @ptrCast(out));
    p.* = std.mem.zeroes(abi_render_gpu.c.ke_gpu_capabilities);

    var limits: wgpu.WGPULimits = std.mem.zeroes(wgpu.WGPULimits);
    const status = wgpu.wgpuAdapterGetLimits(state(dev).adapter, &limits);
    if (status != wgpu.WGPUStatus_Success) return;

    p.max_texture_dimension_2d = limits.maxTextureDimension2D;
    p.max_texture_array_layers = limits.maxTextureArrayLayers;
    p.max_bind_groups = limits.maxBindGroups;
    p.max_vertex_attributes = limits.maxVertexAttributes;
    p.max_vertex_buffers = limits.maxVertexBuffers;
    p.max_uniform_buffer_size = @truncate(limits.maxUniformBufferBindingSize);
    p.max_storage_buffer_size = @truncate(limits.maxStorageBufferBindingSize);
    p.max_compute_workgroup_size_x = limits.maxComputeWorkgroupSizeX;
    p.max_compute_workgroup_size_y = limits.maxComputeWorkgroupSizeY;
    p.max_compute_workgroup_size_z = limits.maxComputeWorkgroupSizeZ;
    p.copy_bytes_per_row_alignment = copy_row_alignment;
}

var test_device_settings = settings_schema.Fixed.init(&.{.{ .key = "enable_validation", .value = .{ .boolean = true } }});
var test_ready: ?*abi_completion.c.ke_completion = null;

/// The device as its part creates it: ke_gpu_device_webgpu_create, whose device is ready once made, so the ready
/// completion is released at once.
fn createDevice(async_in: ?*abi_async.c.ke_async, settings: ?*abi_settings.c.ke_settings, out_device: ?*abi_render_gpu.c.ke_gpu_device_handle) callconv(.c) abi_result.c.ke_result {
    var ready: ?*abi_completion.c.ke_completion = null;
    const made = ke_gpu_device_webgpu_create(async_in, settings, &ready, out_device);
    if (ready) |c| c.release.?(c);
    return made;
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(createDevice, .{ .name = "gpu_device_webgpu", .slots = &.{"async"}, .optional = &.{"async"}, .set_log = @ptrCast(&@import("log").Destination("ke_gpu_device_webgpu").setLogCallback) }),
    part.of(@import("window_target.zig").ke_gpu_render_target_webgpu_window_create, .{ .name = "gpu_render_target_webgpu_window", .slots = &.{ "device", "window" }, .set_log = @ptrCast(&@import("log").Destination("ke_gpu_device_webgpu").setLogCallback) }),
};

/// The library's parts.
export fn ke_gpu_device_webgpu_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

test "the device is ready as soon as the factory returns" {
    var handle: abi_render_gpu.c.ke_gpu_device_handle = undefined;
    var ready: ?*abi_completion.c.ke_completion = null;
    if (ke_gpu_device_webgpu_create(null, &test_device_settings.api, &ready, &handle) != R.ok) return error.SkipZigTest;
    defer handle.destroy.?(handle.ref);
    var result: abi_result.c.ke_result = R.code(error.General);
    try std.testing.expect(ready.?.poll.?(ready, &result));
    try std.testing.expectEqual(R.ok, result);
    ready.?.release.?(ready);
}

test "a sampler's filters and address modes reach wgpu as the modes they name" {
    try std.testing.expectEqual(@as(wgpu.WGPUFilterMode, wgpu.WGPUFilterMode_Linear), toWgpuFilter(abi_render_gpu.c.KE_GPU_FILTER_LINEAR));
    try std.testing.expectEqual(@as(wgpu.WGPUFilterMode, wgpu.WGPUFilterMode_Nearest), toWgpuFilter(abi_render_gpu.c.KE_GPU_FILTER_NEAREST));
    try std.testing.expectEqual(@as(wgpu.WGPUMipmapFilterMode, wgpu.WGPUMipmapFilterMode_Linear), toWgpuMipmapFilter(abi_render_gpu.c.KE_GPU_SAMPLER_MIPMAP_LINEAR));
    try std.testing.expectEqual(@as(wgpu.WGPUAddressMode, wgpu.WGPUAddressMode_Repeat), toWgpuAddressMode(abi_render_gpu.c.KE_GPU_ADDRESS_MODE_REPEAT));
    try std.testing.expectEqual(@as(wgpu.WGPUAddressMode, wgpu.WGPUAddressMode_ClampToEdge), toWgpuAddressMode(abi_render_gpu.c.KE_GPU_ADDRESS_MODE_CLAMP_TO_EDGE));
}

test "creating the device and destroying it, or failing to create it, leaves no block allocated" {
    var handle: abi_render_gpu.c.ke_gpu_device_handle = undefined;
    if (ke_gpu_device_webgpu_create(null, &test_device_settings.api, &test_ready, &handle) == R.ok) handle.destroy.?(handle.ref);
    try heap.expectNoLeaks();
}

const ReadbackProbe = struct {
    fired: bool = false,
    ok: bool = false,
};

fn readbackProbeDone(result: abi_result.c.ke_result, _: abi_render.c.ke_gpu_buffer, user: ?*anyopaque) callconv(.c) void {
    const probe: *ReadbackProbe = @ptrCast(@alignCast(user.?));
    probe.fired = true;
    probe.ok = result == R.ok;
}

test "a texture's pixels are read back through a copy to a buffer and an asynchronous map" {
    var handle: abi_render_gpu.c.ke_gpu_device_handle = undefined;
    if (ke_gpu_device_webgpu_create(null, &test_device_settings.api, &test_ready, &handle) != R.ok) return error.SkipZigTest;
    defer handle.destroy.?(handle.ref);
    const dev = handle.ref;

    const width: u32 = 64;
    const height: u32 = 4;
    const row_bytes: u32 = width * 4;
    var pixels: [row_bytes * height]u8 = undefined;
    for (&pixels, 0..) |*b, i| b.* = @truncate(i *% 7);

    var tex: abi_render.c.ke_gpu_texture = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    try std.testing.expectEqual(R.ok, dev.?.create_texture.?(dev, &abi_render_gpu.c.ke_gpu_texture_desc{
        .width = width,
        .height = height,
        .depth_or_array_layers = 1,
        .format = abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA8_UNORM,
        .dimension = abi_render_gpu.c.KE_GPU_TEXTURE_DIM_2D,
        .usage = abi_render_gpu.c.KE_GPU_TEXTURE_USAGE_COPY_SRC,
        .mip_level_count = 1,
        .sample_count = 1,
        .initial_data = &pixels,
        .initial_data_size = pixels.len,
    }, &tex));
    defer dev.?.destroy_texture.?(dev, tex);

    var buf: abi_render.c.ke_gpu_buffer = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    try std.testing.expectEqual(R.ok, dev.?.create_buffer.?(dev, &abi_render_gpu.c.ke_gpu_buffer_desc{
        .initial_data = null,
        .size = row_bytes * height,
        .usage = abi_render_gpu.c.KE_GPU_BUFFER_USAGE_MAP_READ | abi_render_gpu.c.KE_GPU_BUFFER_USAGE_COPY_DST,
        .mapped_at_creation = false,
    }, &buf));
    defer dev.?.destroy_buffer.?(dev, buf);

    var enc_h: abi_render_gpu.c.ke_gpu_command_encoder_handle = undefined;
    try std.testing.expectEqual(R.ok, dev.?.create_command_encoder.?(dev, null, &enc_h));
    defer enc_h.destroy.?(enc_h.ref);
    const enc = enc_h.ref;

    try std.testing.expectEqual(R.code(error.InvalidArgument), enc.?.copy_texture_to_buffer.?(enc, tex, 0, 0, 0, buf, 0, row_bytes - 1, width, height));

    try std.testing.expectEqual(R.ok, enc.?.copy_texture_to_buffer.?(enc, tex, 0, 0, 0, buf, 0, row_bytes, width, height));
    var cmd: abi_render_gpu.c.ke_gpu_command_buffer_handle = undefined;
    try std.testing.expectEqual(R.ok, enc.?.finish.?(enc, &cmd));
    defer cmd.destroy.?(cmd.ref);
    var cmds = [_]?*abi_render_gpu.c.ke_gpu_command_buffer{cmd.ref};
    const queue = dev.?.get_default_queue.?(dev);
    dev.?.queue_submit.?(dev, queue, &cmds, 1);

    var probe = ReadbackProbe{};
    dev.?.map_buffer_read.?(dev, buf, 0, row_bytes * height, readbackProbeDone, &probe);
    dev.?.queue_wait_idle.?(dev, queue);
    try std.testing.expect(probe.fired);
    try std.testing.expect(probe.ok);

    const mapped: [*]const u8 = @ptrCast(dev.?.map_buffer.?(dev, buf, 0, row_bytes * height).?);
    try std.testing.expectEqualSlices(u8, &pixels, mapped[0..pixels.len]);
    dev.?.unmap_buffer.?(dev, buf);
}

test "a buffer still being mapped when the device is destroyed has its callback called once" {
    var handle: abi_render_gpu.c.ke_gpu_device_handle = undefined;
    if (ke_gpu_device_webgpu_create(null, &test_device_settings.api, &test_ready, &handle) != R.ok) return error.SkipZigTest;
    const dev = handle.ref;
    var buf: abi_render.c.ke_gpu_buffer = abi_render_gpu.c.KE_GPU_INVALID_HANDLE;
    try std.testing.expectEqual(R.ok, dev.?.create_buffer.?(dev, &abi_render_gpu.c.ke_gpu_buffer_desc{
        .initial_data = null,
        .size = 256,
        .usage = abi_render_gpu.c.KE_GPU_BUFFER_USAGE_MAP_READ | abi_render_gpu.c.KE_GPU_BUFFER_USAGE_COPY_DST,
        .mapped_at_creation = false,
    }, &buf));
    var calls: u32 = 0;
    dev.?.map_buffer_read.?(dev, buf, 0, 256, countMapped, &calls);
    dev.?.destroy_buffer.?(dev, buf);
    handle.destroy.?(handle.ref);
    try std.testing.expectEqual(@as(u32, 1), calls);
}

fn countMapped(_: abi_result.c.ke_result, _: abi_render.c.ke_gpu_buffer, user: ?*anyopaque) callconv(.c) void {
    @as(*u32, @ptrCast(@alignCast(user.?))).* += 1;
}

/// An async system that holds the one operation it was given until its completion is waited on, and then
/// runs it, or tells it that it was cancelled.
const HeldAsync = struct {
    api: abi_async.c.ke_async,
    completion: abi_completion.c.ke_completion,
    body: abi_async.c.ke_async_fn = null,
    data: ?*anyopaque = null,
    status: abi_result.c.ke_result = R.ok,
    released: u32 = 0,

    fn init(self: *HeldAsync) void {
        self.* = .{
            .api = .{ .handle = self, .submit = submit, .cancel = cancel, .drain = null },
            .completion = .{ .handle = self, .poll = poll, .wait = wait, .release = release },
        };
    }

    fn submit(a: ?*abi_async.c.ke_async, _: ?[*:0]const u8, body: abi_async.c.ke_async_fn, data: ?*anyopaque, _: ?[*]const ?*abi_completion.c.ke_completion, _: u32, out: ?*?*abi_completion.c.ke_completion) callconv(.c) abi_result.c.ke_result {
        const self: *HeldAsync = @ptrCast(@alignCast(a.?.handle));
        self.body = body;
        self.data = data;
        out.?.* = &self.completion;
        return R.ok;
    }

    fn cancel(a: ?*abi_async.c.ke_async, _: ?*abi_completion.c.ke_completion) callconv(.c) abi_result.c.ke_result {
        const self: *HeldAsync = @ptrCast(@alignCast(a.?.handle));
        self.status = R.code(error.Cancelled);
        return R.ok;
    }

    fn poll(_: ?*abi_completion.c.ke_completion, _: ?*abi_result.c.ke_result) callconv(.c) bool {
        return false;
    }

    fn wait(completion: ?*abi_completion.c.ke_completion) callconv(.c) abi_result.c.ke_result {
        const self: *HeldAsync = @ptrCast(@alignCast(completion.?.handle));
        return self.body.?(self.data, self.status, null, null, 0);
    }

    fn release(completion: ?*abi_completion.c.ke_completion) callconv(.c) void {
        @as(*HeldAsync, @ptrCast(@alignCast(completion.?.handle))).released += 1;
    }
};

const PipelineProbe = struct { calls: u32 = 0, result: abi_result.c.ke_result = R.ok, pipeline: abi_render.c.ke_gpu_pipeline = 1 };

fn recordPipeline(result: abi_result.c.ke_result, pipeline: abi_render.c.ke_gpu_pipeline, user: ?*anyopaque) callconv(.c) void {
    const probe: *PipelineProbe = @ptrCast(@alignCast(user.?));
    probe.* = .{ .calls = probe.calls + 1, .result = result, .pipeline = pipeline };
}

test "a compile still pending when the device is destroyed is cancelled and its callback told once" {
    var held: HeldAsync = undefined;
    held.init();
    var handle: abi_render_gpu.c.ke_gpu_device_handle = undefined;
    if (ke_gpu_device_webgpu_create(&held.api, &test_device_settings.api, &test_ready, &handle) != R.ok) return error.SkipZigTest;
    const dev = handle.ref;
    var desc = std.mem.zeroes(abi_render_gpu.c.ke_gpu_render_pipeline_desc);
    desc.label = "pending";
    desc.color_target_count = 1;
    desc.color_target_formats[0] = abi_render_gpu.c.KE_GPU_TEXTURE_FORMAT_RGBA8_UNORM;
    var probe: PipelineProbe = .{};
    dev.?.create_render_pipeline_async.?(dev, &desc, recordPipeline, &probe);
    try std.testing.expectEqual(@as(u32, 0), probe.calls);
    handle.destroy.?(handle.ref);
    try std.testing.expectEqual(@as(u32, 1), probe.calls);
    try std.testing.expectEqual(R.code(error.Cancelled), probe.result);
    try std.testing.expectEqual(abi_render_gpu.c.KE_GPU_INVALID_HANDLE, probe.pipeline);
    try std.testing.expectEqual(@as(u32, 1), held.released);
}

test "the library's parts name gpu_device_webgpu, gpu_render_target_webgpu_window and their slots" {
    var count: usize = 0;
    const all = ke_gpu_device_webgpu_parts(&count).?;
    try std.testing.expectEqual(@as(usize, 2), count);
    try std.testing.expectEqualStrings("gpu_device_webgpu", std.mem.span(@as([*]const abi_part.c.ke_part, @ptrCast(all))[0].name.?));
    try std.testing.expectEqual(@as(usize, 1), @as([*]const abi_part.c.ke_part, @ptrCast(all))[0].slot_count);
    try std.testing.expectEqualStrings("gpu_render_target_webgpu_window", std.mem.span(@as([*]const abi_part.c.ke_part, @ptrCast(all))[1].name.?));
    try std.testing.expectEqual(@as(usize, 2), @as([*]const abi_part.c.ke_part, @ptrCast(all))[1].slot_count);
}
