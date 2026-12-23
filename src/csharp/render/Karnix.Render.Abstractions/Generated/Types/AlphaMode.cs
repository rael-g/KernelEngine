using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum AlphaMode : uint
{
    Opaque,
    Mask,
    Blend,
}
