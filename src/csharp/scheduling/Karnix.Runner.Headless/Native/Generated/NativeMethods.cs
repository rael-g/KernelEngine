using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;

using Karnix.Input.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Runner.Native;
using Karnix.Scheduler.Native;
using Karnix.Settings.Native;

namespace Karnix.Runner.Headless.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_runner_headless", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_runner_headless_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result runner_headless_create([NativeTypeName("ke_scheduler *")] Karnix.Scheduler.Native.ke_scheduler* scheduler, [NativeTypeName("ke_input *")] Karnix.Input.Native.ke_input* input, [NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, [NativeTypeName("ke_runner_handle *")] Karnix.Runner.Native.ke_runner_handle* out_runner);

    [DllImport("ke_runner_headless", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_runner_headless_set_log_callback", ExactSpelling = true)]
    public static extern void runner_headless_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_runner_headless", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_runner_headless_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* runner_headless_parts([NativeTypeName("size_t *")] nuint* out_count);
}
