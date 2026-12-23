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

public unsafe partial struct ke_node_each_ctx
{
    public void* handle;

    [NativeTypeName("void *(*)(struct ke_node_each_ctx *, ke_part_id, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_node_each_ctx*, global::Karnix.Framework.Nodes.PartId, nuint, void*> part;
}
