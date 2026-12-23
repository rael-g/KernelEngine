using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Physics;

public enum ContactKind2d : uint
{
    Begin = 0,
    End = 1,
    Impact = 2,
}
