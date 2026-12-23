using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;

using Karnix.FileSystem.Native;
using Karnix.Result.Native;

namespace Karnix.Configuration.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_configuration_toml", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_configuration_toml_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result configuration_toml_create([NativeTypeName("ke_file_system *")] Karnix.FileSystem.Native.ke_file_system* file_system, ke_configuration_source_handle* out_source);

    [DllImport("ke_configuration_toml", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_configuration_toml_set_log_callback", ExactSpelling = true)]
    public static extern void configuration_toml_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
