using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Ecs;
using global::Karnix.Framework.Nodes;
using global::Karnix.Logger;
using global::Karnix.Render;
using global::Karnix.RenderGraph;
using global::Karnix.Text;

using Karnix.Ecs.Native;
using Karnix.Extraction.Native;
using Karnix.Framework.Nodes.Native;
using Karnix.Part.Native;
using Karnix.Render.Frame.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;

namespace Karnix.Render.Webgpu.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_render_ui", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_ui_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_ui_create([NativeTypeName("ke_ecs *")] Karnix.Ecs.Native.ke_ecs* main, [NativeTypeName("ke_ecs *")] Karnix.Ecs.Native.ke_ecs* render, [NativeTypeName("ke_extraction *")] Karnix.Extraction.Native.ke_extraction* extraction, [NativeTypeName("ke_render_service *")] Karnix.Render.Native.ke_render_service* service, [NativeTypeName("ke_gpu_device *")] Karnix.Render.Native.ke_gpu_device* device, [NativeTypeName("ke_render_frame *")] Karnix.Render.Frame.Native.ke_render_frame* frame, ke_render_ui_handle* out_ui);

    [DllImport("ke_render_ui", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_ui_systems_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_ui_systems_create(ke_render_ui* ui, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* render_prepare, [NativeTypeName("ke_schedule_set_id")] uint render_prepare_set, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* render_queue, [NativeTypeName("ke_schedule_set_id")] uint render_queue_set, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_systems);

    [DllImport("ke_render_ui", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_ui_set_log_callback", ExactSpelling = true)]
    public static extern void render_ui_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_render_ui", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_ui_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* render_ui_parts([NativeTypeName("size_t *")] nuint* out_count);

    [DllImport("ke_render_ui", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_ui_nodes_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result ui_nodes_create([NativeTypeName("ke_node_types *")] Karnix.Framework.Nodes.Native.ke_node_types* types, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_owner);
}
