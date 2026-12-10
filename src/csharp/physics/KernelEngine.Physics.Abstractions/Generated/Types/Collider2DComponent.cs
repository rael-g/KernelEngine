using System.Numerics;

using global::KernelEngine.Ecs;

namespace KernelEngine.Physics;

public partial struct Collider2DComponent
{
    public ShapeKind2d Kind;
    public System.Numerics.Vector2 HalfExtents;

    public float Radius;

    public float Density;

    public float Friction;

    public float Restitution;
    public uint Layer;
    public uint Mask;

    public bool Attached;
}
