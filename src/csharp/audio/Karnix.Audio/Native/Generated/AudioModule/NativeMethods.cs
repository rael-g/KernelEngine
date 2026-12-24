using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Ecs;
using global::Karnix.Framework.Nodes;
using global::Karnix.Logger;

using Karnix.Ecs.Native;
using Karnix.Framework.Nodes.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Settings.Native;

namespace Karnix.Audio.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_audio_module", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_audio_module_set_log_callback", ExactSpelling = true)]
    public static extern void audio_module_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_audio_module", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_audio_sources_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result audio_sources_create([NativeTypeName("ke_ecs *")] Karnix.Ecs.Native.ke_ecs* ecs, ke_audio_mixer* mixer, [NativeTypeName("ke_node_types *")] Karnix.Framework.Nodes.Native.ke_node_types* types, [NativeTypeName("ke_nodes *")] Karnix.Framework.Nodes.Native.ke_nodes* nodes, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* post_update, [NativeTypeName("ke_schedule_set_id")] uint post_update_set, [NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, ke_audio_clips_handle* out_clips);

    [DllImport("ke_audio_module", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_audio_module_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* audio_module_parts([NativeTypeName("size_t *")] nuint* out_count);

    [DllImport("ke_audio_module", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_audio_nodes_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result audio_nodes_create([NativeTypeName("ke_node_types *")] Karnix.Framework.Nodes.Native.ke_node_types* types, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_owner);
}
