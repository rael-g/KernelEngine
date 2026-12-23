using System.Numerics;
using System.Runtime.InteropServices;

using Karnix.Render.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;
using Karnix.Window.Native;

namespace Karnix.Render.Webgpu.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_gpu_device_webgpu", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_gpu_render_target_webgpu_window_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result gpu_render_target_webgpu_window_create([NativeTypeName("ke_gpu_device *")] Karnix.Render.Native.ke_gpu_device* device, [NativeTypeName("struct ke_window *")] Karnix.Window.Native.ke_window* window, [NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, [NativeTypeName("ke_gpu_render_target_handle *")] Karnix.Render.Native.ke_gpu_render_target_handle* out_target);
}
