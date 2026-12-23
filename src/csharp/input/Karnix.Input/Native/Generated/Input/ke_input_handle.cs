using System.Numerics;

using global::Karnix.Input;
using global::Karnix.Logger;

using Karnix.Common.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;

namespace Karnix.Input.Native;

public unsafe partial struct ke_input_handle
{
    public ke_input* @ref;

    [NativeTypeName("void (*)(ke_input *)")]
    public delegate* unmanaged[Cdecl]<ke_input*, void> destroy;
}
