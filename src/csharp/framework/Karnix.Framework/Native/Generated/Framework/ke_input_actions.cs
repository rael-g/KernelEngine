using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Input;
using global::Karnix.Logger;

using Karnix.Asset.Native;
using Karnix.Ecs.Native;
using Karnix.Input.Native;
using Karnix.Io.Native;
using Karnix.Part.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Settings.Native;
using Karnix.Text.Native;

namespace Karnix.Framework.Native;

public unsafe partial struct ke_input_actions
{
    public void* handle;

    [NativeTypeName("int32_t (*)(struct ke_input_actions *, const char *, int32_t)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, sbyte*, int, int> add_map;

    [NativeTypeName("int32_t (*)(struct ke_input_actions *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, sbyte*, int> get_map_id;

    [NativeTypeName("ke_result (*)(struct ke_input_actions *, int32_t, bool)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, bool, Karnix.Result.Native.Result> set_map_enabled;

    [NativeTypeName("bool (*)(struct ke_input_actions *, int32_t)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, bool> is_map_enabled;

    [NativeTypeName("int32_t (*)(struct ke_input_actions *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, sbyte*, int> get_action_id;

    [NativeTypeName("int32_t (*)(struct ke_input_actions *, int32_t, const char *, ke_action_type)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, sbyte*, NativeActionType, int> add_action;

    [NativeTypeName("ke_result (*)(struct ke_input_actions *, int32_t, ke_key)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, global::Karnix.Input.Key, Karnix.Result.Native.Result> bind_key;

    [NativeTypeName("ke_result (*)(struct ke_input_actions *, int32_t, ke_mouse_button)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, global::Karnix.Input.MouseButton, Karnix.Result.Native.Result> bind_mouse_button;

    [NativeTypeName("ke_result (*)(struct ke_input_actions *, int32_t, ke_key, ke_key)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, global::Karnix.Input.Key, global::Karnix.Input.Key, Karnix.Result.Native.Result> bind_key_pair;

    [NativeTypeName("ke_result (*)(struct ke_input_actions *, int32_t, ke_key, ke_key, ke_key, ke_key)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, int, global::Karnix.Input.Key, global::Karnix.Input.Key, global::Karnix.Input.Key, global::Karnix.Input.Key, Karnix.Result.Native.Result> bind_key_quad;
}
