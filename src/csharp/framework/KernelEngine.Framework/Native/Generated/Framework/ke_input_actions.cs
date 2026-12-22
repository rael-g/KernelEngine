using System.Numerics;

using global::KernelEngine.Ecs;
using global::KernelEngine.Input;
using global::KernelEngine.Logger;

using KernelEngine.Asset.Native;
using KernelEngine.Ecs.Native;
using KernelEngine.Input.Native;
using KernelEngine.Io.Native;
using KernelEngine.Part.Native;
using KernelEngine.Render.Native;
using KernelEngine.Result.Native;
using KernelEngine.Schedule.Native;
using KernelEngine.Settings.Native;
using KernelEngine.Text.Native;

namespace KernelEngine.Framework.Native;

public unsafe partial struct ke_input_actions
{
    public void* handle;

    [NativeTypeName("int32_t (*)(struct ke_input_actions *, const char *, int32_t)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, sbyte*, int, int> add_map;

    [NativeTypeName("int32_t (*)(struct ke_input_actions *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, sbyte*, int> get_map_id;

    [NativeTypeName("ke_result (*)(struct ke_input_actions *, int32_t, bool)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, bool, KernelEngine.Result.Native.Result> set_map_enabled;

    [NativeTypeName("bool (*)(struct ke_input_actions *, int32_t)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, bool> is_map_enabled;

    [NativeTypeName("int32_t (*)(struct ke_input_actions *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, sbyte*, int> get_action_id;

    [NativeTypeName("int32_t (*)(struct ke_input_actions *, int32_t, const char *, ke_action_type)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, sbyte*, NativeActionType, int> add_action;

    [NativeTypeName("ke_result (*)(struct ke_input_actions *, int32_t, ke_key)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, global::KernelEngine.Input.Key, KernelEngine.Result.Native.Result> bind_key;

    [NativeTypeName("ke_result (*)(struct ke_input_actions *, int32_t, ke_mouse_button)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, global::KernelEngine.Input.MouseButton, KernelEngine.Result.Native.Result> bind_mouse_button;

    [NativeTypeName("ke_result (*)(struct ke_input_actions *, int32_t, ke_key, ke_key)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, global::KernelEngine.Input.Key, global::KernelEngine.Input.Key, KernelEngine.Result.Native.Result> bind_key_pair;

    [NativeTypeName("ke_result (*)(struct ke_input_actions *, int32_t, ke_key, ke_key, ke_key, ke_key)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, global::KernelEngine.Input.Key, global::KernelEngine.Input.Key, global::KernelEngine.Input.Key, global::KernelEngine.Input.Key, KernelEngine.Result.Native.Result> bind_key_quad;
}
