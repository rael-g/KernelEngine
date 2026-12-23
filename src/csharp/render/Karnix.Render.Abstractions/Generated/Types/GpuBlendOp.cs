using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum GpuBlendOp : uint
{
    Add,
    Subtract,
    ReverseSubtract,
    Min,
    Max,
}
