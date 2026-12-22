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

public unsafe partial struct ke_nodes
{
    public void* handle;

    [NativeTypeName("ke_ecs_commands *(*)(struct ke_nodes *)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, KernelEngine.Ecs.Native.ke_ecs_commands*> commands;

    [NativeTypeName("ke_result (*)(struct ke_nodes *, ke_ecs_commands *, ke_node_type_id, const char *, ke_entity, const ke_node_component *, uint32_t, ke_entity *)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, KernelEngine.Ecs.Native.ke_ecs_commands*, global::KernelEngine.Framework.Nodes.NodeTypeId, sbyte*, global::KernelEngine.Ecs.Entity, ke_node_component*, uint, global::KernelEngine.Ecs.Entity*, KernelEngine.Result.Native.Result> spawn;

    [NativeTypeName("const void *(*)(struct ke_nodes *, ke_node_type_id, ke_part_id)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, global::KernelEngine.Framework.Nodes.NodeTypeId, global::KernelEngine.Framework.Nodes.PartId, void*> initial;

    [NativeTypeName("bool (*)(struct ke_nodes *, ke_node_type_id, ke_part_id)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, global::KernelEngine.Framework.Nodes.NodeTypeId, global::KernelEngine.Framework.Nodes.PartId, bool> carries;

    [NativeTypeName("bool (*)(struct ke_nodes *, ke_entity, ke_event_id)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, global::KernelEngine.Ecs.Entity, global::KernelEngine.Framework.Nodes.EventId, bool> handles;

    [NativeTypeName("ke_result (*)(struct ke_nodes *, ke_ecs_commands *, ke_event_id, ke_entity, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, KernelEngine.Ecs.Native.ke_ecs_commands*, global::KernelEngine.Framework.Nodes.EventId, global::KernelEngine.Ecs.Entity, void*, nuint, KernelEngine.Result.Native.Result> raise;

    [NativeTypeName("ke_result (*)(struct ke_nodes *, ke_text *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, sbyte**, sbyte*, KernelEngine.Result.Native.Result> set_text;

    [NativeTypeName("ke_name (*)(struct ke_nodes *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_nodes*, sbyte*, sbyte*> name;
}
