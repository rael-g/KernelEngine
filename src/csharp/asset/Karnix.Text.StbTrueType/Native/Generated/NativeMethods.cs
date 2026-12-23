using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;

using Karnix.Io.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Text.Native;

namespace Karnix.Text.StbTrueType.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_text_stb_truetype", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_font_loader_stb_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result font_loader_stb_create([NativeTypeName("ke_io *")] Karnix.Io.Native.ke_io* io, [NativeTypeName("ke_font_loader_handle *")] Karnix.Text.Native.ke_font_loader_handle* out_loader);

    [DllImport("ke_text_stb_truetype", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_text_stb_truetype_set_log_callback", ExactSpelling = true)]
    public static extern void text_stb_truetype_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_text_stb_truetype", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_text_stb_truetype_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* text_stb_truetype_parts([NativeTypeName("size_t *")] nuint* out_count);
}
