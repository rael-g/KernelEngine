using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum GpuCompareFunction : uint
{
    Undefined = 0,
    Never,
    Less,
    Equal,
    LessEqual,
    Greater,
    NotEqual,
    GreaterEqual,
    Always,
}
