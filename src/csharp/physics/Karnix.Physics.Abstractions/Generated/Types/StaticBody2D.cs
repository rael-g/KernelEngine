using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Physics;

public unsafe partial struct StaticBody2D
{
    public sbyte* Shapes;
    public uint CollisionLayer;
    public uint CollisionMask;
}
