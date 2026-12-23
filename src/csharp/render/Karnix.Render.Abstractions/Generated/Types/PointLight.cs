using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public partial struct PointLight
{
    public System.Numerics.Vector3 Color;

    public float Intensity;

    public float Radius;
}
