//! The list of the default desktop engine: the parts of every library it is made of, added to a host's assembly.

const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_sdk_defaults").logFn };

pub const _DllMainCRTStartup = @import("dll_entry")._DllMainCRTStartup;

const abi_assembly = @import("abi_assembly");
const abi_part = @import("abi_part");
const abi_result = @import("abi_result");

const R = @import("result").Result(.{});
const log = std.log.scoped(.sdk_defaults);

const Library = struct { name: []const u8, parts: *const fn (?*usize) callconv(.c) ?[*]const abi_part.c.ke_part };

fn library(comptime package: type, comptime name: []const u8) Library {
    return .{ .name = name, .parts = @ptrCast(&@field(package.c, name ++ "_parts")) };
}

const libraries = [_]Library{
    library(@import("abi_diagnostics_none_factory"), "ke_diagnostics_none"),
    library(@import("abi_diagnostics_trace_factory"), "ke_diagnostics_trace"),
    library(@import("abi_diagnostics_physics_factory"), "ke_diagnostics_physics"),
    library(@import("abi_job_system_enki_factory"), "ke_job_system_enki"),
    library(@import("abi_async_enki_factory"), "ke_async_enki"),
    library(@import("abi_io_std_factory"), "ke_io_std"),
    library(@import("abi_input_default_factory"), "ke_input_default"),
    library(@import("abi_ecs_flecs_factory"), "ke_ecs_flecs"),
    library(@import("abi_schedule_factory"), "ke_schedule"),
    library(@import("abi_scheduler_factory"), "ke_scheduler"),
    library(@import("abi_framework_factory"), "ke_framework"),
    library(@import("abi_physics_2d_box2d_factory"), "ke_physics_2d_box2d"),
    library(@import("abi_physics_body2d_factory"), "ke_physics_body2d"),
    library(@import("abi_extraction_default_factory"), "ke_extraction_default"),
    library(@import("abi_window_glfw_factory"), "ke_window_glfw"),
    library(@import("abi_gpu_device_webgpu_factory"), "ke_gpu_device_webgpu"),
    library(@import("abi_render_binder_grouped_factory"), "ke_render_binder_grouped"),
    library(@import("abi_render_service_factory"), "ke_render_service"),
    library(@import("abi_render_graph_simple_factory"), "ke_render_graph_simple"),
    library(@import("abi_view_space_factory"), "ke_view_space"),
    library(@import("abi_render_camera_factory"), "ke_render_camera"),
    library(@import("abi_render_scene_factory"), "ke_render_scene"),
    library(@import("abi_render_frame_factory"), "ke_render_frame"),
    library(@import("abi_render_gbuffer_factory"), "ke_render_gbuffer"),
    library(@import("abi_render_deferred_lighting_factory"), "ke_render_deferred_lighting"),
    library(@import("abi_render_forward_factory"), "ke_render_forward"),
    library(@import("abi_render_tonemap_factory"), "ke_render_tonemap"),
    library(@import("abi_render_debug_draw_factory"), "ke_render_debug_draw"),
    library(@import("abi_render_ui_factory"), "ke_render_ui"),
    library(@import("abi_text_stb_truetype_factory"), "ke_text_stb_truetype"),
    library(@import("abi_audio_miniaudio_factory"), "ke_audio_miniaudio"),
    library(@import("abi_audio_module_factory"), "ke_audio_module"),
    library(@import("abi_audio_none_factory"), "ke_audio_none"),
    library(@import("abi_runner_window_factory"), "ke_runner_window"),
};

fn addAll(assembly: *abi_assembly.c.ke_assembly, list: []const Library) abi_result.c.ke_result {
    for (list) |each| {
        var count: usize = 0;
        const parts = each.parts(&count) orelse continue;
        for (parts[0..count]) |*part| {
            const added = assembly.add_part.?(assembly, part);
            if (added == R.ok) continue;
            log.warn("the assembly refused the part {s} of {s}", .{ part.name.?, each.name });
            return added;
        }
    }
    return R.ok;
}

/// The function declared in defaults.h.
export fn ke_sdk_default_parts(assembly: ?*abi_assembly.c.ke_assembly) callconv(.c) abi_result.c.ke_result {
    return addAll(assembly orelse return R.code(error.InvalidArgument), &libraries);
}

const testing = std.testing;
const zsub = @import("zsub");

const Fake = struct {
    const two = [_]abi_part.c.ke_part{ .{ .name = "first" }, .{ .name = "second" } };
    const one = [_]abi_part.c.ke_part{.{ .name = "third" }};

    fn pair(count: ?*usize) callconv(.c) ?[*]const abi_part.c.ke_part {
        count.?.* = two.len;
        return &two;
    }

    fn single(count: ?*usize) callconv(.c) ?[*]const abi_part.c.ke_part {
        count.?.* = one.len;
        return &one;
    }

    const list = [_]Library{ .{ .name = "pair", .parts = pair }, .{ .name = "single", .parts = single } };
};

test "every part of every library is added" {
    var assembly: zsub.For(abi_assembly.c.ke_assembly) = undefined;
    try assembly.init();
    defer assembly.deinit();
    _ = assembly.when(.add_part).returns(R.ok);
    try R.check(addAll(assembly.api(), &Fake.list));
    try assembly.received(.add_part).times(3);
}

test "a refused part stops the list and its code is returned" {
    var assembly: zsub.For(abi_assembly.c.ke_assembly) = undefined;
    try assembly.init();
    defer assembly.deinit();
    _ = assembly.when(.add_part).returns(R.code(error.NotSupported));
    try testing.expectEqual(R.code(error.NotSupported), addAll(assembly.api(), &Fake.list));
    try assembly.received(.add_part).times(1);
}

test "a null assembly is refused" {
    try testing.expectEqual(R.code(error.InvalidArgument), ke_sdk_default_parts(null));
}
