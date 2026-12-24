//! The composition templates, `runtime`, `desktop` and `physics2d`, written in code: tables of instances, their
//! bindings and orders, and the defaults, written into an assembly in that order through its composition slots.

const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_composition_templates").logFn };

const abi_assembly = @import("abi_assembly");
const abi_result = @import("abi_result");
const abi_templates = @import("abi_composition_templates_factory");

const heap = @import("heap");
const gpa = heap.gpa;

const R = @import("result").Result(.{});
const log = std.log.scoped(.composition_templates);

const Assembly = abi_assembly.c.ke_assembly;
const Api = abi_assembly.c.ke_composition;
const Handle = abi_assembly.c.ke_composition_handle;

const Bind = struct {
    slot: [:0]const u8,
    targets: []const [:0]const u8,
};

const Instance = struct {
    name: [:0]const u8,
    part: ?[:0]const u8 = null,
    section: ?[:0]const u8 = null,
    bind: []const Bind = &.{},
    order: []const [:0]const u8 = &.{},
};

const Default = struct {
    contract: [:0]const u8,
    instance: [:0]const u8,
};

const Template = struct {
    includes: []const *const Template = &.{},
    instances: []const Instance,
    defaults: []const Default,
};

const runtime: Template = .{
    .instances = &.{
        .{ .name = "job", .part = "job_system_enki", .section = "job" },
        .{ .name = "async", .part = "async_enki", .section = "async" },
        .{ .name = "io", .part = "io_std", .section = "io" },
        .{ .name = "profiler", .part = "profiler_none", .section = "profiler" },
        .{ .name = "input", .part = "input_default" },
        .{ .name = "world", .part = "ecs_flecs", .section = "ecs" },
        .{ .name = "startup", .part = "schedule", .section = "schedule" },
        .{ .name = "pre_update", .part = "schedule", .section = "schedule" },
        .{ .name = "fixed_pre_update", .part = "schedule", .section = "schedule" },
        .{ .name = "fixed_update", .part = "schedule", .section = "schedule" },
        .{ .name = "fixed_post_update", .part = "schedule", .section = "schedule" },
        .{ .name = "update", .part = "schedule", .section = "schedule" },
        .{ .name = "post_update", .part = "schedule", .section = "schedule" },
        .{ .name = "shutdown", .part = "schedule", .section = "schedule" },
        .{ .name = "scheduler", .part = "scheduler", .section = "scheduler" },
        .{ .name = "layout", .part = "scheduler_layout", .bind = &.{ .{ .slot = "startup", .targets = &.{"startup"} }, .{ .slot = "every_tick", .targets = &.{ "pre_update", "update", "post_update" } }, .{ .slot = "fixed", .targets = &.{ "fixed_pre_update", "fixed_update", "fixed_post_update" } }, .{ .slot = "shutdown", .targets = &.{"shutdown"} } }, .order = &.{ "startup", "pre_update", "fixed_pre_update", "fixed_update", "fixed_post_update", "update", "post_update", "shutdown" } },
        .{ .name = "scene_tree", .part = "scene_tree" },
        .{ .name = "hierarchy", .part = "scene_hierarchy", .bind = &.{.{ .slot = "post_update", .targets = &.{"post_update"} }} },
        .{ .name = "actions", .part = "input_actions", .section = "actions" },
        .{ .name = "action_evaluation", .part = "input_actions_evaluation", .bind = &.{.{ .slot = "pre_update", .targets = &.{"pre_update"} }} },
        .{ .name = "node_types", .part = "node_types" },
        .{ .name = "node_systems", .part = "node_types_systems", .bind = &.{ .{ .slot = "pre_update", .targets = &.{"pre_update"} }, .{ .slot = "fixed_update", .targets = &.{"fixed_update"} }, .{ .slot = "update", .targets = &.{"update"} }, .{ .slot = "post_update", .targets = &.{"post_update"} } } },
        .{ .name = "spatial_nodes", .part = "spatial_nodes" },
        .{ .name = "render_nodes", .part = "render_nodes" },
        .{ .name = "ui_nodes", .part = "ui_nodes" },
        .{ .name = "audio_nodes", .part = "audio_nodes" },
        .{ .name = "physics_nodes", .part = "physics_nodes" },
        .{ .name = "assets", .part = "asset_resolver" },
        .{ .name = "scene_files", .part = "scene_files", .section = "scene_files", .bind = &.{.{ .slot = "first_scene", .targets = &.{"startup"} }} },
    },
    .defaults = &.{.{ .contract = "ke_ecs", .instance = "world" }},
};

const render: Template = .{
    .instances = &.{
        .{ .name = "render_world", .part = "ecs_flecs", .section = "ecs" },
        .{ .name = "render_begin", .part = "schedule", .section = "schedule", .bind = &.{.{ .slot = "ecs", .targets = &.{"render_world"} }} },
        .{ .name = "render_prepare", .part = "schedule", .section = "schedule", .bind = &.{.{ .slot = "ecs", .targets = &.{"render_world"} }} },
        .{ .name = "render_queue", .part = "schedule", .section = "schedule", .bind = &.{.{ .slot = "ecs", .targets = &.{"render_world"} }} },
        .{ .name = "render_submit", .part = "schedule", .section = "schedule", .bind = &.{.{ .slot = "ecs", .targets = &.{"render_world"} }} },
        .{ .name = "extraction", .part = "extraction", .bind = &.{.{ .slot = "render", .targets = &.{"render_world"} }} },
        .{ .name = "extraction_history", .part = "extraction_history", .bind = &.{.{ .slot = "fixed_pre_update", .targets = &.{"fixed_pre_update"} }} },
        .{ .name = "fonts", .part = "font_loader_stb" },
        .{ .name = "device", .part = "gpu_device_webgpu", .section = "device" },
        .{ .name = "binder", .part = "render_binder_grouped", .section = "binder" },
        .{ .name = "service", .part = "render_service", .section = "service" },
        .{ .name = "graph", .part = "render_graph_simple" },
        .{ .name = "view_space", .part = "view_space_rh" },
        .{ .name = "camera", .part = "render_camera" },
        .{ .name = "render_assets", .part = "render_assets" },
        .{ .name = "scene", .part = "render_scene_resolve", .bind = &.{.{ .slot = "render", .targets = &.{"render_world"} }} },
        .{ .name = "scene_systems", .part = "render_scene_resolve_systems", .bind = &.{ .{ .slot = "update", .targets = &.{"update"} }, .{ .slot = "post_update", .targets = &.{"post_update"} } } },
        .{ .name = "frame", .part = "render_frame", .section = "frame", .bind = &.{.{ .slot = "ecs", .targets = &.{"render_world"} }} },
        .{ .name = "frame_systems", .part = "render_frame_systems", .bind = &.{ .{ .slot = "render_begin", .targets = &.{"render_begin"} }, .{ .slot = "render_submit", .targets = &.{"render_submit"} } } },
        .{ .name = "gbuffer", .part = "render_gbuffer", .bind = &.{ .{ .slot = "render_prepare", .targets = &.{"render_prepare"} }, .{ .slot = "render_queue", .targets = &.{"render_queue"} } } },
        .{ .name = "deferred_lighting", .part = "render_deferred_lighting", .section = "deferred_lighting", .bind = &.{.{ .slot = "render_queue", .targets = &.{"render_queue"} }} },
        .{ .name = "forward", .part = "render_forward", .section = "forward", .bind = &.{.{ .slot = "render_queue", .targets = &.{"render_queue"} }} },
        .{ .name = "tonemap", .part = "render_tonemap", .bind = &.{.{ .slot = "render_queue", .targets = &.{"render_queue"} }} },
        .{ .name = "ui", .part = "render_ui", .bind = &.{.{ .slot = "render", .targets = &.{"render_world"} }} },
        .{ .name = "ui_systems", .part = "render_ui_systems", .bind = &.{ .{ .slot = "render_prepare", .targets = &.{"render_prepare"} }, .{ .slot = "render_queue", .targets = &.{"render_queue"} } } },
        .{ .name = "labels", .part = "render_label_resolve", .section = "labels", .bind = &.{.{ .slot = "update", .targets = &.{"update"} }} },
        .{ .name = "layout", .bind = &.{.{ .slot = "every_tick", .targets = &.{ "extraction", "render_begin", "render_prepare", "render_queue", "render_submit" } }}, .order = &.{ "post_update", "extraction", "render_begin", "render_prepare", "render_queue", "render_submit", "shutdown" } },
    },
    .defaults = &.{},
};

const audio: Template = .{
    .instances = &.{
        .{ .name = "audio_device", .part = "audio_device_miniaudio", .section = "audio_device" },
        .{ .name = "audio_mixer", .part = "audio_mixer_miniaudio" },
        .{ .name = "audio_sources", .part = "audio_sources", .section = "audio_sources", .bind = &.{.{ .slot = "post_update", .targets = &.{"post_update"} }} },
    },
    .defaults = &.{},
};

const desktop: Template = .{
    .includes = &.{ &runtime, &render, &audio },
    .instances = &.{
        .{ .name = "window", .part = "window_glfw", .section = "window" },
        .{ .name = "target", .part = "gpu_render_target_webgpu_window", .section = "target" },
        .{ .name = "runner", .part = "runner_window" },
    },
    .defaults = &.{},
};

const physics2d: Template = .{
    .instances = &.{
        .{ .name = "physics", .part = "physics_2d_box2d", .section = "physics" },
        .{ .name = "bodies", .part = "physics_body2d", .bind = &.{.{ .slot = "fixed_post_update", .targets = &.{"fixed_post_update"} }} },
    },
    .defaults = &.{},
};

/// The state behind a composition the factories return: the vtable and the table it writes.
const State = struct {
    api: Api,
    table: *const Template,
};

fn stateOf(self: [*c]Api) *State {
    return @fieldParentPtr("api", @as(*Api, @ptrCast(self)));
}

fn write(a: *Assembly, table: *const Template) R.Error!void {
    for (table.includes) |included| try write(a, included);
    for (table.instances) |i| if (i.part) |part| try R.check(a.add_instance.?(a, i.name.ptr, part.ptr, if (i.section) |s| s.ptr else null));
    for (table.instances) |i| {
        for (i.bind) |b| for (b.targets) |t| try R.check(a.bind.?(a, i.name.ptr, b.slot.ptr, t.ptr));
        if (i.order.len > 1) for (i.order[0 .. i.order.len - 1], i.order[1..]) |first, then|
            try R.check(a.order.?(a, i.name.ptr, null, first.ptr, then.ptr));
    }
    for (table.defaults) |d| try R.check(a.set_default.?(a, d.contract.ptr, d.instance.ptr));
}

/// Slot `compose`. The instances first, in the order of the table, then each instance's bindings and orders, then
/// the defaults; the first call the assembly refuses stops it, and the calls before it stay.
fn compose(self: [*c]Api, assembly: [*c]Assembly) callconv(.c) abi_result.c.ke_result {
    if (self == null or assembly == null) return R.code(error.InvalidArgument);
    write(assembly, stateOf(self).table) catch |err| {
        log.warn("writing the composition template failed: {t}", .{err});
        return R.code(err);
    };
    return R.ok;
}

fn destroy(self: [*c]Api) callconv(.c) void {
    if (self == null) return;
    gpa.destroy(stateOf(self));
}

fn create(table: *const Template, out_composition: ?*Handle) abi_result.c.ke_result {
    const out = out_composition orelse return R.code(error.InvalidArgument);
    out.* = std.mem.zeroes(Handle);
    const s = gpa.create(State) catch {
        log.warn("creating the composition template failed: out of memory", .{});
        return R.code(error.OutOfMemory);
    };
    s.* = .{ .api = std.mem.zeroes(Api), .table = table };
    s.api.handle = s;
    s.api.compose = compose;
    out.* = .{ .ref = &s.api, .destroy = destroy };
    return R.ok;
}

/// The factory of the template `runtime`. Fails with out of memory, leaving the handle zeroed.
export fn ke_composition_template_runtime_create(out_composition: ?*Handle) callconv(.c) abi_result.c.ke_result {
    return create(&runtime, out_composition);
}

/// The factory of the template `render`. Fails with out of memory, leaving the handle zeroed.
export fn ke_composition_template_render_create(out_composition: ?*Handle) callconv(.c) abi_result.c.ke_result {
    return create(&render, out_composition);
}

/// The factory of the template `audio`. Fails with out of memory, leaving the handle zeroed.
export fn ke_composition_template_audio_create(out_composition: ?*Handle) callconv(.c) abi_result.c.ke_result {
    return create(&audio, out_composition);
}

/// The factory of the template `desktop`. Fails with out of memory, leaving the handle zeroed.
export fn ke_composition_template_desktop_create(out_composition: ?*Handle) callconv(.c) abi_result.c.ke_result {
    return create(&desktop, out_composition);
}

/// The factory of the template `physics2d`. Fails with out of memory, leaving the handle zeroed.
export fn ke_composition_template_physics2d_create(out_composition: ?*Handle) callconv(.c) abi_result.c.ke_result {
    return create(&physics2d, out_composition);
}

const zsub = @import("zsub");

var calls: std.ArrayListUnmanaged([]u8) = .empty;
var refused_call: ?[]const u8 = null;

fn opt(s: [*c]const u8) []const u8 {
    return if (s == null) "-" else std.mem.span(s);
}

fn record(comptime format: []const u8, args: anytype) abi_result.c.ke_result {
    const line = std.fmt.allocPrint(gpa, format, args) catch return R.code(error.OutOfMemory);
    if (refused_call) |refused| if (std.mem.eql(u8, refused, line)) {
        gpa.free(line);
        return R.code(error.NotFound);
    };
    calls.append(gpa, line) catch {
        gpa.free(line);
        return R.code(error.OutOfMemory);
    };
    return R.ok;
}

fn addInstanceRecorded(args: zsub.For(Assembly).Args(.add_instance)) abi_result.c.ke_result {
    return record("instance {s} {s} {s}", .{ opt(args[1]), opt(args[2]), opt(args[3]) });
}

fn bindRecorded(args: zsub.For(Assembly).Args(.bind)) abi_result.c.ke_result {
    return record("bind {s} {s} {s}", .{ opt(args[1]), opt(args[2]), opt(args[3]) });
}

fn orderRecorded(args: zsub.For(Assembly).Args(.order)) abi_result.c.ke_result {
    return record("order {s} {s} {s} {s}", .{ opt(args[1]), opt(args[2]), opt(args[3]), opt(args[4]) });
}

fn defaultRecorded(args: zsub.For(Assembly).Args(.set_default)) abi_result.c.ke_result {
    return record("default {s} {s}", .{ opt(args[1]), opt(args[2]) });
}

fn clearCalls() void {
    for (calls.items) |line| gpa.free(line);
    calls.clearAndFree(gpa);
    refused_call = null;
}

/// Composes what `factory` creates into a substitute assembly that records each call, and returns the code.
fn testCompose(factory: *const fn (?*Handle) callconv(.c) abi_result.c.ke_result) !abi_result.c.ke_result {
    var a_sub: zsub.For(Assembly) = undefined;
    try a_sub.init();
    defer a_sub.deinit();
    _ = a_sub.when(.add_instance).does(addInstanceRecorded);
    _ = a_sub.when(.bind).does(bindRecorded);
    _ = a_sub.when(.order).does(orderRecorded);
    _ = a_sub.when(.set_default).does(defaultRecorded);
    var h: Handle = undefined;
    try R.check(factory(&h));
    defer h.destroy.?(h.ref);
    return h.ref.?.compose.?(h.ref, a_sub.api());
}

fn indexOf(line: []const u8) ?usize {
    for (calls.items, 0..) |c, i| if (std.mem.eql(u8, c, line)) return i;
    return null;
}

fn countStarting(prefix: []const u8) usize {
    var n: usize = 0;
    for (calls.items) |c| n += @intFromBool(std.mem.startsWith(u8, c, prefix));
    return n;
}

test "a template adds every instance before any binding, and the defaults last" {
    defer clearCalls();
    try std.testing.expectEqual(R.ok, try testCompose(ke_composition_template_runtime_create));
    try std.testing.expectEqual(runtime.instances.len, countStarting("instance "));
    try std.testing.expectEqualStrings("instance job job_system_enki job", calls.items[0]);
    try std.testing.expectEqualStrings("default ke_ecs world", calls.items[calls.items.len - 1]);
    const last_instance = indexOf("instance scene_files scene_files scene_files").?;
    try std.testing.expectEqual(runtime.instances.len - 1, last_instance);
    try std.testing.expect(indexOf("bind layout startup startup").? > last_instance);
}

test "an order of n instances is written as n - 1 pairs" {
    defer clearCalls();
    try std.testing.expectEqual(R.ok, try testCompose(ke_composition_template_runtime_create));
    try std.testing.expectEqual(@as(usize, 7), countStarting("order layout - "));
    try std.testing.expect(indexOf("order layout - startup pre_update") != null);
    try std.testing.expect(indexOf("order layout - post_update shutdown") != null);
}

test "the render template extends the layout of the runtime template without declaring it, and has no window, target or runner" {
    defer clearCalls();
    try std.testing.expectEqual(R.ok, try testCompose(ke_composition_template_render_create));
    try std.testing.expectEqual(@as(usize, 0), countStarting("instance layout "));
    try std.testing.expect(indexOf("bind layout every_tick render_submit") != null);
    try std.testing.expect(indexOf("order layout - render_submit shutdown") != null);
    try std.testing.expect(indexOf("instance device gpu_device_webgpu device") != null);
    try std.testing.expectEqual(@as(usize, 0), countStarting("instance window "));
    try std.testing.expectEqual(@as(usize, 0), countStarting("instance target "));
    try std.testing.expectEqual(@as(usize, 0), countStarting("instance runner "));
    try std.testing.expectEqual(@as(usize, 0), countStarting("instance audio_"));
    try std.testing.expectEqual(@as(usize, 0), countStarting("default "));
}

test "the audio template adds the audio device, the mixer and the sources" {
    defer clearCalls();
    try std.testing.expectEqual(R.ok, try testCompose(ke_composition_template_audio_create));
    try std.testing.expectEqual(@as(usize, 3), countStarting("instance "));
    try std.testing.expect(indexOf("instance audio_device audio_device_miniaudio audio_device") != null);
    try std.testing.expect(indexOf("instance audio_mixer audio_mixer_miniaudio -") != null);
    try std.testing.expect(indexOf("bind audio_sources post_update post_update") != null);
}

test "the desktop template is the runtime, render and audio templates plus the window, its target and its runner" {
    defer clearCalls();
    try std.testing.expectEqual(R.ok, try testCompose(ke_composition_template_desktop_create));
    try std.testing.expectEqual(runtime.instances.len + render.instances.len - 1 + audio.instances.len + 3, countStarting("instance "));
    try std.testing.expect(indexOf("instance job job_system_enki job") != null);
    try std.testing.expect(indexOf("instance device gpu_device_webgpu device") != null);
    try std.testing.expect(indexOf("instance audio_sources audio_sources audio_sources") != null);
    try std.testing.expect(indexOf("instance window window_glfw window") != null);
    try std.testing.expect(indexOf("instance target gpu_render_target_webgpu_window target") != null);
    try std.testing.expect(indexOf("instance runner runner_window -") != null);
    try std.testing.expect(indexOf("instance job job_system_enki job").? < indexOf("instance window window_glfw window").?);
    try std.testing.expect(indexOf("default ke_ecs world") != null);
}

test "the physics2d template adds the world and the bodies" {
    defer clearCalls();
    try std.testing.expectEqual(R.ok, try testCompose(ke_composition_template_physics2d_create));
    try std.testing.expectEqual(@as(usize, 2), countStarting("instance "));
    try std.testing.expect(indexOf("bind bodies fixed_post_update fixed_post_update") != null);
}

test "a call the assembly refuses stops the composition with its code, and the calls before it stay" {
    defer clearCalls();
    refused_call = "instance io io_std io";
    try std.testing.expectError(error.NotFound, R.check(try testCompose(ke_composition_template_runtime_create)));
    try std.testing.expectEqual(@as(usize, 2), calls.items.len);
}

test "null arguments are refused" {
    try std.testing.expectError(error.InvalidArgument, R.check(ke_composition_template_runtime_create(null)));
    try std.testing.expectError(error.InvalidArgument, R.check(ke_composition_template_desktop_create(null)));
    try std.testing.expectError(error.InvalidArgument, R.check(ke_composition_template_render_create(null)));
    try std.testing.expectError(error.InvalidArgument, R.check(ke_composition_template_audio_create(null)));
    try std.testing.expectError(error.InvalidArgument, R.check(ke_composition_template_physics2d_create(null)));
    var h: Handle = undefined;
    try R.check(ke_composition_template_runtime_create(&h));
    defer h.destroy.?(h.ref);
    var assembly = std.mem.zeroes(Assembly);
    try std.testing.expectError(error.InvalidArgument, R.check(h.ref.?.compose.?(null, &assembly)));
    try std.testing.expectError(error.InvalidArgument, R.check(h.ref.?.compose.?(h.ref, null)));
}

test "composing and clearing the recorded calls leaves no block allocated" {
    _ = try testCompose(ke_composition_template_runtime_create);
    _ = try testCompose(ke_composition_template_desktop_create);
    _ = try testCompose(ke_composition_template_render_create);
    _ = try testCompose(ke_composition_template_audio_create);
    _ = try testCompose(ke_composition_template_physics2d_create);
    clearCalls();
    try heap.expectNoLeaks();
}
