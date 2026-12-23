using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;

using Karnix.FileSystem.Native;
using Karnix.Result.Native;

namespace Karnix.FileSystem.Std.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_file_system_std", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_file_system_std_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result file_system_std_create([NativeTypeName("const char *")] sbyte* root, [NativeTypeName("ke_file_system_handle *")] Karnix.FileSystem.Native.ke_file_system_handle* out_file_system);

    [DllImport("ke_file_system_std", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_file_system_std_set_log_callback", ExactSpelling = true)]
    public static extern void file_system_std_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
