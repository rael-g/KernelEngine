using System.Numerics;

using global::Karnix.Ecs;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Ecs.Native;

public unsafe partial struct ComponentMeta
{
    [NativeTypeName("ke_component_id")]
    public global::Karnix.Ecs.ComponentId Cid;

    [NativeTypeName("size_t")]
    public nuint Size;

    [NativeTypeName("size_t")]
    public nuint Alignment;

    [NativeTypeName("const ke_component_field *")]
    public ke_component_field* Fields;

    [NativeTypeName("uint32_t")]
    public uint FieldCount;
}
