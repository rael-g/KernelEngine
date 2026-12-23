using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;
using global::Karnix.RenderGraph;

using Karnix.Part.Native;
using Karnix.RenderGraph.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Frame.Native;

public unsafe partial struct ke_render_frame
{
    public void* handle;

    [NativeTypeName("ke_component_id (*)(struct ke_render_frame *)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, global::Karnix.Ecs.ComponentId> frame_cid;

    [NativeTypeName("ke_render_graph *(*)(struct ke_render_frame *)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, Karnix.RenderGraph.Native.ke_render_graph*> graph;

    [NativeTypeName("bool (*)(struct ke_render_frame *)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, bool> live;

    [NativeTypeName("ke_render_graph_resource (*)(struct ke_render_frame *)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, global::Karnix.RenderGraph.RenderGraphResource> color;

    [NativeTypeName("ke_render_graph_resource (*)(struct ke_render_frame *)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, global::Karnix.RenderGraph.RenderGraphResource> depth;

    [NativeTypeName("ke_render_graph_resource (*)(struct ke_render_frame *)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, global::Karnix.RenderGraph.RenderGraphResource> output;

    [NativeTypeName("void (*)(struct ke_render_frame *)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, void> claim_output;

    [NativeTypeName("ke_result (*)(struct ke_render_frame *, const char *, ke_render_graph_resource)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, sbyte*, global::Karnix.RenderGraph.RenderGraphResource, Karnix.Result.Native.Result> publish;

    [NativeTypeName("ke_render_graph_resource (*)(struct ke_render_frame *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, sbyte*, global::Karnix.RenderGraph.RenderGraphResource> find;

    [NativeTypeName("ke_gpu_texture_format (*)(struct ke_render_frame *)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, global::Karnix.Render.GpuTextureFormat> color_format;

    [NativeTypeName("ke_gpu_texture_format (*)(struct ke_render_frame *)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, global::Karnix.Render.GpuTextureFormat> depth_format;

    [NativeTypeName("ke_gpu_texture_format (*)(struct ke_render_frame *)")]
    public delegate* unmanaged[Cdecl]<ke_render_frame*, global::Karnix.Render.GpuTextureFormat> output_format;
}
