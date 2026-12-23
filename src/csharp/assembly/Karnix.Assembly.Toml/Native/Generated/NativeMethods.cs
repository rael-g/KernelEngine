using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;

using Karnix.Assembly.Native;
using Karnix.FileSystem.Native;
using Karnix.Result.Native;

namespace Karnix.Assembly.Toml.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_assembly_toml", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_assembly_toml_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result assembly_toml_create([NativeTypeName("ke_file_system *")] Karnix.FileSystem.Native.ke_file_system* file_system, [NativeTypeName("ke_composition_source_handle *")] Karnix.Assembly.Native.ke_composition_source_handle* out_source);

    [DllImport("ke_assembly_toml", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_assembly_toml_set_log_callback", ExactSpelling = true)]
    public static extern void assembly_toml_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
