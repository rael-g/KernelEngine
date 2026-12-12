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

public unsafe partial struct ke_node_ctx
{
    public void* handle;

    [NativeTypeName("ke_ecs_commands *(*)(ke_node_ctx *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, KernelEngine.Ecs.Native.ke_ecs_commands*> commands;

    [NativeTypeName("bool (*)(ke_node_ctx *, ke_node_cursor *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, NodeCursor*, bool> next;

    [NativeTypeName("void *(*)(ke_node_ctx *, ke_entity, ke_part_id, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::KernelEngine.Ecs.Entity, global::KernelEngine.Framework.Nodes.PartId, nuint, void*> part;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, ke_text *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, sbyte**, sbyte*, KernelEngine.Result.Native.Result> set_text;

    [NativeTypeName("ke_name (*)(ke_node_ctx *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, sbyte*, sbyte*> name;

    [NativeTypeName("ke_entity (*)(ke_node_ctx *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::KernelEngine.Ecs.Entity, global::KernelEngine.Ecs.Entity> parent;

    [NativeTypeName("ke_entity (*)(ke_node_ctx *, ke_entity, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::KernelEngine.Ecs.Entity, sbyte*, global::KernelEngine.Ecs.Entity> child;

    [NativeTypeName("ke_entity (*)(ke_node_ctx *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::KernelEngine.Ecs.Entity, global::KernelEngine.Ecs.Entity> first_child;

    [NativeTypeName("ke_entity (*)(ke_node_ctx *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::KernelEngine.Ecs.Entity, global::KernelEngine.Ecs.Entity> next_sibling;

    [NativeTypeName("float (*)(ke_node_ctx *, const ke_action_ref *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, ActionRef*, float> axis;

    [NativeTypeName("bool (*)(ke_node_ctx *, const ke_action_ref *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, ActionRef*, bool> pressed;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, ke_node_type_id, const char *, ke_entity, const ke_node_component *, uint32_t, ke_entity *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::KernelEngine.Framework.Nodes.NodeTypeId, sbyte*, global::KernelEngine.Ecs.Entity, ke_node_component*, uint, global::KernelEngine.Ecs.Entity*, KernelEngine.Result.Native.Result> spawn;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::KernelEngine.Ecs.Entity, KernelEngine.Result.Native.Result> destroy;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, sbyte*, KernelEngine.Result.Native.Result> change_scene;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, ke_event_id, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::KernelEngine.Framework.Nodes.EventId, void*, nuint, KernelEngine.Result.Native.Result> raise;

    [NativeTypeName("void (*)(ke_node_ctx *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void> exit;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, const char *, ke_node_type_id *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, sbyte*, global::KernelEngine.Framework.Nodes.NodeTypeId*, KernelEngine.Result.Native.Result> find_type;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, ke_event_id, ke_entity, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::KernelEngine.Framework.Nodes.EventId, global::KernelEngine.Ecs.Entity, void*, nuint, KernelEngine.Result.Native.Result> raise_to;
}
