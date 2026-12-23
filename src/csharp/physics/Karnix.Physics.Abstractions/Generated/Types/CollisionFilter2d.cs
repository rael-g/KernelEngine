using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Physics;

public partial struct CollisionFilter2d
{
    public uint Layer;
    public uint Mask;
}
