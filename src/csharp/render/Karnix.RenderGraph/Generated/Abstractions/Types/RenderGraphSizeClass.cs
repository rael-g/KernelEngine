using System.Numerics;

using global::Karnix.Render;
using global::Karnix.RenderGraph;

namespace Karnix.RenderGraph;

public enum RenderGraphSizeClass : uint
{
    Absolute = 0,
    OutputRelative = 1,
    ResourceRelative = 2,
}
