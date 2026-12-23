using System.Numerics;

using global::Karnix.Render;
using global::Karnix.RenderGraph;

namespace Karnix.RenderGraph;

public enum RenderGraphPassType : uint
{
    Raster = 0,
    Compute = 1,
    Copy = 2,
}
