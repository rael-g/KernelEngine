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

public unsafe partial struct ke_node_handler
{
    [NativeTypeName("const char *")]
    public sbyte* @event;

    [NativeTypeName("ke_node_on_fn")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void*, Karnix.Result.Native.Result> on;

    [NativeTypeName("size_t")]
    public nuint size;
}
