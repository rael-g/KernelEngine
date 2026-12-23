using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public partial struct SpotLight
{
    public System.Numerics.Vector3 Direction;
    public System.Numerics.Vector3 Color;

    public float Intensity;

    public float Range;

    public float InnerAngle;

    public float OuterAngle;
}
