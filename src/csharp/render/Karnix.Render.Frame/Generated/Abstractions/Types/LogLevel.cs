using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.RenderGraph;

namespace Karnix.Render.Frame;

public enum LogLevel : uint
{
    Trace = 0,
    Debug = 1,
    Info = 2,
    Warning = 3,
    Error = 4,
    Critical = 5,
}
