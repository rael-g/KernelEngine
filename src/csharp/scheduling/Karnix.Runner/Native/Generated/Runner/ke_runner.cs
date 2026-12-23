using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Runner.Native;

public unsafe partial struct ke_runner
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_runner *)")]
    public delegate* unmanaged[Cdecl]<ke_runner*, Karnix.Result.Native.Result> run;
}
