using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Physics;

public unsafe partial struct KinematicBody2D
{
    public sbyte* Shapes;
    public uint CollisionLayer;
    public uint CollisionMask;
    public System.Numerics.Vector2 LinearVelocity;

    public float AngularVelocity;
}
