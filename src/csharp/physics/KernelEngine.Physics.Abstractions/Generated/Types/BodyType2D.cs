using System.Numerics;

using global::KernelEngine.Ecs;

namespace KernelEngine.Physics;

public enum BodyType2D : uint
{
    Static = 0,
    Kinematic = 1,
    Dynamic = 2,
}
