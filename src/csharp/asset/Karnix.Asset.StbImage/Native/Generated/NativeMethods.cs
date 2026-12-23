using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;

using Karnix.Asset.Native;
using Karnix.Io.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;

namespace Karnix.Asset.StbImage.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_asset_stb_image", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_image_loader_stb_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result image_loader_stb_create([NativeTypeName("ke_io *")] Karnix.Io.Native.ke_io* io, [NativeTypeName("ke_image_loader_handle *")] Karnix.Asset.Native.ke_image_loader_handle* out_loader);

    [DllImport("ke_asset_stb_image", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_asset_stb_image_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* asset_stb_image_parts([NativeTypeName("size_t *")] nuint* out_count);

    [DllImport("ke_asset_stb_image", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_asset_stb_image_set_log_callback", ExactSpelling = true)]
    public static extern void asset_stb_image_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
