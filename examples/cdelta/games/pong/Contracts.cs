using Std;

[Import("kernel_engine/framework/node_types.h", "kernel_engine/audio/node_types.h", "kernel_engine/physics/node_types.h",
    "kernel_engine/render/ui/component_fields.h", "kernel_engine/ecs/component_fields.h", "kernel_engine/sdk/node.h",
    "kernel_engine/sdk/paths.h", "kernel_engine/sdk/defaults.h", "kernel_engine/assembly/default/assembly_default_create.h",
    "kernel_engine/assembly/templates/composition_template_audio_create.h",
    "kernel_engine/assembly/templates/composition_template_desktop_create.h",
    "kernel_engine/assembly/templates/composition_template_physics2d_create.h",
    "kernel_engine/assembly/templates/composition_template_runtime_create.h",
    "kernel_engine/async/enki/async_enki_parts.h", "kernel_engine/audio/miniaudio/audio_miniaudio_parts.h",
    "kernel_engine/audio/module/audio_module_parts.h", "kernel_engine/configuration/configuration_create.h",
    "kernel_engine/configuration/toml/configuration_toml.h", "kernel_engine/ecs/ecs_flecs_parts.h",
    "kernel_engine/file_system/std/file_system_std_create.h", "kernel_engine/framework/framework_parts.h",
    "kernel_engine/input/default/input_default_parts.h", "kernel_engine/io/std/io_std_parts.h",
    "kernel_engine/job/enki/job_system_enki_parts.h", "kernel_engine/physics/body2d/physics_body2d_parts.h",
    "kernel_engine/physics/box2d/physics_2d_box2d_parts.h", "kernel_engine/render/scene/render_scene_parts.h",
    "kernel_engine/render/ui/render_ui_parts.h", "kernel_engine/runner/headless/runner_headless_parts.h",
    "kernel_engine/scheduler/scheduler_parts.h", "kernel_engine/schedule/schedule_parts.h", "kernel_engine/scheduling/runner.h",
    Only = ["ke_", "KE_"], Project = "KernelEngine")]
internal static unsafe partial class Ke
{
    [CMacro("ke_sound_node_initial")] public static extern ke_sound_component SoundNodeInitial();
    [CMacro("ke_body2d_node_with")] public static extern ke_node_with* Body2dNodeWith();
    [CMacro("((uint32_t)(sizeof(ke_body2d_node_with) / sizeof(ke_body2d_node_with[0])))")] public static extern uint Body2dNodeWithCount();
    [CMacro("_Alignof({T})")] public static extern nuint AlignOf<T>();
    [CMacro("offsetof({T}, {0})")] public static extern nuint OffsetOf<T>([Comptime] string field);
}

[Import("stdlib.h", "math.h", "stddef.h", "stdio.h")]
internal static unsafe partial class C { }
