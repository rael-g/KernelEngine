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

public unsafe partial struct ke_node_types
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_node_types *, const ke_node_type_desc *, ke_node_type_id *)")]
    public delegate* unmanaged[Cdecl]<ke_node_types*, ke_node_type_desc*, global::Karnix.Framework.Nodes.NodeTypeId*, Karnix.Result.Native.Result> register_type;

    [NativeTypeName("ke_result (*)(struct ke_node_types *, const ke_node_behaviour_desc *)")]
    public delegate* unmanaged[Cdecl]<ke_node_types*, ke_node_behaviour_desc*, Karnix.Result.Native.Result> register_behaviour;

    [NativeTypeName("ke_result (*)(struct ke_node_types *, const ke_event_desc *, ke_event_id *)")]
    public delegate* unmanaged[Cdecl]<ke_node_types*, ke_event_desc*, global::Karnix.Framework.Nodes.EventId*, Karnix.Result.Native.Result> register_event;

    [NativeTypeName("ke_result (*)(struct ke_node_types *, const char *, ke_node_type_id *)")]
    public delegate* unmanaged[Cdecl]<ke_node_types*, sbyte*, global::Karnix.Framework.Nodes.NodeTypeId*, Karnix.Result.Native.Result> find_type;

    [NativeTypeName("ke_result (*)(struct ke_node_types *, const char *, ke_part_id *)")]
    public delegate* unmanaged[Cdecl]<ke_node_types*, sbyte*, global::Karnix.Framework.Nodes.PartId*, Karnix.Result.Native.Result> find_part;

    [NativeTypeName("ke_result (*)(struct ke_node_types *, ke_node_type_id, const char *, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_node_types*, global::Karnix.Framework.Nodes.NodeTypeId, sbyte*, void*, nuint, Karnix.Result.Native.Result> add_root;
}
