using System.Numerics;

using global::KernelEngine.Assembly;
using global::KernelEngine.Logger;

using KernelEngine.Part.Native;
using KernelEngine.Result.Native;

namespace KernelEngine.Assembly.Native;

public unsafe partial struct ke_composition
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_composition *, ke_assembly *)")]
    public delegate* unmanaged[Cdecl]<ke_composition*, ke_assembly*, KernelEngine.Result.Native.Result> compose;
}
