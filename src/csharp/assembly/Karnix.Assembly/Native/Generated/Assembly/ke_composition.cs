using System.Numerics;

using global::Karnix.Assembly;
using global::Karnix.Logger;

using Karnix.Part.Native;
using Karnix.Result.Native;

namespace Karnix.Assembly.Native;

public unsafe partial struct ke_composition
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_composition *, ke_assembly *)")]
    public delegate* unmanaged[Cdecl]<ke_composition*, ke_assembly*, Karnix.Result.Native.Result> compose;
}
