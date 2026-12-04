using System.Numerics;

using global::KernelEngine.Assembly;
using global::KernelEngine.Logger;

using KernelEngine.Part.Native;
using KernelEngine.Result.Native;

namespace KernelEngine.Assembly.Native;

public unsafe partial struct ke_composition_handle
{
    public ke_composition* @ref;

    [NativeTypeName("void (*)(ke_composition *)")]
    public delegate* unmanaged[Cdecl]<ke_composition*, void> destroy;
}
