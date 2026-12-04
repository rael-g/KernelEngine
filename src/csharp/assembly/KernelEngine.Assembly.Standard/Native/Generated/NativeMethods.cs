using System.Numerics;
using System.Runtime.InteropServices;

using global::KernelEngine.Logger;

using KernelEngine.Assembly.Native;
using KernelEngine.Result.Native;

namespace KernelEngine.Assembly.Standard.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_composition_standard", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_composition_standard_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern KernelEngine.Result.Native.Result composition_standard_create([NativeTypeName("ke_composition_handle *")] KernelEngine.Assembly.Native.ke_composition_handle* out_composition);

    [DllImport("ke_composition_standard", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_composition_standard_headless_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern KernelEngine.Result.Native.Result composition_standard_headless_create([NativeTypeName("ke_composition_handle *")] KernelEngine.Assembly.Native.ke_composition_handle* out_composition);

    [DllImport("ke_composition_standard", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_composition_standard_set_log_callback", ExactSpelling = true)]
    public static extern void composition_standard_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::KernelEngine.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
