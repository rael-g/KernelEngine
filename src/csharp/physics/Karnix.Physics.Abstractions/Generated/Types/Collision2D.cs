using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Physics;

public partial struct Collision2D
{
    public global::Karnix.Ecs.Entity Other;
    public System.Numerics.Vector2 Normal;
    public System.Numerics.Vector2 RelativeVelocity;
}
