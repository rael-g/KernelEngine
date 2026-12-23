using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Ecs;
using global::Karnix.Logger;

using Karnix.Io.Native;
using Karnix.Part.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Render.Webgpu.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_render_service", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_service_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_service_create([NativeTypeName("ke_gpu_device *")] Karnix.Render.Native.ke_gpu_device* device, [NativeTypeName("ke_gpu_render_target *")] Karnix.Render.Native.ke_gpu_render_target* target, [NativeTypeName("ke_io *")] Karnix.Io.Native.ke_io* io, [NativeTypeName("ke_render_resource_binder *")] Karnix.Render.Native.ke_render_resource_binder* binder, [NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, [NativeTypeName("ke_render_service_handle *")] Karnix.Render.Native.ke_render_service_handle* out_service);

    [DllImport("ke_render_service", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_service_set_log_callback", ExactSpelling = true)]
    public static extern void render_service_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_render_service", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_service_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* render_service_parts([NativeTypeName("size_t *")] nuint* out_count);
}
