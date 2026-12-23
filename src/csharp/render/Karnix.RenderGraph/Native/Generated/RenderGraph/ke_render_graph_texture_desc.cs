using System.Numerics;

using global::Karnix.Render;
using global::Karnix.RenderGraph;

using Karnix.Completion.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;

namespace Karnix.RenderGraph.Native;

public unsafe partial struct ke_render_graph_texture_desc
{
    [NativeTypeName("const char *")]
    public sbyte* name;

    [NativeTypeName("ke_gpu_texture_format")]
    public global::Karnix.Render.GpuTextureFormat format;

    [NativeTypeName("ke_render_graph_size_class")]
    public global::Karnix.RenderGraph.RenderGraphSizeClass size_class;

    [NativeTypeName("uint32_t")]
    public uint width;

    [NativeTypeName("uint32_t")]
    public uint height;

    public float scale_x;

    public float scale_y;

    [NativeTypeName("ke_render_graph_resource")]
    public global::Karnix.RenderGraph.RenderGraphResource relative_to;

    [NativeTypeName("uint32_t")]
    public uint mip_levels;

    [NativeTypeName("uint32_t")]
    public uint array_layers;

    [NativeTypeName("uint32_t")]
    public uint samples;

    public bool generate_mips;
}
