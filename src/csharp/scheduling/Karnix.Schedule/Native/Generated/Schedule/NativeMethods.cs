using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Ecs;
using global::Karnix.Logger;

using Karnix.Completion.Native;
using Karnix.Ecs.Native;
using Karnix.Job.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Schedule.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_schedule", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_schedule_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result schedule_create([NativeTypeName("ke_ecs *")] Karnix.Ecs.Native.ke_ecs* ecs, [NativeTypeName("ke_job_system *")] Karnix.Job.Native.ke_job_system* job_system, [NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, ke_schedule_handle* out_schedule);

    [DllImport("ke_schedule", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_schedule_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* schedule_parts([NativeTypeName("size_t *")] nuint* out_count);

    [DllImport("ke_schedule", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_schedule_set_log_callback", ExactSpelling = true)]
    public static extern void schedule_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
