using System.Numerics;

using global::Karnix.Logger;

using Karnix.Job.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Job.Inline.Native;

public unsafe partial struct ke_profiler_handle
{
    public ke_profiler* @ref;

    [NativeTypeName("void (*)(ke_profiler *)")]
    public delegate* unmanaged[Cdecl]<ke_profiler*, void> destroy;
}
