using Std;

namespace Karnix.Sdk;

[Import("karnix/framework/node_types.h", "karnix/audio/node_types.h", "karnix/audio/audio_clips.h", "karnix/physics/node_types.h",
    "karnix/physics/shape_sets_2d.h",
    "karnix/render/ui/component_fields.h", "karnix/ecs/component_fields.h", "karnix/sdk/node.h",
    "karnix/sdk/host.h", "karnix/sdk/defaults.h",
    "karnix/assembly/templates/composition_template_audio_create.h",
    "karnix/assembly/templates/composition_template_desktop_create.h",
    "karnix/assembly/templates/composition_template_physics2d_create.h",
    "karnix/assembly/templates/composition_template_runtime_create.h",
    "karnix/async/enki/async_enki_parts.h", "karnix/audio/miniaudio/audio_miniaudio_parts.h",
    "karnix/audio/module/audio_module_parts.h", "karnix/audio/none/audio_none_parts.h",
    "karnix/ecs/ecs_flecs_parts.h", "karnix/framework/framework_parts.h",
    "karnix/input/default/input_default_parts.h", "karnix/io/std/io_std_parts.h", "karnix/io/inline/io_inline_parts.h",
    "karnix/diagnostics/none/diagnostics_none_parts.h",
    "karnix/job/enki/job_system_enki_parts.h", "karnix/physics/body2d/physics_body2d_parts.h",
    "karnix/physics/box2d/physics_2d_box2d_parts.h", "karnix/render/scene/render_scene_parts.h",
    "karnix/render/ui/render_ui_parts.h", "karnix/runner/headless/runner_headless_parts.h",
    "karnix/scheduler/scheduler_parts.h", "karnix/schedule/schedule_parts.h", "karnix/scheduling/runner.h",
    Only = ["ke_", "KE_"], Project = "Karnix")]
public static unsafe partial class Ke
{
    [CMacro("ke_rigidbody2d_node_with")] public static extern ke_node_with* Rigidbody2dNodeWith();
    [CMacro("ke_kinematic_body2d_node_with")] public static extern ke_node_with* KinematicBody2dNodeWith();
    [CMacro("ke_static_body2d_node_with")] public static extern ke_node_with* StaticBody2dNodeWith();
    [CMacro("_Alignof({T})")] public static extern nuint AlignOf<T>();
    [CMacro("offsetof({T}, {0})")] public static extern nuint OffsetOf<T>([Comptime] string field);
}
