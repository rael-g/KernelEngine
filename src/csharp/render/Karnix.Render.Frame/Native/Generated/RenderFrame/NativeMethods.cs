using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Ecs;
using global::Karnix.Render;
using global::Karnix.RenderGraph;

using Karnix.Part.Native;
using Karnix.RenderGraph.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Frame.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_render_frame", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_frame_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* render_frame_parts([NativeTypeName("size_t *")] nuint* out_count);
}
