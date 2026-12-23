using System.Numerics;

using global::Karnix.Render;
using global::Karnix.RenderGraph;

using Karnix.Completion.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;

namespace Karnix.RenderGraph.Native;

public unsafe partial struct ke_render_graph_ctx
{
    public void* handle;

    [NativeTypeName("ke_gpu_command_encoder *(*)(ke_render_graph_ctx *)")]
    public delegate* unmanaged[Cdecl]<ke_render_graph_ctx*, Karnix.Render.Native.ke_gpu_command_encoder*> encoder;

    [NativeTypeName("ke_gpu_render_pass *(*)(ke_render_graph_ctx *)")]
    public delegate* unmanaged[Cdecl]<ke_render_graph_ctx*, Karnix.Render.Native.ke_gpu_render_pass*> render_pass;

    [NativeTypeName("ke_gpu_compute_pass *(*)(ke_render_graph_ctx *)")]
    public delegate* unmanaged[Cdecl]<ke_render_graph_ctx*, Karnix.Render.Native.ke_gpu_compute_pass*> compute_pass;

    [NativeTypeName("ke_gpu_texture (*)(ke_render_graph_ctx *, ke_render_graph_resource)")]
    public delegate* unmanaged[Cdecl]<ke_render_graph_ctx*, global::Karnix.RenderGraph.RenderGraphResource, ulong> texture;

    [NativeTypeName("ke_gpu_texture_view (*)(ke_render_graph_ctx *, ke_render_graph_resource)")]
    public delegate* unmanaged[Cdecl]<ke_render_graph_ctx*, global::Karnix.RenderGraph.RenderGraphResource, ulong> texture_view;

    [NativeTypeName("ke_gpu_buffer (*)(ke_render_graph_ctx *, ke_render_graph_resource)")]
    public delegate* unmanaged[Cdecl]<ke_render_graph_ctx*, global::Karnix.RenderGraph.RenderGraphResource, ulong> buffer;

    [NativeTypeName("uint64_t (*)(ke_render_graph_ctx *, ke_render_graph_resource)")]
    public delegate* unmanaged[Cdecl]<ke_render_graph_ctx*, global::Karnix.RenderGraph.RenderGraphResource, ulong> buffer_size;
}
