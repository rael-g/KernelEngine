using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;

using Karnix.Async.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Async.Inline.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_async_inline", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_async_inline_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result async_inline_create([NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, [NativeTypeName("ke_async_handle *")] Karnix.Async.Native.ke_async_handle* out_async);

    [DllImport("ke_async_inline", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_async_inline_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* async_inline_parts([NativeTypeName("size_t *")] nuint* out_count);

    [DllImport("ke_async_inline", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_async_inline_set_log_callback", ExactSpelling = true)]
    public static extern void async_inline_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
