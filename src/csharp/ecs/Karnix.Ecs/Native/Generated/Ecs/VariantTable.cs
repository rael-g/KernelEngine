using System.Numerics;

using global::Karnix.Ecs;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Ecs.Native;

public unsafe partial struct VariantTable
{
    [NativeTypeName("uint32_t")]
    public uint Count;

    [NativeTypeName("const ke_variant_table_entry *")]
    public VariantTableEntry* Entries;
}
