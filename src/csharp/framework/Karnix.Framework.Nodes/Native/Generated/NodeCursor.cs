using System.Numerics;

using global::Karnix.Common;
using global::Karnix.Ecs;
using global::Karnix.Framework.Nodes;

using Karnix.Asset.Native;
using Karnix.Ecs.Native;
using Karnix.Framework.Native;
using Karnix.Io.Native;
using Karnix.Job.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Scheduler.Native;
using Karnix.Settings.Native;

namespace Karnix.Framework.Nodes.Native;

public unsafe partial struct NodeCursor
{
    [NativeTypeName("ke_entity")]
    public global::Karnix.Ecs.Entity Self;

    public void* Fields;

    [NativeTypeName("const void *")]
    public void* Event;

    [NativeTypeName("ke_event_id")]
    public global::Karnix.Framework.Nodes.EventId EventType;
}
