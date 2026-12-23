using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Ecs;
using global::Karnix.Framework.Nodes;

using Karnix.Ecs.Native;
using Karnix.Extraction.Native;
using Karnix.Framework.Nodes.Native;
using Karnix.Part.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;

namespace Karnix.Render.Webgpu.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_render_scene", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_scene_resolve_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_scene_resolve_create([NativeTypeName("ke_ecs *")] Karnix.Ecs.Native.ke_ecs* main, [NativeTypeName("ke_ecs *")] Karnix.Ecs.Native.ke_ecs* render, [NativeTypeName("ke_extraction *")] Karnix.Extraction.Native.ke_extraction* extraction, [NativeTypeName("ke_render_service *")] Karnix.Render.Native.ke_render_service* service, [NativeTypeName("ke_render_assets *")] Karnix.Render.Native.ke_render_assets* assets, [NativeTypeName("ke_render_scene_resolve_handle *")] Karnix.Render.Native.ke_render_scene_resolve_handle* out_resolve);

    [DllImport("ke_render_scene", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_scene_resolve_systems_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_scene_resolve_systems_create([NativeTypeName("ke_render_scene_resolve *")] Karnix.Render.Native.ke_render_scene_resolve* scene, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* update, [NativeTypeName("ke_schedule_set_id")] uint update_set, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* post_update, [NativeTypeName("ke_schedule_set_id")] uint post_update_set, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_systems);

    [DllImport("ke_render_scene", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_nodes_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_nodes_create([NativeTypeName("ke_node_types *")] Karnix.Framework.Nodes.Native.ke_node_types* types, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_owner);
}
