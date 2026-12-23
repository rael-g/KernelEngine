using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum RenderBindingHintFlags : uint
{
    Depth = 0x1U,
    DynamicOffset = 0x2U,
}
