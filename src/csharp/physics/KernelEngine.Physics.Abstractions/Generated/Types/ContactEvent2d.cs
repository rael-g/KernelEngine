using System.Numerics;

using global::KernelEngine.Ecs;

namespace KernelEngine.Physics;

public partial struct ContactEvent2d
{
    public ContactKind2d Kind;
    public Body2d BodyA;
    public Body2d BodyB;
    public System.Numerics.Vector2 Normal;

    public float ApproachSpeed;
}
