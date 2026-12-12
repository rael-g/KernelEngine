using System.Numerics;

using global::KernelEngine.Common;
using global::KernelEngine.Ecs;
using global::KernelEngine.Framework.Nodes;

using KernelEngine.Asset.Native;
using KernelEngine.Ecs.Native;
using KernelEngine.Framework.Native;
using KernelEngine.Io.Native;
using KernelEngine.Part.Native;
using KernelEngine.Result.Native;
using KernelEngine.Schedule.Native;
using KernelEngine.Scheduler.Native;
using KernelEngine.Settings.Native;

namespace KernelEngine.Framework.Nodes.Native;

public unsafe partial struct NodeCursor
{
    [NativeTypeName("ke_entity")]
    public global::KernelEngine.Ecs.Entity Self;

    public void* Fields;

    [NativeTypeName("const void *")]
    public void* Event;

    [NativeTypeName("ke_event_id")]
    public global::KernelEngine.Framework.Nodes.EventId EventType;
}
