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

public unsafe partial struct ke_input_action_states
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_input_action_states *, const ke_input_snapshot *)")]
    public delegate* unmanaged[Cdecl]<ke_input_action_states*, global::Karnix.Input.InputSnapshot*, Karnix.Result.Native.Result> evaluate;

    [NativeTypeName("bool (*)(struct ke_input_action_states *, int32_t)")]
    public delegate* unmanaged[Cdecl]<ke_input_action_states*, int, bool> is_action_down;

    [NativeTypeName("bool (*)(struct ke_input_action_states *, int32_t)")]
    public delegate* unmanaged[Cdecl]<ke_input_action_states*, int, bool> was_action_pressed;

    [NativeTypeName("bool (*)(struct ke_input_action_states *, int32_t)")]
    public delegate* unmanaged[Cdecl]<ke_input_action_states*, int, bool> was_action_released;

    [NativeTypeName("float (*)(struct ke_input_action_states *, int32_t)")]
    public delegate* unmanaged[Cdecl]<ke_input_action_states*, int, float> get_axis1d;

    [NativeTypeName("void (*)(struct ke_input_action_states *, int32_t, float *, float *)")]
    public delegate* unmanaged[Cdecl]<ke_input_action_states*, int, float*, float*, void> get_axis2d;

    [NativeTypeName("void (*)(struct ke_input_action_states *, int32_t, float *, float *, float *)")]
    public delegate* unmanaged[Cdecl]<ke_input_action_states*, int, float*, float*, float*, void> get_axis3d;
}
