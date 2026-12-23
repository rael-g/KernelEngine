using System.Numerics;

using global::Karnix.Logger;
using global::Karnix.Part;

using Karnix.Completion.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Part.Native;

public unsafe partial struct ke_owner
{
    public void* @ref;

    [NativeTypeName("void (*)(void *)")]
    public delegate* unmanaged[Cdecl]<void*, void> destroy;
}
