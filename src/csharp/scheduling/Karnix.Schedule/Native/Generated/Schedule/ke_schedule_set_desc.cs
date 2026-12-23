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

public unsafe partial struct ke_schedule_set_desc
{
    [NativeTypeName("const char *")]
    public sbyte* name;

    [NativeTypeName("const ke_schedule_set_id *")]
    public uint* after;

    [NativeTypeName("uint32_t")]
    public uint after_count;
}
