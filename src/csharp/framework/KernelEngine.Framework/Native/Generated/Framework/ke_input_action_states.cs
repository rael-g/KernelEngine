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

public unsafe partial struct ke_input_action_states
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_input_action_states *, const ke_input_snapshot *)")]
    public delegate* unmanaged[Cdecl]<ke_input_action_states*, global::KernelEngine.Input.InputSnapshot*, KernelEngine.Result.Native.Result> evaluate;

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
