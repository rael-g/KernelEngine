using System.Numerics;

using global::Karnix.Assembly;
using global::Karnix.Logger;

using Karnix.Part.Native;
using Karnix.Result.Native;

namespace Karnix.Assembly.Native;

public unsafe partial struct ke_composition_handle
{
    public ke_composition* @ref;

    [NativeTypeName("void (*)(ke_composition *)")]
    public delegate* unmanaged[Cdecl]<ke_composition*, void> destroy;
}
