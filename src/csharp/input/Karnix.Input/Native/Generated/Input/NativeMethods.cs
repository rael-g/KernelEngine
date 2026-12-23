using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Input;
using global::Karnix.Logger;

using Karnix.Common.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;

namespace Karnix.Input.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_input_default", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_input_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result input_create(ke_input_handle* out_input);

    [DllImport("ke_input_default", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_input_default_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* input_default_parts([NativeTypeName("size_t *")] nuint* out_count);

    [DllImport("ke_input_default", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_input_default_set_log_callback", ExactSpelling = true)]
    public static extern void input_default_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
