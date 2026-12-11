using System.Numerics;

using global::KernelEngine.Ecs;

namespace KernelEngine.Physics;

public enum ContactKind2d : uint
{
    Begin = 0,
    End = 1,
    Impact = 2,
}
