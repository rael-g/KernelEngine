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

public unsafe partial struct ke_nodes
{
    public void* handle;

    [NativeTypeName("ke_ecs_commands *(*)(struct ke_nodes *)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, Karnix.Ecs.Native.ke_ecs_commands*> commands;

    [NativeTypeName("ke_result (*)(struct ke_nodes *, ke_ecs_commands *, ke_node_type_id, const char *, ke_entity, const ke_node_part *, uint32_t, ke_entity *)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, Karnix.Ecs.Native.ke_ecs_commands*, global::Karnix.Framework.Nodes.NodeTypeId, sbyte*, global::Karnix.Ecs.Entity, ke_node_part*, uint, global::Karnix.Ecs.Entity*, Karnix.Result.Native.Result> spawn;

    [NativeTypeName("const void *(*)(struct ke_nodes *, ke_node_type_id, ke_part_id)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, global::Karnix.Framework.Nodes.NodeTypeId, global::Karnix.Framework.Nodes.PartId, void*> initial;

    [NativeTypeName("bool (*)(struct ke_nodes *, ke_node_type_id, ke_part_id)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, global::Karnix.Framework.Nodes.NodeTypeId, global::Karnix.Framework.Nodes.PartId, bool> carries;

    [NativeTypeName("bool (*)(struct ke_nodes *, ke_entity, ke_event_id)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, global::Karnix.Ecs.Entity, global::Karnix.Framework.Nodes.EventId, bool> handles;

    [NativeTypeName("ke_result (*)(struct ke_nodes *, ke_ecs_commands *, ke_event_id, ke_entity, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, Karnix.Ecs.Native.ke_ecs_commands*, global::Karnix.Framework.Nodes.EventId, global::Karnix.Ecs.Entity, void*, nuint, Karnix.Result.Native.Result> raise;

    [NativeTypeName("ke_result (*)(struct ke_nodes *, ke_text *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, sbyte**, sbyte*, Karnix.Result.Native.Result> set_text;

    [NativeTypeName("ke_name (*)(struct ke_nodes *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, sbyte*, sbyte*> name;
}
