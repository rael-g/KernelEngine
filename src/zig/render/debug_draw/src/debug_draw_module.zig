//! The debug draw pass: the `ke_debug_draw` that keeps a buffer of primitives for each worker, and the system
//! "render.debug_draw" that declares, at the overlay stage, the pass drawing them over the frame's output as lines
//! and triangles, then ages them by the time of the frame.

const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_render_debug_draw").logFn };

const zm = @import("zmath");
const abi_debug_draw = @import("abi_debug_draw");
const abi_ecs = @import("abi_ecs");
const abi_job = @import("abi_job");
const abi_math = @import("abi_math");
const abi_part = @import("abi_part");
const abi_render = @import("abi_render");
const abi_render_components = @import("abi_render_components");
const abi_render_frame = @import("abi_render_frame");
const abi_render_gpu = @import("abi_render_gpu");
const abi_render_graph = @import("abi_render_graph");
const abi_result = @import("abi_result");
const abi_schedule = @import("abi_schedule");
const abi_settings = @import("abi_settings");
const abi_spatial = @import("abi_spatial");
const geometry = @import("debug_draw_geometry.zig");
const heap = @import("heap");
const hooked_systems = @import("hooked_systems");
const part = @import("part");
const settings_schema = @import("settings_schema");
const R = @import("result").Result(.{});
const log = std.log.scoped(.render_debug_draw);

const gpa = heap.gpa;
const rg = abi_render_graph.c;
const dd = abi_debug_draw.c;
const gpu = abi_render_gpu.c;
const Vertex = geometry.Vertex;

/// What the pass uploads once a frame: the product of the camera's view and projection, the size of the output in
/// pixels, and the sign that flips the y of the clip position on a backend that needs it.
const FrameUniform = extern struct {
    view_proj: [16]f32,
    viewport: [2]f32,
    y_sign: f32,
    pad: f32 = 0,
};

/// The settings of the debug draw, with this implementation's defaults: how many vertices of each kind a worker's
/// buffer takes and how many segments make a circle.
const Settings = struct {
    line_capacity: u32 = 8192,
    triangle_capacity: u32 = 16384,
    circle_segments: u32 = 24,

    pub const ranges = .{
        .line_capacity = .{ 2, std.math.maxInt(u32) },
        .triangle_capacity = .{ 6, std.math.maxInt(u32) },
        .circle_segments = .{ 3, 1024 },
    };
};

const shader_layout = gpu.ke_render_shader_layout_desc{
    .shader = "debug_draw",
    .stages = gpu.KE_GPU_SHADER_STAGE_VERTEX | gpu.KE_GPU_SHADER_STAGE_FRAGMENT,
    .hints = null,
    .hint_count = 0,
};

/// A vertex buffer the pass owns and the bytes it has room for.
const VertexBuffer = struct {
    handle: abi_render.c.ke_gpu_buffer = gpu.KE_GPU_INVALID_HANDLE,
    bytes: usize = 0,
};

/// The state of one debug draw. `ke_render_debug_draw_create` allocates it and `destroyHandle` frees it, or the
/// create itself when it fails. `api.handle` points back at it, and the schedule keeps its address as the user
/// data of the system, so it must not be moved. `buffers` has one entry for each worker slot, and `owners` the
/// thread, as its id plus one, that claimed each, zero while free: a thread adds to the buffer it claimed, and no
/// thread touches another's. `line_count` and `triangle_count` are what `queueSystem` uploaded this frame, read by `record`.
const State = struct {
    api: dd.ke_debug_draw,
    systems: hooked_systems.Systems(1) = .{},
    buffers: []geometry.Buffer = &.{},
    owners: []std.atomic.Value(usize) = &.{},

    core: *abi_render.c.ke_render_service = undefined,
    device: *gpu.ke_gpu_device = undefined,
    frame: *abi_render_frame.c.ke_render_frame = undefined,
    camera: *abi_render.c.ke_render_camera = undefined,
    y_sign: f32 = 1,
    binder: *gpu.ke_render_resource_binder = undefined,
    layout: abi_render.c.ke_render_shader_layout = gpu.KE_RENDER_BINDING_INVALID,
    frame_set: abi_render.c.ke_render_resource_set = gpu.KE_RENDER_BINDING_INVALID,
    frame_uniform: abi_render.c.ke_gpu_buffer = gpu.KE_GPU_INVALID_HANDLE,
    line_pipeline: gpu.ke_gpu_render_pipeline_desc = undefined,
    triangle_pipeline: gpu.ke_gpu_render_pipeline_desc = undefined,
    line_buffer: VertexBuffer = .{},
    triangle_buffer: VertexBuffer = .{},
    line_count: u32 = 0,
    triangle_count: u32 = 0,
    output: rg.ke_render_graph_resource = rg.KE_RENDER_GRAPH_RESOURCE_INVALID,

    camera_cid: abi_ecs.c.ke_component_id = 0,
    world_transform_cid: abi_ecs.c.ke_component_id = 0,
    access: [1]abi_ecs.c.ke_ecs_query_term = undefined,
    queries_terms: [2]abi_ecs.c.ke_ecs_query_term = undefined,
    queries: [1]abi_ecs.c.ke_ecs_query_desc = undefined,
};

fn stateOf(self: ?*dd.ke_debug_draw) ?*State {
    const api = self orelse return null;
    return @ptrCast(@alignCast(api.handle));
}

fn styleOf(style: ?*const dd.ke_debug_style) ?geometry.Style {
    const s = style orelse return null;
    return .{ .color = .{ s.color.x, s.color.y, s.color.z, s.color.w }, .duration = @max(s.duration, 0), .screen = s.space == dd.KE_DEBUG_SPACE_SCREEN };
}

/// The buffer of the thread calling, which the thread claims on its first primitive with a compare and swap; a thread
/// that finds every buffer claimed by others has none.
fn bufferOf(state: *State) R.Error!*geometry.Buffer {
    const index = claim(state.owners, @as(usize, std.Thread.getCurrentId()) + 1) orelse {
        log.warn("a thread added a primitive and the {d} buffers are claimed by other threads", .{state.buffers.len});
        return error.NotSupported;
    };
    return &state.buffers[index];
}

fn claim(owners: []std.atomic.Value(usize), id: usize) ?usize {
    for (owners, 0..) |*owner, i| {
        const current = owner.load(.acquire);
        if (current == id) return i;
        if (current == 0 and owner.cmpxchgStrong(0, id, .acq_rel, .acquire) == null) return i;
    }
    return null;
}

fn vec(v: abi_math.c.ke_vec3) [3]f32 {
    return .{ v.x, v.y, v.z };
}

fn added(result: error{OutOfMemory}!void) abi_result.c.ke_result {
    result catch return R.code(error.OutOfMemory);
    return R.ok;
}

/// Slot `line`: adds the segment to the buffer of @p worker; refuses a null style or a worker without a buffer,
/// and answers out of memory, dropping it, when the buffer is full.
fn line(self: ?*dd.ke_debug_draw, from: abi_math.c.ke_vec3, to: abi_math.c.ke_vec3, style: ?*const dd.ke_debug_style) callconv(.c) abi_result.c.ke_result {
    const state = stateOf(self) orelse return R.code(error.InvalidArgument);
    const s = styleOf(style) orelse return R.code(error.InvalidArgument);
    const buffer = bufferOf(state) catch |err| return R.code(err);
    return added(buffer.line(gpa, vec(from), vec(to), s));
}

/// Slot `box`, as `line`.
fn box(self: ?*dd.ke_debug_draw, center: abi_math.c.ke_vec3, half_extents: abi_math.c.ke_vec3, rotation: abi_math.c.ke_quat, style: ?*const dd.ke_debug_style) callconv(.c) abi_result.c.ke_result {
    const state = stateOf(self) orelse return R.code(error.InvalidArgument);
    const s = styleOf(style) orelse return R.code(error.InvalidArgument);
    const buffer = bufferOf(state) catch |err| return R.code(err);
    return added(buffer.box(gpa, vec(center), vec(half_extents), .{ rotation.x, rotation.y, rotation.z, rotation.w }, s));
}

/// Slot `sphere`, as `line`.
fn sphere(self: ?*dd.ke_debug_draw, center: abi_math.c.ke_vec3, radius: f32, style: ?*const dd.ke_debug_style) callconv(.c) abi_result.c.ke_result {
    const state = stateOf(self) orelse return R.code(error.InvalidArgument);
    const s = styleOf(style) orelse return R.code(error.InvalidArgument);
    const buffer = bufferOf(state) catch |err| return R.code(err);
    return added(buffer.sphere(gpa, vec(center), radius, s));
}

/// Slot `capsule`, as `line`.
fn capsule(self: ?*dd.ke_debug_draw, a: abi_math.c.ke_vec3, b: abi_math.c.ke_vec3, radius: f32, style: ?*const dd.ke_debug_style) callconv(.c) abi_result.c.ke_result {
    const state = stateOf(self) orelse return R.code(error.InvalidArgument);
    const s = styleOf(style) orelse return R.code(error.InvalidArgument);
    const buffer = bufferOf(state) catch |err| return R.code(err);
    return added(buffer.capsule(gpa, vec(a), vec(b), radius, s));
}

/// Slot `arrow`, as `line`.
fn arrow(self: ?*dd.ke_debug_draw, from: abi_math.c.ke_vec3, to: abi_math.c.ke_vec3, head_size: f32, style: ?*const dd.ke_debug_style) callconv(.c) abi_result.c.ke_result {
    const state = stateOf(self) orelse return R.code(error.InvalidArgument);
    const s = styleOf(style) orelse return R.code(error.InvalidArgument);
    const buffer = bufferOf(state) catch |err| return R.code(err);
    return added(buffer.arrow(gpa, vec(from), vec(to), head_size, s));
}

/// Slot `text`, as `line`; a null text is refused too.
fn text(self: ?*dd.ke_debug_draw, position: abi_math.c.ke_vec3, height: f32, message: ?[*:0]const u8, style: ?*const dd.ke_debug_style) callconv(.c) abi_result.c.ke_result {
    const state = stateOf(self) orelse return R.code(error.InvalidArgument);
    const s = styleOf(style) orelse return R.code(error.InvalidArgument);
    const chars = message orelse return R.code(error.InvalidArgument);
    const buffer = bufferOf(state) catch |err| return R.code(err);
    return added(buffer.text(gpa, vec(position), height, std.mem.span(chars), s));
}

fn ensureVertexBuffer(state: *State, target: *VertexBuffer, label: [*:0]const u8, bytes: usize) R.Error!void {
    if (bytes <= target.bytes) return;
    const size = std.math.ceilPowerOfTwoAssert(usize, bytes);
    const dev = state.device;
    var made: abi_render.c.ke_gpu_buffer = undefined;
    try R.check(dev.create_buffer.?(dev, &gpu.ke_gpu_buffer_desc{
        .label = label,
        .initial_data = null,
        .size = size,
        .usage = gpu.KE_GPU_BUFFER_USAGE_VERTEX | gpu.KE_GPU_BUFFER_USAGE_COPY_DST,
        .mapped_at_creation = false,
    }, &made));
    if (target.handle != gpu.KE_GPU_INVALID_HANDLE) dev.destroy_buffer.?(dev, target.handle);
    target.* = .{ .handle = made, .bytes = size };
}

/// Records the two vertex ranges `queueSystem` uploaded into the render pass the graph began over the output.
fn record(user: ?*anyopaque, ctx: ?*rg.ke_render_graph_ctx) callconv(.c) abi_result.c.ke_result {
    const state: *State = @ptrCast(@alignCast(user.?));
    const core = state.core;
    const rp: [*c]gpu.ke_gpu_render_pass = @ptrCast(ctx.?.render_pass.?(ctx));
    state.binder.bind_render_set.?(state.binder, rp, state.frame_set, null, 0);
    if (state.line_count > 0) {
        rp.*.set_pipeline.?(rp, core.*.get_or_create_pipeline.?(core, &state.line_pipeline));
        rp.*.set_vertex_buffer.?(rp, 0, state.line_buffer.handle, 0);
        rp.*.draw.?(rp, state.line_count, 1, 0, 0);
    }
    if (state.triangle_count > 0) {
        rp.*.set_pipeline.?(rp, core.*.get_or_create_pipeline.?(core, &state.triangle_pipeline));
        rp.*.set_vertex_buffer.?(rp, 0, state.triangle_buffer.handle, 0);
        rp.*.draw.?(rp, state.triangle_count, 1, 0, 0);
    }
    return R.ok;
}

fn viewProjection(state: *State, ctx: ?*abi_schedule.c.ke_schedule_ctx, aspect: f32) [16]f32 {
    var out = [_]f32{0} ** 16;
    var segc: usize = 0;
    const segs = ctx.?.view.?(ctx, 0, &segc);
    if (segc == 0 or segs.?[0].count == 0) return out;
    const cam: *const abi_render_components.c.ke_camera = @ptrCast(@alignCast(segs.?[0].columns.?[0]));
    const world: *const abi_spatial.c.ke_world_transform = @ptrCast(@alignCast(segs.?[0].columns.?[1]));
    var view_m: abi_math.c.ke_mat4 = undefined;
    state.camera.view.?(state.camera, &world.matrix, &view_m);
    var proj_m: abi_math.c.ke_mat4 = undefined;
    state.camera.projection.?(state.camera, cam, aspect, &proj_m);
    zm.storeMat(out[0..], zm.mul(zm.loadMat(&view_m.m), zm.loadMat(&proj_m.m)));
    return out;
}

fn upload(state: *State, buffer: *VertexBuffer, label: [*:0]const u8, comptime field: []const u8) R.Error!u32 {
    var total: usize = 0;
    for (state.buffers) |*b| total += @field(b, field).items.len;
    if (total == 0) return 0;
    try ensureVertexBuffer(state, buffer, label, total * @sizeOf(Vertex));
    var offset: usize = 0;
    for (state.buffers) |*b| {
        const bytes = std.mem.sliceAsBytes(@field(b, field).items);
        if (bytes.len == 0) continue;
        state.core.*.upload.?(state.core, buffer.handle, offset, bytes.ptr, bytes.len);
        offset += bytes.len;
    }
    return @intCast(total);
}

/// "render.debug_draw", in the render queue set, reading the render world's camera. When no frame is being declared
/// it declares nothing and keeps what the workers added. Otherwise it uploads the uniform and every worker's
/// vertices, ages and drops what has been drawn the frames it was meant to be, and, when something was uploaded,
/// declares at KE_RENDER_STAGE_OVERLAY the pass drawing it over the frame's output. It fails with the device's code
/// when a vertex buffer cannot grow and with the graph's code when it refuses the pass.
fn queueSystem(ctx: ?*abi_schedule.c.ke_schedule_ctx, user: ?*anyopaque, dt: f32) callconv(.c) abi_result.c.ke_result {
    const state: *State = @ptrCast(@alignCast(user.?));
    const core = state.core;
    const frame = state.frame;
    if (!frame.live.?(frame)) return R.ok;

    state.line_count = upload(state, &state.line_buffer, "debug_draw.lines", "lines") catch |err| return R.code(err);
    state.triangle_count = upload(state, &state.triangle_buffer, "debug_draw.triangles", "triangles") catch |err| return R.code(err);
    for (state.buffers) |*b| b.expire(dt);
    if (state.line_count == 0 and state.triangle_count == 0) return R.ok;

    var bw: u32 = 0;
    var bh: u32 = 0;
    core.*.backbuffer_size.?(core, &bw, &bh);
    const width: f32 = @floatFromInt(@max(bw, 1));
    const height: f32 = @floatFromInt(@max(bh, 1));
    var uniform = FrameUniform{ .view_proj = viewProjection(state, ctx, width / height), .viewport = .{ width, height }, .y_sign = state.y_sign };
    core.*.upload.?(core, state.frame_uniform, 0, &uniform, @sizeOf(FrameUniform));

    state.output = frame.output.?(frame);
    var target = std.mem.zeroes(rg.ke_render_graph_use);
    target.resource = state.output;
    target.usage = rg.KE_RENDER_GRAPH_USAGE_COLOR_ATTACHMENT;
    target.load = rg.KE_RENDER_GRAPH_LOAD_KEEP;
    var desc = std.mem.zeroes(rg.ke_render_graph_pass_desc);
    desc.name = "render.debug_draw";
    desc.type = rg.KE_RENDER_GRAPH_PASS_RASTER;
    desc.injection_point = abi_render.c.KE_RENDER_STAGE_OVERLAY;
    desc.uses = (&target)[0..1];
    desc.use_count = 1;
    desc.record = record;
    desc.user = state;
    const graph = frame.graph.?(frame).?;
    var pass: rg.ke_render_graph_pass = 0;
    return graph.add_pass.?(graph, &desc, &pass);
}

fn pipelineDesc(state: *State, label: [*:0]const u8, topology: c_uint, vs: abi_render.c.ke_gpu_shader_module, fs: abi_render.c.ke_gpu_shader_module, format: gpu.ke_gpu_texture_format) R.Error!gpu.ke_gpu_render_pipeline_desc {
    const attrs = [_]gpu.ke_gpu_vertex_attribute{
        .{ .shader_location = 0, .format = gpu.KE_GPU_VERTEX_FORMAT_FLOAT32X3, .offset = @offsetOf(Vertex, "anchor") },
        .{ .shader_location = 1, .format = gpu.KE_GPU_VERTEX_FORMAT_FLOAT32X3, .offset = @offsetOf(Vertex, "offset") },
        .{ .shader_location = 2, .format = gpu.KE_GPU_VERTEX_FORMAT_FLOAT32X4, .offset = @offsetOf(Vertex, "color") },
    };
    const vbl = gpu.ke_gpu_vertex_buffer_layout{
        .stride = @sizeOf(Vertex),
        .step_mode = gpu.KE_GPU_VERTEX_STEP_MODE_VERTEX,
        .attribute_count = attrs.len,
        .attributes = &attrs,
    };
    var pp = std.mem.zeroes(gpu.ke_gpu_render_pipeline_desc);
    pp.label = label;
    pp.vertex_module = vs;
    pp.fragment_module = fs;
    pp.vertex_entry = "vs_main";
    pp.fragment_entry = "fs_main";
    pp.primitive_topology = topology;
    pp.cull_mode = gpu.KE_GPU_CULL_MODE_NONE;
    pp.front_face = gpu.KE_GPU_FRONT_FACE_CCW;
    pp.vertex_buffer_count = 1;
    pp.vertex_buffers = (&vbl)[0..1];
    try R.check(state.binder.pipeline_layouts.?(state.binder, state.layout, &pp.bind_group_layouts, pp.bind_group_layouts.len, &pp.bind_group_layout_count));
    pp.blend_state.blend_enabled = true;
    pp.blend_state.src_color = gpu.KE_GPU_BLEND_FACTOR_ONE;
    pp.blend_state.dst_color = gpu.KE_GPU_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
    pp.blend_state.color_op = gpu.KE_GPU_BLEND_OP_ADD;
    pp.blend_state.src_alpha = gpu.KE_GPU_BLEND_FACTOR_ONE;
    pp.blend_state.dst_alpha = gpu.KE_GPU_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
    pp.blend_state.alpha_op = gpu.KE_GPU_BLEND_OP_ADD;
    pp.blend_state.write_mask = 0x0F;
    pp.depth_stencil.depth_test_enabled = false;
    pp.depth_stencil.depth_write_enabled = false;
    pp.depth_stencil.depth_compare = gpu.KE_GPU_COMPARE_ALWAYS;
    pp.color_target_formats[0] = format;
    pp.color_target_count = 1;
    if (state.core.*.get_or_create_pipeline.?(state.core, &pp) == gpu.KE_GPU_INVALID_HANDLE) {
        log.warn("debug draw pass: render pipeline creation failed", .{});
        return error.NotInitialized;
    }
    return pp;
}

/// Called once by `ke_render_debug_draw_create`, before the system is registered. It stops at the first step that
/// fails; what was made before that step stays in the state for `destroyState` to release.
fn setup(state: *State, config: Settings, workers: u32, service: *abi_render.c.ke_render_service, device: *gpu.ke_gpu_device, frame: *abi_render_frame.c.ke_render_frame, scene: *abi_render.c.ke_render_scene_resolve, camera: *abi_render.c.ke_render_camera) R.Error!void {
    state.core = service;
    state.device = device;
    state.frame = frame;
    state.camera = camera;
    state.y_sign = if (device.get_ndc_convention.?(device).y_flip) -1 else 1;

    state.owners = gpa.alloc(std.atomic.Value(usize), workers) catch return error.OutOfMemory;
    for (state.owners) |*owner| owner.* = .init(0);
    state.buffers = gpa.alloc(geometry.Buffer, workers) catch return error.OutOfMemory;
    for (state.buffers) |*b| b.* = .{ .line_capacity = config.line_capacity, .triangle_capacity = config.triangle_capacity, .segments = config.circle_segments };

    const ids = scene.render_component_ids.?(scene).?;
    state.camera_cid = ids.*.camera;
    state.world_transform_cid = ids.*.world_transform;

    var vs: abi_render.c.ke_gpu_shader_module = undefined;
    try R.check(service.*.load_shader.?(service, "debug_draw", gpu.KE_GPU_SHADER_STAGE_VERTEX, &vs));
    var fs: abi_render.c.ke_gpu_shader_module = undefined;
    try R.check(service.*.load_shader.?(service, "debug_draw", gpu.KE_GPU_SHADER_STAGE_FRAGMENT, &fs));

    state.binder = service.*.resource_binder.?(service).?;
    try R.check(state.binder.create_shader_layout.?(state.binder, &shader_layout, &state.layout));
    const format = frame.output_format.?(frame);
    state.line_pipeline = try pipelineDesc(state, "debug_draw.lines", gpu.KE_GPU_PRIMITIVE_TOPOLOGY_LINE_LIST, vs, fs, format);
    state.triangle_pipeline = try pipelineDesc(state, "debug_draw.triangles", gpu.KE_GPU_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, vs, fs, format);

    try R.check(device.create_buffer.?(device, &gpu.ke_gpu_buffer_desc{
        .label = "debug_draw.frame_uniform",
        .initial_data = null,
        .size = @sizeOf(FrameUniform),
        .usage = gpu.KE_GPU_BUFFER_USAGE_UNIFORM | gpu.KE_GPU_BUFFER_USAGE_COPY_DST,
        .mapped_at_creation = false,
    }, &state.frame_uniform));
    const frame_binding = [_]gpu.ke_render_shader_binding{
        .{ .name = "frame", .buffer = state.frame_uniform, .buffer_offset = 0, .buffer_size = @sizeOf(FrameUniform), .texture_view = 0, .sampler = 0 },
    };
    try R.check(state.binder.create_set.?(state.binder, state.layout, null, "debug_draw.frame_set", &frame_binding, frame_binding.len, &state.frame_set));

    state.access = .{.{ .component = frame.frame_cid.?(frame), .access = abi_ecs.c.KE_ECS_ACCESS_WRITE }};
    const rd = abi_ecs.c.KE_ECS_ACCESS_READ;
    state.queries_terms = .{ .{ .component = state.camera_cid, .access = rd }, .{ .component = state.world_transform_cid, .access = rd } };
    state.queries = .{.{ .terms = state.queries_terms[0..].ptr, .term_count = 2 }};
}

/// Safe on a partly built state: each GPU object, set and layout is released only if `setup` had made it.
fn releaseGpu(state: *State) void {
    const dev = state.device;
    const invalid = gpu.KE_GPU_INVALID_HANDLE;
    if (state.frame_uniform != invalid) dev.destroy_buffer.?(dev, state.frame_uniform);
    if (state.line_buffer.handle != invalid) dev.destroy_buffer.?(dev, state.line_buffer.handle);
    if (state.triangle_buffer.handle != invalid) dev.destroy_buffer.?(dev, state.triangle_buffer.handle);
    if (state.layout == gpu.KE_RENDER_BINDING_INVALID) return;
    state.binder.destroy_set.?(state.binder, state.frame_set);
    state.binder.destroy_shader_layout.?(state.binder, state.layout);
}

/// The `destroy` of the handle `ke_render_debug_draw_create` returns: unregisters the system, releases the GPU
/// objects and frees the buffers and the state; a null argument is ignored.
fn destroyHandle(self: ?*dd.ke_debug_draw) callconv(.c) void {
    const state = stateOf(self) orelse return;
    state.systems.unregister();
    releaseGpu(state);
    freeBuffers(state);
    gpa.destroy(state);
}

fn freeBuffers(state: *State) void {
    for (state.buffers) |*b| b.deinit(gpa);
    gpa.free(state.buffers);
    gpa.free(state.owners);
}

/// The factory declared in debug_draw_create.h. A missing service, device, frame, scene, camera, job system,
/// schedule or settings fails as an invalid argument, and a job system with no worker slot too. When `setup` or the
/// registration fails the state is released and the handle left zeroed.
export fn ke_render_debug_draw_create(
    service_in: ?*abi_render.c.ke_render_service,
    device_in: ?*gpu.ke_gpu_device,
    frame_in: ?*abi_render_frame.c.ke_render_frame,
    scene_in: ?*abi_render.c.ke_render_scene_resolve,
    camera_in: ?*abi_render.c.ke_render_camera,
    job_in: ?*abi_job.c.ke_job_system,
    render_queue: ?*abi_schedule.c.ke_schedule,
    render_queue_set: abi_schedule.c.ke_schedule_set_id,
    settings_in: ?*abi_settings.c.ke_settings,
    out_debug_draw: ?*dd.ke_debug_draw_handle,
) callconv(.c) abi_result.c.ke_result {
    const out = out_debug_draw orelse return R.code(error.InvalidArgument);
    out.* = .{ .ref = null, .destroy = null };
    const service = service_in orelse return R.code(error.InvalidArgument);
    const device = device_in orelse return R.code(error.InvalidArgument);
    const frame = frame_in orelse return R.code(error.InvalidArgument);
    const scene = scene_in orelse return R.code(error.InvalidArgument);
    const camera = camera_in orelse return R.code(error.InvalidArgument);
    const job = job_in orelse return R.code(error.InvalidArgument);
    if (render_queue == null) return R.code(error.InvalidArgument);
    const config = settings_schema.read(Settings, settings_in orelse return R.code(error.InvalidArgument)) catch |err| return R.code(err);
    const workers = job.worker_slots.?(job);
    if (workers == 0) {
        log.warn("the job system has no worker slot", .{});
        return R.code(error.InvalidArgument);
    }

    const state = gpa.create(State) catch |err| return R.code(err);
    state.* = .{ .api = .{ .handle = state, .line = line, .box = box, .sphere = sphere, .capsule = capsule, .arrow = arrow, .text = text } };
    setup(state, config, workers, service, device, frame, scene, camera) catch |err| {
        releaseGpu(state);
        freeBuffers(state);
        gpa.destroy(state);
        return R.code(err);
    };
    const registered = state.systems.register(.{.{ .name = "render.debug_draw", .execute = queueSystem, .user = state, .hook = 0, .queries = &state.queries, .access = &state.access }}, &.{.{ .schedule = render_queue, .set = render_queue_set }});
    if (registered != R.ok) {
        releaseGpu(state);
        freeBuffers(state);
        gpa.destroy(state);
        return registered;
    }
    out.* = .{ .ref = &state.api, .destroy = destroyHandle };
    return R.ok;
}

pub const parts = [_]abi_part.c.ke_part{
    part.of(ke_render_debug_draw_create, .{ .name = "render_debug_draw", .slots = &.{ "service", "device", "frame", "scene", "camera", "job" }, .hooks = &.{"render_queue"}, .set_log = @ptrCast(&@import("log").Destination("ke_render_debug_draw").setLogCallback) }),
};

/// The library's parts.
export fn ke_render_debug_draw_parts(out_count: ?*usize) callconv(.c) ?*const abi_part.c.ke_part {
    if (out_count) |n| n.* = parts.len;
    return &parts[0];
}

test {
    _ = @import("debug_draw_font.zig");
    _ = @import("debug_draw_geometry.zig");
}

const testing = std.testing;
const zsub = @import("zsub");

const test_ids = std.mem.zeroInit(abi_render.c.ke_render_scene_component_ids, .{ .mesh = 1, .camera = 2, .directional_light = 3, .point_light = 4, .spot_light = 5, .ambient_light = 6, .skybox = 7, .sprite2d = 8, .label = 9, .world_transform = 10 });

fn testComponentIds(_: ?*abi_render.c.ke_render_scene_resolve) callconv(.c) ?*const abi_render.c.ke_render_scene_component_ids {
    return &test_ids;
}

var test_scene: abi_render.c.ke_render_scene_resolve = .{ .handle = null, .component_ids = testComponentIds, .render_component_ids = testComponentIds };

var test_camera_component = std.mem.zeroes(abi_render_components.c.ke_camera);
var test_world_transform = std.mem.zeroInit(abi_spatial.c.ke_world_transform, .{ .matrix = .{ .m = .{ 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 } } });
var camera_columns = [_]?*anyopaque{ @ptrCast(&test_camera_component), @ptrCast(&test_world_transform) };
var camera_segment: abi_ecs.c.ke_ecs_segment = .{ .entities = null, .count = 1, .columns = &camera_columns, .column_count = 2 };

fn sceneView(_: ?*abi_schedule.c.ke_schedule_ctx, _: u32, out_count: ?*usize) callconv(.c) ?[*]const abi_ecs.c.ke_ecs_segment {
    out_count.?.* = 1;
    return (&camera_segment)[0..1];
}

var scene_ctx: abi_schedule.c.ke_schedule_ctx = .{ .handle = null, .commands = null, .view = sceneView, .slice = null };

fn identity(args: zsub.For(abi_render.c.ke_render_camera).Args(.view)) void {
    args[2].?.* = test_world_transform.matrix;
}

fn identityProjection(args: zsub.For(abi_render.c.ke_render_camera).Args(.projection)) void {
    args[3].?.* = test_world_transform.matrix;
}

const worker_slots = 2;

/// The parts a debug draw is made of in a test.
const Rig = struct {
    dev: zsub.For(gpu.ke_gpu_device),
    binder: zsub.For(gpu.ke_render_resource_binder),
    core: zsub.For(abi_render.c.ke_render_service),
    schedule: zsub.For(abi_schedule.c.ke_schedule),
    frame: zsub.For(abi_render_frame.c.ke_render_frame),
    graph: zsub.For(rg.ke_render_graph),
    camera: zsub.For(abi_render.c.ke_render_camera),
    job: zsub.For(abi_job.c.ke_job_system),

    fn init(self: *Rig) !void {
        try self.dev.init();
        _ = self.dev.when(.create_buffer).writesFresh(2);
        try self.binder.init();
        _ = self.binder.when(.create_shader_layout).writesFresh(2);
        _ = self.binder.when(.create_set).writesFresh(6);
        try self.core.init();
        _ = self.core.when(.resource_binder).returns(self.binder.api());
        _ = self.core.when(.load_shader).writesFresh(3);
        _ = self.core.when(.get_or_create_pipeline).returnsFresh();
        try self.schedule.init();
        _ = self.schedule.when(.register_system).writesFresh(2);
        try self.graph.init();
        try self.camera.init();
        _ = self.camera.when(.view).does(identity);
        _ = self.camera.when(.projection).does(identityProjection);
        try self.job.init();
        _ = self.job.when(.worker_slots).returns(worker_slots);
        try self.frame.init();
        _ = self.frame.when(.frame_cid).returns(11);
        _ = self.frame.when(.live).returns(true);
        _ = self.frame.when(.output).returns(3);
        _ = self.frame.when(.graph).returns(self.graph.api());
        _ = self.frame.when(.output_format).returns(gpu.KE_GPU_TEXTURE_FORMAT_BGRA8_UNORM);
    }

    fn deinit(self: *Rig) void {
        self.job.deinit();
        self.frame.deinit();
        self.camera.deinit();
        self.graph.deinit();
        self.schedule.deinit();
        self.core.deinit();
        self.binder.deinit();
        self.dev.deinit();
    }

    fn createWith(self: *Rig, pairs: []const settings_schema.Pair, out: *dd.ke_debug_draw_handle) abi_result.c.ke_result {
        var settings = settings_schema.Fixed.init(pairs);
        return ke_render_debug_draw_create(self.core.api(), self.dev.api(), self.frame.api(), &test_scene, self.camera.api(), self.job.api(), self.schedule.api(), 4, &settings.api, out);
    }

    fn create(self: *Rig, out: *dd.ke_debug_draw_handle) abi_result.c.ke_result {
        return self.createWith(&.{}, out);
    }

    fn expectReleased(self: *Rig) !void {
        try self.dev.received(.destroy_buffer).where(zsub.argIsNot(1, gpu.KE_GPU_INVALID_HANDLE)).sameAs(self.dev.received(.create_buffer));
        try self.binder.received(.destroy_shader_layout).where(zsub.argIsNot(1, gpu.KE_RENDER_BINDING_INVALID)).sameAs(self.binder.received(.create_shader_layout));
        try self.binder.received(.destroy_set).where(zsub.argIsNot(1, gpu.KE_RENDER_BINDING_INVALID)).sameAs(self.binder.received(.create_set));
    }
};

const white = dd.ke_debug_style{ .color = .{ .x = 1, .y = 1, .z = 1, .w = 1 }, .duration = 0, .space = dd.KE_DEBUG_SPACE_WORLD };
const zero = abi_math.c.ke_vec3{ .x = 0, .y = 0, .z = 0 };
const one = abi_math.c.ke_vec3{ .x = 1, .y = 1, .z = 1 };

fn stateOfHandle(h: dd.ke_debug_draw_handle) *State {
    return stateOf(h.ref).?;
}

test "the debug draw registers its system in its hook, and destroying it unregisters it and releases the GPU objects" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var h: dd.ke_debug_draw_handle = undefined;
    try R.check(rig.create(&h));
    try rig.schedule.received(.register_system).times(1);
    h.destroy.?(h.ref);
    try rig.schedule.received(.unregister_system).times(1);
    try rig.expectReleased();
}

test "the primitives of two threads are uploaded and drawn by one pass at the overlay stage" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var h: dd.ke_debug_draw_handle = undefined;
    try R.check(rig.create(&h));
    defer h.destroy.?(h.ref);
    const d = h.ref.?;
    try R.check(d.line.?(d, zero, one, &white));
    try stateOfHandle(h).buffers[1].box(gpa, .{ 0, 0, 0 }, .{ 1, 1, 1 }, .{ 0, 0, 0, 1 }, .{ .color = .{ 1, 1, 1, 1 }, .duration = 0, .screen = false });
    try testing.expectEqual(@as(usize, 2), stateOfHandle(h).buffers[0].lines.items.len);
    try testing.expectEqual(@as(usize, 24), stateOfHandle(h).buffers[1].lines.items.len);
    try testing.expectEqual(R.ok, queueSystem(&scene_ctx, stateOfHandle(h), 0.016));
    try rig.graph.received(.add_pass).times(1);
    try rig.core.received(.upload).times(3);
    try testing.expectEqual(@as(u32, 26), stateOfHandle(h).line_count);
    try testing.expectEqual(@as(u32, 0), stateOfHandle(h).triangle_count);
}

test "a primitive with no duration is drawn in one frame and a timed one stays for its duration" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var h: dd.ke_debug_draw_handle = undefined;
    try R.check(rig.create(&h));
    defer h.destroy.?(h.ref);
    const d = h.ref.?;
    var timed = white;
    timed.duration = 0.5;
    try R.check(d.line.?(d, zero, one, &white));
    try R.check(d.line.?(d, one, zero, &timed));
    try testing.expectEqual(R.ok, queueSystem(&scene_ctx, stateOfHandle(h), 0.25));
    try testing.expectEqual(@as(u32, 4), stateOfHandle(h).line_count);
    try testing.expectEqual(R.ok, queueSystem(&scene_ctx, stateOfHandle(h), 0.25));
    try testing.expectEqual(@as(u32, 2), stateOfHandle(h).line_count);
    try testing.expectEqual(R.ok, queueSystem(&scene_ctx, stateOfHandle(h), 0.25));
    try testing.expectEqual(@as(u32, 2), stateOfHandle(h).line_count);
    try testing.expectEqual(R.ok, queueSystem(&scene_ctx, stateOfHandle(h), 0.25));
    try rig.graph.received(.add_pass).times(3);
}

test "a text is drawn as triangles and a frame with nothing added declares no pass" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var h: dd.ke_debug_draw_handle = undefined;
    try R.check(rig.create(&h));
    defer h.destroy.?(h.ref);
    const d = h.ref.?;
    try testing.expectEqual(R.ok, queueSystem(&scene_ctx, stateOfHandle(h), 0.016));
    try rig.graph.received(.add_pass).never();
    var on_screen = white;
    on_screen.space = dd.KE_DEBUG_SPACE_SCREEN;
    try R.check(d.text.?(d, zero, 16, "HP 10", &on_screen));
    try testing.expectEqual(R.ok, queueSystem(&scene_ctx, stateOfHandle(h), 0.016));
    try rig.graph.received(.add_pass).times(1);
    try testing.expect(stateOfHandle(h).triangle_count > 0);
    try testing.expectEqual(@as(u32, 0), stateOfHandle(h).line_count);
}

test "a frame not being declared draws nothing and keeps what was added" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    _ = rig.frame.when(.live).returns(false);
    var h: dd.ke_debug_draw_handle = undefined;
    try R.check(rig.create(&h));
    defer h.destroy.?(h.ref);
    const d = h.ref.?;
    try R.check(d.line.?(d, zero, one, &white));
    try testing.expectEqual(R.ok, queueSystem(&scene_ctx, stateOfHandle(h), 0.016));
    try rig.graph.received(.add_pass).never();
    try testing.expectEqual(@as(usize, 2), stateOfHandle(h).buffers[0].lines.items.len);
}

test "a full buffer drops the primitive and answers out of memory" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var h: dd.ke_debug_draw_handle = undefined;
    try R.check(rig.createWith(&.{.{ .key = "line_capacity", .value = .{ .int = 2 } }}, &h));
    defer h.destroy.?(h.ref);
    const d = h.ref.?;
    try R.check(d.line.?(d, zero, one, &white));
    try testing.expectError(error.OutOfMemory, R.check(d.line.?(d, zero, one, &white)));
    try testing.expectError(error.OutOfMemory, R.check(d.box.?(d, zero, one, .{ .x = 0, .y = 0, .z = 0, .w = 1 }, &white)));
    try testing.expectEqual(@as(usize, 2), stateOfHandle(h).buffers[0].lines.items.len);
}

test "a missing style or a missing text is refused as an invalid argument" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var h: dd.ke_debug_draw_handle = undefined;
    try R.check(rig.create(&h));
    defer h.destroy.?(h.ref);
    const d = h.ref.?;
    try testing.expectError(error.InvalidArgument, R.check(d.sphere.?(d, zero, 1, null)));
    try testing.expectError(error.InvalidArgument, R.check(d.text.?(d, zero, 8, null, &white)));
    try testing.expectError(error.InvalidArgument, R.check(line(null, zero, one, &white)));
}

test "a thread takes the first free buffer and keeps it, and one that finds none is not supported" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var h: dd.ke_debug_draw_handle = undefined;
    try R.check(rig.create(&h));
    defer h.destroy.?(h.ref);
    const state = stateOfHandle(h);
    const d = h.ref.?;
    state.owners[0].store(7, .release);
    try R.check(d.line.?(d, zero, one, &white));
    try testing.expectEqual(@as(usize, 0), state.buffers[0].lines.items.len);
    try testing.expectEqual(@as(usize, 2), state.buffers[1].lines.items.len);
    try R.check(d.line.?(d, one, zero, &white));
    try testing.expectEqual(@as(usize, 4), state.buffers[1].lines.items.len);
    try testing.expectEqual(@as(?usize, 0), claim(state.owners, 7));
    state.owners[0].store(8, .release);
    state.owners[1].store(8, .release);
    try testing.expectEqual(@as(?usize, null), claim(state.owners, 9));
    try testing.expectError(error.NotSupported, R.check(d.line.?(d, one, zero, &white)));
}

test "every primitive adds vertices to the buffer of the thread" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var h: dd.ke_debug_draw_handle = undefined;
    try R.check(rig.create(&h));
    defer h.destroy.?(h.ref);
    const d = h.ref.?;
    const buffer = &stateOfHandle(h).buffers[0];
    try R.check(d.sphere.?(d, zero, 1, &white));
    try testing.expectEqual(@as(usize, 3 * 24 * 2), buffer.lines.items.len);
    const before = buffer.lines.items.len;
    try R.check(d.capsule.?(d, zero, one, 1, &white));
    try R.check(d.arrow.?(d, zero, one, 0.5, &white));
    try testing.expect(buffer.lines.items.len > before + 10);
    try testing.expectEqual(@as(usize, 0), stateOfHandle(h).buffers[1].lines.items.len);
}

test "a debug draw whose shader fails to load releases what it had created" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    _ = rig.core.when(.load_shader).returns(abi_result.c.KE_RESULT_GENERAL);
    var h: dd.ke_debug_draw_handle = undefined;
    try testing.expect(rig.create(&h) != R.ok);
    try testing.expect(h.ref == null);
    try rig.expectReleased();
}

test "a job system with no worker slot, a setting out of range and a missing camera are refused" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit();
    var h: dd.ke_debug_draw_handle = undefined;
    _ = rig.job.when(.worker_slots).returns(0);
    try testing.expectError(error.InvalidArgument, R.check(rig.create(&h)));
    _ = rig.job.when(.worker_slots).returns(worker_slots);
    try testing.expectError(error.InvalidArgument, R.check(rig.createWith(&.{.{ .key = "circle_segments", .value = .{ .int = 2 } }}, &h)));
    var settings = settings_schema.Fixed.init(&.{});
    try testing.expectError(error.InvalidArgument, R.check(ke_render_debug_draw_create(rig.core.api(), rig.dev.api(), rig.frame.api(), &test_scene, null, rig.job.api(), rig.schedule.api(), 4, &settings.api, &h)));
    try testing.expect(h.ref == null);
}

test "creating and destroying debug draws leaves no block allocated" {
    try heap.expectNoLeaks();
}

test "the library's part names render_debug_draw and its slots" {
    var count: usize = 0;
    const all = ke_render_debug_draw_parts(&count).?;
    try testing.expectEqual(@as(usize, 1), count);
    try testing.expectEqualStrings("render_debug_draw", std.mem.span(@as([*]const abi_part.c.ke_part, @ptrCast(all))[0].name.?));
    try testing.expectEqual(@as(usize, 7), @as([*]const abi_part.c.ke_part, @ptrCast(all))[0].slot_count);
}
