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

public unsafe partial struct ke_scheduler
{
    public void* handle;

    [NativeTypeName("ke_result (*)(ke_scheduler *, ke_scheduler_run_fn, void *, ke_scheduler_cadence)")]
    public delegate* unmanaged[Cdecl]<ke_scheduler*, delegate* unmanaged[Cdecl]<void*, float, Karnix.Completion.Native.ke_completion**, Karnix.Result.Native.Result>, void*, global::Karnix.Scheduler.SchedulerCadence, Karnix.Result.Native.Result> add;

    [NativeTypeName("ke_result (*)(ke_scheduler *, float)")]
    public delegate* unmanaged[Cdecl]<ke_scheduler*, float, Karnix.Result.Native.Result> tick;

    [NativeTypeName("ke_result (*)(ke_scheduler *)")]
    public delegate* unmanaged[Cdecl]<ke_scheduler*, Karnix.Result.Native.Result> shutdown;

    [NativeTypeName("void (*)(ke_scheduler *)")]
    public delegate* unmanaged[Cdecl]<ke_scheduler*, void> request_exit;

    [NativeTypeName("bool (*)(ke_scheduler *)")]
    public delegate* unmanaged[Cdecl]<ke_scheduler*, bool> exit_requested;

    [NativeTypeName("uint64_t (*)(ke_scheduler *)")]
    public delegate* unmanaged[Cdecl]<ke_scheduler*, ulong> sequence;

    [NativeTypeName("bool (*)(ke_scheduler *, const void *, uint64_t)")]
    public delegate* unmanaged[Cdecl]<ke_scheduler*, void*, ulong, bool> completed_since;

    [NativeTypeName("float (*)(ke_scheduler *)")]
    public delegate* unmanaged[Cdecl]<ke_scheduler*, float> fixed_alpha;
}
