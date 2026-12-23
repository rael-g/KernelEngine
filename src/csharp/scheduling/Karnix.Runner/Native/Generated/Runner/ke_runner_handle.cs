using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Runner.Native;

public unsafe partial struct ke_runner_handle
{
    public ke_runner* @ref;

    [NativeTypeName("void (*)(ke_runner *)")]
    public delegate* unmanaged[Cdecl]<ke_runner*, void> destroy;
}
