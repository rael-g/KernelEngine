using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.RenderGraph;

namespace Karnix.Render.Frame;

public enum PartCardinality : uint
{
    One = 1,
    Optional = 2,
    Many = 3,
}
