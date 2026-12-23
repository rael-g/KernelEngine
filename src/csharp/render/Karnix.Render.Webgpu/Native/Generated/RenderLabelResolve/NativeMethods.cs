using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Ecs;
using global::Karnix.Logger;
using global::Karnix.RenderGraph;

using Karnix.Asset.Native;
using Karnix.Part.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Settings.Native;

namespace Karnix.Render.Webgpu.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_render_scene", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_label_resolve_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result render_label_resolve_create([NativeTypeName("ke_render_service *")] Karnix.Render.Native.ke_render_service* service, [NativeTypeName("ke_render_scene_resolve *")] Karnix.Render.Native.ke_render_scene_resolve* scene, ke_render_ui* ui, [NativeTypeName("ke_asset_resolver *")] Karnix.Asset.Native.ke_asset_resolver* resolver, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* update, [NativeTypeName("ke_schedule_set_id")] uint update_set, [NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_resolve);

    [DllImport("ke_render_scene", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_scene_set_log_callback", ExactSpelling = true)]
    public static extern void render_scene_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_render_scene", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_render_scene_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* render_scene_parts([NativeTypeName("size_t *")] nuint* out_count);
}
