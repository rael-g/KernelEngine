using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Ecs;
using global::Karnix.Logger;
using global::Karnix.RenderGraph;

using Karnix.Ecs.Native;
using Karnix.Part.Native;
using Karnix.Render.Frame.Native;
using Karnix.Render.Native;
using Karnix.RenderGraph.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Settings.Native;

namespace Karnix.Render.Webgpu.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_render_frame", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_frame_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_frame_create([NativeTypeName("ke_ecs *")] Karnix.Ecs.Native.ke_ecs* ecs, [NativeTypeName("ke_render_graph *")] Karnix.RenderGraph.Native.ke_render_graph* graph, [NativeTypeName("ke_render_service *")] Karnix.Render.Native.ke_render_service* service, [NativeTypeName("ke_render_camera *")] Karnix.Render.Native.ke_render_camera* camera, [NativeTypeName("ke_render_scene_resolve *")] Karnix.Render.Native.ke_render_scene_resolve* scene, [NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, [NativeTypeName("ke_render_frame_handle *")] Karnix.Render.Frame.Native.ke_render_frame_handle* out_frame);

    [DllImport("ke_render_frame", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_frame_systems_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_frame_systems_create([NativeTypeName("ke_render_frame *")] Karnix.Render.Frame.Native.ke_render_frame* frame, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* render_begin, [NativeTypeName("ke_schedule_set_id")] uint render_begin_set, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* render_submit, [NativeTypeName("ke_schedule_set_id")] uint render_submit_set, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_systems);

    [DllImport("ke_render_frame", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_frame_set_log_callback", ExactSpelling = true)]
    public static extern void render_frame_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
