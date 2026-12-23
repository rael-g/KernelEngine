using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;

using Karnix.FileSystem.Native;
using Karnix.Io.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Io.Inline.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_io_inline", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_io_inline_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result io_inline_create([NativeTypeName("ke_file_system *")] Karnix.FileSystem.Native.ke_file_system* file_system, [NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, [NativeTypeName("ke_io_handle *")] Karnix.Io.Native.ke_io_handle* out_io);

    [DllImport("ke_io_inline", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_io_inline_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* io_inline_parts([NativeTypeName("size_t *")] nuint* out_count);

    [DllImport("ke_io_inline", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_io_inline_set_log_callback", ExactSpelling = true)]
    public static extern void io_inline_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
