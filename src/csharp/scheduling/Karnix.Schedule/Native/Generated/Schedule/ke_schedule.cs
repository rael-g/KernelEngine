using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Logger;

using Karnix.Completion.Native;
using Karnix.Ecs.Native;
using Karnix.Job.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Schedule.Native;

public unsafe partial struct ke_schedule
{
    public void* handle;

    [NativeTypeName("ke_result (*)(ke_schedule *, const ke_schedule_set_desc *, ke_schedule_set_id *)")]
    public delegate* unmanaged[Cdecl]<ke_schedule*, ke_schedule_set_desc*, uint*, Karnix.Result.Native.Result> register_set;

    [NativeTypeName("ke_result (*)(ke_schedule *, const ke_schedule_system_desc *, ke_schedule_system_id *)")]
    public delegate* unmanaged[Cdecl]<ke_schedule*, ke_schedule_system_desc*, ulong*, Karnix.Result.Native.Result> register_system;

    [NativeTypeName("ke_result (*)(ke_schedule *, ke_schedule_system_id)")]
    public delegate* unmanaged[Cdecl]<ke_schedule*, ulong, Karnix.Result.Native.Result> unregister_system;

    [NativeTypeName("ke_result (*)(ke_schedule *, float, ke_completion **)")]
    public delegate* unmanaged[Cdecl]<ke_schedule*, float, Karnix.Completion.Native.ke_completion**, Karnix.Result.Native.Result> run;

    [NativeTypeName("ke_ecs_commands *(*)(ke_schedule *)")]
    public delegate* unmanaged[Cdecl]<ke_schedule*, Karnix.Ecs.Native.ke_ecs_commands*> commands;

    [NativeTypeName("bool (*)(ke_schedule *, ke_component_id)")]
    public delegate* unmanaged[Cdecl]<ke_schedule*, global::Karnix.Ecs.ComponentId, bool> reads;
}
