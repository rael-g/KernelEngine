using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;

using Karnix.Assembly.Native;
using Karnix.Result.Native;

namespace Karnix.Assembly.Templates.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_composition_templates", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_composition_template_runtime_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result composition_template_runtime_create([NativeTypeName("ke_composition_handle *")] Karnix.Assembly.Native.ke_composition_handle* out_composition);

    [DllImport("ke_composition_templates", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_composition_template_desktop_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result composition_template_desktop_create([NativeTypeName("ke_composition_handle *")] Karnix.Assembly.Native.ke_composition_handle* out_composition);

    [DllImport("ke_composition_templates", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_composition_template_render_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result composition_template_render_create([NativeTypeName("ke_composition_handle *")] Karnix.Assembly.Native.ke_composition_handle* out_composition);

    [DllImport("ke_composition_templates", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_composition_template_audio_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result composition_template_audio_create([NativeTypeName("ke_composition_handle *")] Karnix.Assembly.Native.ke_composition_handle* out_composition);

    [DllImport("ke_composition_templates", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_composition_template_physics2d_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result composition_template_physics2d_create([NativeTypeName("ke_composition_handle *")] Karnix.Assembly.Native.ke_composition_handle* out_composition);

    [DllImport("ke_composition_templates", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_composition_templates_set_log_callback", ExactSpelling = true)]
    public static extern void composition_templates_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
