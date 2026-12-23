using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum GpuAddressMode : uint
{
    Repeat,
    MirroredRepeat,
    ClampToEdge,
    ClampToBorder,
}
