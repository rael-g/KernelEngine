using System.Numerics;

using global::KernelEngine.Ecs;

namespace KernelEngine.Physics;

public partial struct CollisionFilter2d
{
    public uint Layer;
    public uint Mask;
}
