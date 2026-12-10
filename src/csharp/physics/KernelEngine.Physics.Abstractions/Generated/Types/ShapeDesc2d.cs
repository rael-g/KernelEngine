using System.Numerics;

using global::KernelEngine.Ecs;

namespace KernelEngine.Physics;

public partial struct ShapeDesc2d
{
    public ShapeKind2d Kind;
    public System.Numerics.Vector2 HalfExtents;

    public float Radius;
    public System.Numerics.Vector2 Offset;

    public float Angle;

    public float Friction;

    public float Bounciness;

    public float Density;
}
