using System.Numerics;

using global::Karnix.Ecs;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Ecs.Native;

public unsafe partial struct ke_ecs_query_desc
{
    [NativeTypeName("const ke_ecs_query_term *")]
    public global::Karnix.Ecs.EcsQueryTerm* terms;

    [NativeTypeName("uint32_t")]
    public uint term_count;

    [NativeTypeName("const ke_component_id *")]
    public global::Karnix.Ecs.ComponentId* with;

    [NativeTypeName("uint32_t")]
    public uint with_count;

    [NativeTypeName("const ke_component_id *")]
    public global::Karnix.Ecs.ComponentId* without;

    [NativeTypeName("uint32_t")]
    public uint without_count;

    public bool track_changes;
}
