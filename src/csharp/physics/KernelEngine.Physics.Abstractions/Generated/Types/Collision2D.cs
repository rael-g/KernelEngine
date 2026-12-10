using System.Numerics;

using global::KernelEngine.Ecs;

namespace KernelEngine.Physics;

public partial struct Collision2D
{
    public global::KernelEngine.Ecs.Entity Other;
    public System.Numerics.Vector2 Normal;
    public System.Numerics.Vector2 RelativeVelocity;
}
