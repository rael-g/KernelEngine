using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Ecs;

public enum EcsAccess : uint
{
    Read = 1 << 0,
    Write = 1 << 1,
}
