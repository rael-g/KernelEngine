using System.Numerics;

using global::KernelEngine.Ecs;

namespace KernelEngine.Physics;

public enum CollisionDetection2d : uint
{
    Discrete = 0,
    Continuous = 1,
}
