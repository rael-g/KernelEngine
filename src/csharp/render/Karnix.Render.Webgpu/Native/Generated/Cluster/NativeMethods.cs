using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Ecs;
using global::Karnix.Logger;
using global::Karnix.RenderGraph;

using Karnix.Part.Native;
using Karnix.Render.Frame.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Settings.Native;
using Karnix.View.Native;

namespace Karnix.Render.Webgpu.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_render_cluster", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_cluster_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_cluster_create([NativeTypeName("ke_render_service *")] Karnix.Render.Native.ke_render_service* service, [NativeTypeName("ke_gpu_device *")] Karnix.Render.Native.ke_gpu_device* device, [NativeTypeName("ke_render_frame *")] Karnix.Render.Frame.Native.ke_render_frame* frame, [NativeTypeName("ke_render_scene_resolve *")] Karnix.Render.Native.ke_render_scene_resolve* scene, [NativeTypeName("ke_render_camera *")] Karnix.Render.Native.ke_render_camera* camera, [NativeTypeName("ke_view_space *")] Karnix.View.Native.ke_view_space* view_space, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* render_prepare, [NativeTypeName("ke_schedule_set_id")] uint render_prepare_set, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* render_queue, [NativeTypeName("ke_schedule_set_id")] uint render_queue_set, [NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_pass);

    [DllImport("ke_render_cluster", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_cluster_set_log_callback", ExactSpelling = true)]
    public static extern void render_cluster_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_render_cluster", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_cluster_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* render_cluster_parts([NativeTypeName("size_t *")] nuint* out_count);
}
