using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum GpuBlendFactor : uint
{
    Zero,
    One,
    SrcAlpha,
    OneMinusSrcAlpha,
    DstAlpha,
    OneMinusDstAlpha,
    SrcColor,
    OneMinusSrcColor,
    DstColor,
    OneMinusDstColor,
}
