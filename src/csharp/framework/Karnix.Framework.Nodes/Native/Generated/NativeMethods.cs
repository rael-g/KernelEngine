using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Common;
using global::Karnix.Ecs;
using global::Karnix.Framework.Nodes;

using Karnix.Asset.Native;
using Karnix.Ecs.Native;
using Karnix.Framework.Native;
using Karnix.Io.Native;
using Karnix.Job.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Scheduler.Native;
using Karnix.Settings.Native;

namespace Karnix.Framework.Nodes.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_framework", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_node_types_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result node_types_create([NativeTypeName("ke_scheduler *")] Karnix.Scheduler.Native.ke_scheduler* scheduler, [NativeTypeName("ke_ecs *")] Karnix.Ecs.Native.ke_ecs* ecs, [NativeTypeName("ke_scene_tree *")] Karnix.Framework.Native.ke_scene_tree* scene_tree, [NativeTypeName("ke_job_system *")] Karnix.Job.Native.ke_job_system* job_system, [NativeTypeName("ke_input_actions *")] Karnix.Framework.Native.ke_input_actions* input_actions, [NativeTypeName("ke_input_action_states *")] Karnix.Framework.Native.ke_input_action_states* input_action_states, ke_node_types_handle* out_types);

    [DllImport("ke_framework", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_node_types_systems_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result node_types_systems_create(ke_node_types* types, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* pre_update, [NativeTypeName("ke_schedule_set_id")] uint pre_update_set, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* fixed_update, [NativeTypeName("ke_schedule_set_id")] uint fixed_update_set, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* update, [NativeTypeName("ke_schedule_set_id")] uint update_set, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* post_update, [NativeTypeName("ke_schedule_set_id")] uint post_update_set, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_module);

    [DllImport("ke_framework", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_scene_files_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result scene_files_create([NativeTypeName("ke_ecs *")] Karnix.Ecs.Native.ke_ecs* ecs, ke_node_types* node_types, ke_nodes* nodes, [NativeTypeName("ke_asset_resolver *")] Karnix.Asset.Native.ke_asset_resolver* assets, [NativeTypeName("ke_io *")] Karnix.Io.Native.ke_io* io, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* first_scene, [NativeTypeName("ke_schedule_set_id")] uint first_scene_set, [NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, ke_scene_files_handle* out_files);

    [DllImport("ke_framework", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_spatial_nodes_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result spatial_nodes_create(ke_node_types* types, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_owner);
}
