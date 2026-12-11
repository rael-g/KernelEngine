using System.Numerics;
using System.Runtime.CompilerServices;

using global::KernelEngine.Ecs;

namespace KernelEngine.Physics;

public partial struct Rigidbody2DComponent
{
    public _ShapesBytes_e__FixedBuffer ShapesBytes;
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

    [InlineArray(64)]
    public partial struct _ShapesBytes_e__FixedBuffer
    {
        public sbyte e0;
    }
}
