using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public partial struct DirectionalLight
{
    public System.Numerics.Vector3 Direction;
    public System.Numerics.Vector3 Color;

    public float Intensity;
    public System.Numerics.Vector3 Ambient;
}
