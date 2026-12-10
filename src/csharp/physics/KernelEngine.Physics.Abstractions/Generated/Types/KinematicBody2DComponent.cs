using System.Numerics;
using System.Runtime.CompilerServices;

using global::KernelEngine.Ecs;

namespace KernelEngine.Physics;

public partial struct KinematicBody2DComponent
{
    public _ShapesBytes_e__FixedBuffer ShapesBytes;
    public uint CollisionLayer;
    public uint CollisionMask;
    public System.Numerics.Vector2 LinearVelocity;

    public float AngularVelocity;

    [InlineArray(64)]
    public partial struct _ShapesBytes_e__FixedBuffer
    {
        public sbyte e0;
    }
}
