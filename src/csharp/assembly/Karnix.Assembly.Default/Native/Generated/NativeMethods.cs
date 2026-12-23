using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;

using Karnix.Assembly.Native;
using Karnix.Configuration.Native;
using Karnix.Result.Native;

namespace Karnix.Assembly.Default.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_assembly_default", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_assembly_default_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result assembly_default_create([NativeTypeName("ke_configuration *")] Karnix.Configuration.Native.ke_configuration* configuration, [NativeTypeName("ke_assembly_handle *")] Karnix.Assembly.Native.ke_assembly_handle* out_assembly);

    [DllImport("ke_assembly_default", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_assembly_default_set_log_callback", ExactSpelling = true)]
    public static extern void assembly_default_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
