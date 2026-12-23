using System.Numerics;

using global::Karnix.Logger;
using global::Karnix.Part;

using Karnix.Completion.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Part.Native;

public unsafe partial struct ke_part_slot
{
    [NativeTypeName("const char *")]
    public sbyte* name;

    [NativeTypeName("const char *")]
    public sbyte* contract;

    [NativeTypeName("ke_part_cardinality")]
    public global::Karnix.Part.PartCardinality cardinality;
}
