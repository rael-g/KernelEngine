using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum GpuStencilOp : uint
{
    Keep,
    Zero,
    Replace,
    Invert,
    IncrementClamp,
    DecrementClamp,
}
