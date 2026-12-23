using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Ecs;
using global::Karnix.Logger;

using Karnix.Ecs.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Ecs.Flecs.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_ecs_flecs", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_ecs_flecs_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result ecs_flecs_create([NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, [NativeTypeName("ke_ecs_handle *")] Karnix.Ecs.Native.ke_ecs_handle* out_ecs);

    [DllImport("ke_ecs_flecs", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_ecs_flecs_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* ecs_flecs_parts([NativeTypeName("size_t *")] nuint* out_count);

    [DllImport("ke_ecs_flecs", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_ecs_flecs_set_log_callback", ExactSpelling = true)]
    public static extern void ecs_flecs_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);
}
