using System.Numerics;

using global::Karnix.Render;
using global::Karnix.RenderGraph;

namespace Karnix.RenderGraph;

public enum RenderGraphQueue : uint
{
    Graphics = 0,
    AsyncCompute = 1,
    Transfer = 2,
}
