using System.Numerics;

using global::Karnix.Assembly;
using global::Karnix.Logger;

using Karnix.Part.Native;
using Karnix.Result.Native;

namespace Karnix.Assembly.Native;

public unsafe partial struct ke_assembly_handle
{
    public ke_assembly* @ref;

    [NativeTypeName("void (*)(ke_assembly *)")]
    public delegate* unmanaged[Cdecl]<ke_assembly*, void> destroy;
}
