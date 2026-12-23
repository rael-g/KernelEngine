using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;
using global::Karnix.RenderGraph;

using Karnix.Part.Native;
using Karnix.Render.Native;
using Karnix.RenderGraph.Native;
using Karnix.Result.Native;

namespace Karnix.RenderGraph.Simple.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_render_graph_simple", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_graph_simple_set_log_callback", ExactSpelling = true)]
    public static extern void render_graph_simple_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_render_graph_simple", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_graph_simple_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_graph_simple_create([NativeTypeName("ke_gpu_device *")] Karnix.Render.Native.ke_gpu_device* device, [NativeTypeName("ke_render_graph_handle *")] Karnix.RenderGraph.Native.ke_render_graph_handle* out_graph);

    [DllImport("ke_render_graph_simple", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_graph_simple_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* render_graph_simple_parts([NativeTypeName("size_t *")] nuint* out_count);
}
