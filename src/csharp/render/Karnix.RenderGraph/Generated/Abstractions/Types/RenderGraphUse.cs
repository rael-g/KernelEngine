using System.Numerics;
using System.Runtime.CompilerServices;

using global::Karnix.Render;
using global::Karnix.RenderGraph;

namespace Karnix.RenderGraph;

public partial struct RenderGraphUse
{
    public global::Karnix.RenderGraph.RenderGraphResource Resource;
    public RenderGraphUsage Usage;
    public uint BaseMip;
    public uint MipCount;
    public uint BaseLayer;
    public uint LayerCount;
    public global::Karnix.Render.GpuTextureFormat ViewFormat;
    public RenderGraphLoad Load;
    public _ClearColor_e__FixedBuffer ClearColor;

    public float ClearDepth;
    public uint ClearStencil;

    [InlineArray(4)]
    public partial struct _ClearColor_e__FixedBuffer
    {
        public float e0;
    }
}
