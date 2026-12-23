using System.Numerics;

using global::Karnix.Render;
using global::Karnix.RenderGraph;

namespace Karnix.RenderGraph;

public enum RenderGraphResourceKind : uint
{
    Texture = 0,
    Buffer = 1,
    Token = 2,
    AccelerationStructure = 3,
}
