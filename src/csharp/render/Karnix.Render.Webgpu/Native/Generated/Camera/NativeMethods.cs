using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;

using Karnix.Part.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;
using Karnix.View.Native;

namespace Karnix.Render.Webgpu.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_render_camera", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_camera_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_camera_create([NativeTypeName("ke_view_space *")] Karnix.View.Native.ke_view_space* view_space, [NativeTypeName("ke_gpu_device *")] Karnix.Render.Native.ke_gpu_device* device, [NativeTypeName("ke_render_camera_handle *")] Karnix.Render.Native.ke_render_camera_handle* out_camera);

    [DllImport("ke_render_camera", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_camera_set_log_callback", ExactSpelling = true)]
    public static extern void render_camera_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_render_camera", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_camera_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* render_camera_parts([NativeTypeName("size_t *")] nuint* out_count);
}
