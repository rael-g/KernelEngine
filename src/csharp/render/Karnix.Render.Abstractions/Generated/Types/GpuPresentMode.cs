using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum GpuPresentMode : uint
{
    Fifo = 0,
    Mailbox = 1,
    Immediate = 2,
}
