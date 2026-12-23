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

public unsafe partial struct ke_schedule_handle
{
    public ke_schedule* @ref;

    [NativeTypeName("void (*)(ke_schedule *)")]
    public delegate* unmanaged[Cdecl]<ke_schedule*, void> destroy;
}
