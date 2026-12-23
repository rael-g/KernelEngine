using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;
using global::Karnix.RenderGraph;

using Karnix.Part.Native;
using Karnix.RenderGraph.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Frame.Native;

public unsafe partial struct ke_render_frame_handle
{
    public ke_render_frame* @ref;

    [NativeTypeName("void (*)(ke_render_frame *)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, void> destroy;
}
