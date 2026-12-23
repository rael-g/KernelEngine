using System.Numerics;

using global::Karnix.Logger;
using global::Karnix.Part;

using Karnix.Completion.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Part.Native;

public unsafe partial struct ke_part_bound
{
    [NativeTypeName("void *const *")]
    public void** instances;

    [NativeTypeName("const size_t *")]
    public nuint* positions;

    [NativeTypeName("size_t")]
    public nuint count;
}
