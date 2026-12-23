using System.Numerics;

using global::Karnix.Render;
using global::Karnix.RenderGraph;

namespace Karnix.RenderGraph;

public enum RenderGraphLoad : uint
{
    Keep = 0,
    Clear = 1,
    DontCare = 2,
}
