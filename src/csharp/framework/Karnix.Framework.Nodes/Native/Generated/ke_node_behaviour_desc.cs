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

public unsafe partial struct ke_node_behaviour_desc
{
    [NativeTypeName("const char *")]
    public sbyte* name;

    [NativeTypeName("const char *const *")]
    public sbyte** parts;

    [NativeTypeName("ke_node_update_fn")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void*, float, Karnix.Result.Native.Result> update;

    [NativeTypeName("ke_node_update_fn")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void*, float, Karnix.Result.Native.Result> fixed_update;

    [NativeTypeName("const ke_node_handler *")]
    public ke_node_handler* handlers;

    public void* user_data;
}
