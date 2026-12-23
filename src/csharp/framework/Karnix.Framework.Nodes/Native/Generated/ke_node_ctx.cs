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

public unsafe partial struct ke_node_ctx
{
    public void* handle;

    [NativeTypeName("bool (*)(ke_node_ctx *, ke_node_cursor *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, NodeCursor*, bool> next;

    [NativeTypeName("void *(*)(ke_node_ctx *, ke_entity, ke_part_id, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::Karnix.Ecs.Entity, global::Karnix.Framework.Nodes.PartId, nuint, void*> part;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, ke_text *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, sbyte**, sbyte*, Karnix.Result.Native.Result> set_text;

    [NativeTypeName("ke_name (*)(ke_node_ctx *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, sbyte*, sbyte*> name;

    [NativeTypeName("ke_entity (*)(ke_node_ctx *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::Karnix.Ecs.Entity, global::Karnix.Ecs.Entity> parent;

    [NativeTypeName("ke_entity (*)(ke_node_ctx *, ke_entity, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::Karnix.Ecs.Entity, sbyte*, global::Karnix.Ecs.Entity> child;

    [NativeTypeName("ke_entity (*)(ke_node_ctx *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::Karnix.Ecs.Entity, global::Karnix.Ecs.Entity> first_child;

    [NativeTypeName("ke_entity (*)(ke_node_ctx *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::Karnix.Ecs.Entity, global::Karnix.Ecs.Entity> next_sibling;

    [NativeTypeName("float (*)(ke_node_ctx *, const ke_action_ref *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, ActionRef*, float> axis;

    [NativeTypeName("bool (*)(ke_node_ctx *, const ke_action_ref *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, ActionRef*, bool> pressed;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, ke_node_type_id, const char *, ke_entity, const ke_node_part *, uint32_t, ke_entity *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::Karnix.Framework.Nodes.NodeTypeId, sbyte*, global::Karnix.Ecs.Entity, ke_node_part*, uint, global::Karnix.Ecs.Entity*, Karnix.Result.Native.Result> spawn;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::Karnix.Ecs.Entity, Karnix.Result.Native.Result> destroy;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, sbyte*, Karnix.Result.Native.Result> change_scene;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, ke_event_id, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::Karnix.Framework.Nodes.EventId, void*, nuint, Karnix.Result.Native.Result> raise;

    [NativeTypeName("void (*)(ke_node_ctx *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void> exit;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, const char *, ke_node_type_id *)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, sbyte*, global::Karnix.Framework.Nodes.NodeTypeId*, Karnix.Result.Native.Result> find_type;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, ke_event_id, ke_entity, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, global::Karnix.Framework.Nodes.EventId, global::Karnix.Ecs.Entity, void*, nuint, Karnix.Result.Native.Result> raise_to;

    [NativeTypeName("ke_result (*)(ke_node_ctx *, ke_node_each_fn, const void *, uint32_t)")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, delegate* unmanaged[Cdecl]<ke_node_each_ctx*, void*, void*, float, void>, void*, uint, Karnix.Result.Native.Result> parallel_for;
}
