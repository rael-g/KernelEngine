using System.Numerics;

using global::Karnix.Ecs;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Ecs.Native;

public unsafe partial struct ke_component_field
{
    [NativeTypeName("const char *")]
    public sbyte* name;

    [NativeTypeName("ke_variant_type")]
    public global::Karnix.Ecs.VariantType type;

    [NativeTypeName("uint32_t")]
    public uint offset;

    [NativeTypeName("uint32_t")]
    public uint size;

    [NativeTypeName("ke_variant")]
    public Variant default_value;

    [NativeTypeName("const char *const *")]
    public sbyte** enum_names;

    [NativeTypeName("uint32_t")]
    public uint enum_count;
}
