using System.Numerics;

using global::Karnix.Ecs;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Ecs.Native;

public unsafe partial struct VariantTableEntry
{
    [NativeTypeName("const char *")]
    public sbyte* Key;

    [NativeTypeName("ke_variant")]
    public Variant Value;

    public bool Consumed;
}
