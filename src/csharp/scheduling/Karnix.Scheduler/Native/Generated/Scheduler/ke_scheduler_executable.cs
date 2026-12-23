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

public unsafe partial struct ke_scheduler_executable
{
    [NativeTypeName("ke_scheduler_run_fn")]
    public delegate* unmanaged[Cdecl]<void*, float, Karnix.Completion.Native.ke_completion**, Karnix.Result.Native.Result> run;

    public void* user;
}
