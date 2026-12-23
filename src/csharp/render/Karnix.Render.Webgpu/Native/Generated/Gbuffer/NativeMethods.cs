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

namespace Karnix.Render.Webgpu.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_render_gbuffer", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_gbuffer_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_gbuffer_create([NativeTypeName("ke_render_service *")] Karnix.Render.Native.ke_render_service* service, [NativeTypeName("ke_gpu_device *")] Karnix.Render.Native.ke_gpu_device* device, [NativeTypeName("ke_render_frame *")] Karnix.Render.Frame.Native.ke_render_frame* frame, [NativeTypeName("ke_render_scene_resolve *")] Karnix.Render.Native.ke_render_scene_resolve* scene, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* render_prepare, [NativeTypeName("ke_schedule_set_id")] uint render_prepare_set, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* render_queue, [NativeTypeName("ke_schedule_set_id")] uint render_queue_set, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_pass);

    [DllImport("ke_render_gbuffer", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_gbuffer_set_log_callback", ExactSpelling = true)]
    public static extern void render_gbuffer_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_render_gbuffer", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_gbuffer_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* render_gbuffer_parts([NativeTypeName("size_t *")] nuint* out_count);
}
