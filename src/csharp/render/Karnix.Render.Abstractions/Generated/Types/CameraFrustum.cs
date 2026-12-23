using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public partial struct CameraFrustum
{
    public float TanHalfFovY;

    public float Aspect;

    public float NearPlane;

    public float FarPlane;
}
