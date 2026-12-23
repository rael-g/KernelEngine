using System.Numerics;

using global::Karnix.Render;
using global::Karnix.RenderGraph;

using Karnix.Completion.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;

namespace Karnix.RenderGraph.Native;

public unsafe partial struct ke_render_graph_handle
{
    public ke_render_graph* @ref;

    [NativeTypeName("void (*)(ke_render_graph *)")]
    public delegate* unmanaged[Cdecl]<ke_render_graph*, void> destroy;
}
