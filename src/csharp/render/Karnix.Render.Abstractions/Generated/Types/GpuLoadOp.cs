using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum GpuLoadOp : uint
{
    Load,
    Clear,
    DontCare,
}
