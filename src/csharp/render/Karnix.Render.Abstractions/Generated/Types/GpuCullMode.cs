using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum GpuCullMode : uint
{
    None,
    Front,
    Back,
}
