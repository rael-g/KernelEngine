using System.Numerics;

using global::Karnix.Assembly;
using global::Karnix.Logger;

using Karnix.Part.Native;
using Karnix.Result.Native;

namespace Karnix.Assembly.Native;

public unsafe partial struct ke_composition_source_handle
{
    public ke_composition_source* @ref;

    [NativeTypeName("void (*)(ke_composition_source *)")]
    public delegate* unmanaged[Cdecl]<ke_composition_source*, void> destroy;
}
