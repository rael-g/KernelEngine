using System.Numerics;

using global::Karnix.Render;
using global::Karnix.RenderGraph;

using Karnix.Completion.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;

namespace Karnix.RenderGraph.Native;

public unsafe partial struct ke_render_graph_buffer_desc
{
    [NativeTypeName("const char *")]
    public sbyte* name;

    [NativeTypeName("uint64_t")]
    public ulong size;
}
