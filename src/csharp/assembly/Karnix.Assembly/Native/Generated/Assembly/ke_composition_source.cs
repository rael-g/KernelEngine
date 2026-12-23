using System.Numerics;

using global::Karnix.Assembly;
using global::Karnix.Logger;

using Karnix.Part.Native;
using Karnix.Result.Native;

namespace Karnix.Assembly.Native;

public unsafe partial struct ke_composition_source
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_composition_source *, ke_assembly *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_composition_source*, ke_assembly*, sbyte*, Karnix.Result.Native.Result> load;
}
