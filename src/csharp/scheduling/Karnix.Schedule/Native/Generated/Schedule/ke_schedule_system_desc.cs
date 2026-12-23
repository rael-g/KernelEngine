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

public unsafe partial struct ke_schedule_system_desc
{
    [NativeTypeName("const char *")]
    public sbyte* name;

    public void* user_data;

    [NativeTypeName("ke_schedule_execute_fn")]
    public delegate* unmanaged[Cdecl]<ke_schedule_ctx*, void*, float, Karnix.Result.Native.Result> execute;

    [NativeTypeName("ke_schedule_condition_fn")]
    public delegate* unmanaged[Cdecl]<void*, bool*, Karnix.Result.Native.Result> condition;

    [NativeTypeName("const ke_ecs_query_desc *")]
    public Karnix.Ecs.Native.ke_ecs_query_desc* queries;

    [NativeTypeName("uint32_t")]
    public uint query_count;

    [NativeTypeName("const ke_ecs_query_term *")]
    public global::Karnix.Ecs.EcsQueryTerm* access;

    [NativeTypeName("uint32_t")]
    public uint access_count;

    [NativeTypeName("const ke_schedule_set_id *")]
    public uint* sets;

    [NativeTypeName("uint32_t")]
    public uint set_count;

    public bool per_entity;

    public bool exclusive;
}
