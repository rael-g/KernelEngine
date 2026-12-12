using System.Numerics;

using global::KernelEngine.Ecs;

namespace KernelEngine.Physics;

public unsafe partial struct StaticBody2D
{
    public sbyte* Shapes;
    public uint CollisionLayer;
    public uint CollisionMask;
}
