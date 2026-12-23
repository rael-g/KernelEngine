using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum GpuPrimitiveTopology : uint
{
    TriangleList,
    TriangleStrip,
    LineList,
    LineStrip,
    PointList,
}
