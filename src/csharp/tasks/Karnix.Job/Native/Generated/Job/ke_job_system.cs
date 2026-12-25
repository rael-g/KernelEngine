using System.Numerics;

using Karnix.Completion.Native;
using Karnix.Result.Native;

namespace Karnix.Job.Native;

public unsafe partial struct ke_job_system
{
    public void* handle;

    [NativeTypeName("ke_result (*)(ke_job_system *, const char *, ke_job_fn, void *, ke_completion *const *, uint32_t, ke_completion **)")]
    public delegate* unmanaged[Cdecl]<ke_job_system*, sbyte*, delegate* unmanaged[Cdecl]<void*, Karnix.Result.Native.Result, JobCtx*, Karnix.Result.Native.Result>, void*, Karnix.Completion.Native.ke_completion**, uint, Karnix.Completion.Native.ke_completion**, Karnix.Result.Native.Result> dispatch;

    [NativeTypeName("ke_result (*)(ke_job_system *, const char *, ke_job_range_fn, ke_job_after_fn, void *, uint32_t, uint32_t, ke_completion *const *, uint32_t, ke_completion **)")]
    public delegate* unmanaged[Cdecl]<ke_job_system*, sbyte*, delegate* unmanaged[Cdecl]<void*, uint, uint, uint, Karnix.Result.Native.Result>, delegate* unmanaged[Cdecl]<void*, Karnix.Result.Native.Result, void>, void*, uint, uint, Karnix.Completion.Native.ke_completion**, uint, Karnix.Completion.Native.ke_completion**, Karnix.Result.Native.Result> parallel_for;

    [NativeTypeName("uint32_t (*)(ke_job_system *)")]
    public delegate* unmanaged[Cdecl]<ke_job_system*, uint> worker_slots;

    [NativeTypeName("void (*)(ke_job_system *)")]
    public delegate* unmanaged[Cdecl]<ke_job_system*, void> drain;
}
