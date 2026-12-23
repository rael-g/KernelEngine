using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;
using global::Karnix.Scheduler;

using Karnix.Async.Native;
using Karnix.Completion.Native;
using Karnix.Job.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Scheduler.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_scheduler", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_scheduler_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result scheduler_create([NativeTypeName("ke_job_system *")] Karnix.Job.Native.ke_job_system* job_system, [NativeTypeName("ke_async *")] Karnix.Async.Native.ke_async* async, [NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, ke_scheduler_handle* out_scheduler);

    [DllImport("ke_scheduler", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_scheduler_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* scheduler_parts([NativeTypeName("size_t *")] nuint* out_count);

    [DllImport("ke_scheduler", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_scheduler_set_log_callback", ExactSpelling = true)]
    public static extern void scheduler_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
