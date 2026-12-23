using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Ecs;

public partial struct EcsQueryTerm
{
    public global::Karnix.Ecs.ComponentId Component;
    public EcsAccess Access;
}
