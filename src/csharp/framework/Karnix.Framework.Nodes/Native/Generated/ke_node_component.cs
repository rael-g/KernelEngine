using System.Numerics;

using global::Karnix.Common;
using global::Karnix.Ecs;
using global::Karnix.Framework.Nodes;

using Karnix.Asset.Native;
using Karnix.Ecs.Native;
using Karnix.Framework.Native;
using Karnix.Io.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Scheduler.Native;
using Karnix.Settings.Native;

namespace Karnix.Framework.Nodes.Native;

public unsafe partial struct ke_node_component
{
    [NativeTypeName("ke_component_id")]
    public global::Karnix.Ecs.ComponentId component;

    [NativeTypeName("const void *")]
    public void* data;

    [NativeTypeName("size_t")]
    public nuint size;
}
