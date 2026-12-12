using System.Numerics;

using global::KernelEngine.Ecs;

namespace KernelEngine.Physics;

public unsafe partial struct Rigidbody2D
{
    public sbyte* Shapes;
    public uint CollisionLayer;
    public uint CollisionMask;
    public System.Numerics.Vector2 LinearVelocity;

    public float AngularVelocity;
    public System.Numerics.Vector2 Impulse;

    public float GravityScale;

    public float LinearDamping;

    public float AngularDamping;

    public bool FreezeRotation;
    public CollisionDetection2d CollisionDetection;
}
