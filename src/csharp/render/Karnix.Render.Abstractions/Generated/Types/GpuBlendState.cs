using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public partial struct GpuBlendState
{
    public bool BlendEnabled;
    public GpuBlendFactor SrcColor;
    public GpuBlendFactor DstColor;
    public GpuBlendOp ColorOp;
    public GpuBlendFactor SrcAlpha;
    public GpuBlendFactor DstAlpha;
    public GpuBlendOp AlphaOp;
    public byte WriteMask;
}
