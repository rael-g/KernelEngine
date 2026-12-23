using System.Numerics;

using global::Karnix.Render;
using global::Karnix.RenderGraph;

using Karnix.Completion.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;

namespace Karnix.RenderGraph.Native;

public unsafe partial struct ke_render_graph_pass_desc
{
    [NativeTypeName("const char *")]
    public sbyte* name;

    [NativeTypeName("ke_render_graph_pass_type")]
    public global::Karnix.RenderGraph.RenderGraphPassType type;

    [NativeTypeName("ke_render_graph_queue")]
    public global::Karnix.RenderGraph.RenderGraphQueue queue;

    [NativeTypeName("uint32_t")]
    public uint injection_point;

    public bool side_effect;

    [NativeTypeName("const ke_render_graph_use *")]
    public global::Karnix.RenderGraph.RenderGraphUse* uses;

    [NativeTypeName("uint32_t")]
    public uint use_count;

    [NativeTypeName("ke_render_graph_record_fn")]
    public delegate* unmanaged[Cdecl]<void*, ke_render_graph_ctx*, Karnix.Result.Native.Result> record;

    [NativeTypeName("ke_render_graph_condition_fn")]
    public delegate* unmanaged[Cdecl]<void*, bool> condition;

    [NativeTypeName("ke_render_graph_readback_fn")]
    public delegate* unmanaged[Cdecl]<void*, global::Karnix.RenderGraph.RenderGraphResource, void*, nuint, void> readback;

    public void* user;
}
