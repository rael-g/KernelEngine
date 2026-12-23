using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Ecs;
using global::Karnix.Logger;

using Karnix.Ecs.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Scheduler.Native;

namespace Karnix.Extraction.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_extraction_default", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_extraction_default_set_log_callback", ExactSpelling = true)]
    public static extern void extraction_default_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_extraction_default", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_extraction_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result extraction_create([NativeTypeName("ke_ecs *")] Karnix.Ecs.Native.ke_ecs* main, [NativeTypeName("ke_ecs *")] Karnix.Ecs.Native.ke_ecs* render, [NativeTypeName("ke_scheduler *")] Karnix.Scheduler.Native.ke_scheduler* scheduler, ke_extraction_handle* out_extraction);

    [DllImport("ke_extraction_default", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_extraction_history_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result extraction_history_create(ke_extraction* extraction, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* fixed_pre_update, [NativeTypeName("ke_schedule_set_id")] uint fixed_pre_update_set, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_module);

    [DllImport("ke_extraction_default", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_extraction_default_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* extraction_default_parts([NativeTypeName("size_t *")] nuint* out_count);
}
