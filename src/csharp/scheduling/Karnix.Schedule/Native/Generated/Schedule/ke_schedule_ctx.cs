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

public unsafe partial struct ke_schedule_ctx
{
    public void* handle;

    [NativeTypeName("ke_ecs_commands *(*)(ke_schedule_ctx *)")]
    public delegate* unmanaged[Cdecl]<ke_schedule_ctx*, Karnix.Ecs.Native.ke_ecs_commands*> commands;

    [NativeTypeName("const ke_ecs_segment *(*)(ke_schedule_ctx *, uint32_t, size_t *)")]
    public delegate* unmanaged[Cdecl]<ke_schedule_ctx*, uint, nuint*, Karnix.Ecs.Native.ke_ecs_segment*> view;

    [NativeTypeName("void (*)(ke_schedule_ctx *, uint32_t *, uint32_t *)")]
    public delegate* unmanaged[Cdecl]<ke_schedule_ctx*, uint*, uint*, void> slice;
}
