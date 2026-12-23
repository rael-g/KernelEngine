using System.Numerics;

using global::Karnix.Logger;
using global::Karnix.Scheduler;

using Karnix.Async.Native;
using Karnix.Completion.Native;
using Karnix.Job.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Scheduler.Native;

public unsafe partial struct ke_scheduler_handle
{
    public ke_scheduler* @ref;

    [NativeTypeName("void (*)(ke_scheduler *)")]
    public delegate* unmanaged[Cdecl]<ke_scheduler*, void> destroy;
}
