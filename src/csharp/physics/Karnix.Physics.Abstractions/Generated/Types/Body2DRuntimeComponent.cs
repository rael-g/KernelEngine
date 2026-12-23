using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Physics;

public partial struct Body2DRuntimeComponent
{
    public Body2d Body;
    public ShapeSet2d Set;

    public bool Attached;
}
