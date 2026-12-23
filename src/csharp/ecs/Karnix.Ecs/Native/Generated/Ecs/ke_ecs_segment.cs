using System.Numerics;

using global::Karnix.Ecs;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Ecs.Native;

public unsafe partial struct ke_ecs_segment
{
    [NativeTypeName("const ke_entity *")]
    public global::Karnix.Ecs.Entity* entities;

    [NativeTypeName("size_t")]
    public nuint count;

    public void** columns;

    [NativeTypeName("uint32_t")]
    public uint column_count;

    public bool changed;

    [NativeTypeName("const ke_component_id *")]
    public global::Karnix.Ecs.ComponentId* matched;
}
