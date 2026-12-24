const std = @import("std");
const ke_build = @import("ke_build");

const libraries = [_][]const u8{
    "ke_async_enki",
    "ke_audio_miniaudio",
    "ke_audio_module",
    "ke_audio_none",
    "ke_diagnostics_none",
    "ke_diagnostics_physics",
    "ke_diagnostics_trace",
    "ke_ecs_flecs",
    "ke_extraction_default",
    "ke_framework",
    "ke_gpu_device_webgpu",
    "ke_input_default",
    "ke_io_std",
    "ke_job_system_enki",
    "ke_physics_2d_box2d",
    "ke_physics_body2d",
    "ke_render_binder_grouped",
    "ke_render_camera",
    "ke_render_debug_draw",
    "ke_render_deferred_lighting",
    "ke_render_forward",
    "ke_render_frame",
    "ke_render_gbuffer",
    "ke_render_graph_simple",
    "ke_render_scene",
    "ke_render_service",
    "ke_render_tonemap",
    "ke_render_ui",
    "ke_runner_window",
    "ke_schedule",
    "ke_scheduler",
    "ke_text_stb_truetype",
    "ke_view_space",
    "ke_window_glfw",
};

pub fn build(b: *std.Build) void {
    _ = ke_build.library(b, .{
        .name = "ke_sdk_defaults",
        .root = "src/sdk_defaults.zig",
        .abi = &.{ "abi_assembly", "abi_async_enki_factory", "abi_audio_miniaudio_factory", "abi_audio_module_factory", "abi_audio_none_factory", "abi_diagnostics_none_factory", "abi_diagnostics_physics_factory", "abi_diagnostics_trace_factory", "abi_ecs_flecs_factory", "abi_extraction_default_factory", "abi_framework_factory", "abi_gpu_device_webgpu_factory", "abi_input_default_factory", "abi_io_std_factory", "abi_job_system_enki_factory", "abi_part", "abi_physics_2d_box2d_factory", "abi_physics_body2d_factory", "abi_render_binder_grouped_factory", "abi_render_camera_factory", "abi_render_debug_draw_factory", "abi_render_deferred_lighting_factory", "abi_render_forward_factory", "abi_render_frame_factory", "abi_render_gbuffer_factory", "abi_render_graph_simple_factory", "abi_render_scene_factory", "abi_render_service_factory", "abi_render_tonemap_factory", "abi_render_ui_factory", "abi_result", "abi_runner_window_factory", "abi_schedule_factory", "abi_scheduler_factory", "abi_sdk_defaults_factory", "abi_text_stb_truetype_factory", "abi_view_space_factory", "abi_window_glfw_factory" },
        .packages = &.{.{ .name = "zsub", .dependency = "zsub", .module = "zsub" }},
        .third_party = linkLibraries,
        .tests = "Run the default parts unit tests",
    });
}

fn linkLibraries(b: *std.Build, modules: ke_build.Modules) void {
    const ke_lib_dir = b.option([]const u8, "ke-lib-dir", "dir holding the engine's built libraries") orelse @panic("-Dke-lib-dir required");
    for (modules.all(b)) |mod| {
        mod.addLibraryPath(.{ .cwd_relative = ke_lib_dir });
        for (libraries) |library| mod.linkSystemLibrary(library, .{});
        mod.addRPathSpecial("$ORIGIN");
    }
    for (modules.tests) |mod| mod.addRPath(.{ .cwd_relative = ke_lib_dir });
}
