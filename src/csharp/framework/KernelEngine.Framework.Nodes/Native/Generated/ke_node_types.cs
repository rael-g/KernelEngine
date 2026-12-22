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

public unsafe partial struct ke_node_types
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_node_types *, const ke_node_type_desc *, ke_node_type_id *)")]
    public delegate* unmanaged[Cdecl]<ke_node_types*, ke_node_type_desc*, global::KernelEngine.Framework.Nodes.NodeTypeId*, KernelEngine.Result.Native.Result> register_type;

    [NativeTypeName("ke_result (*)(struct ke_node_types *, const ke_event_desc *, ke_event_id *)")]
    public delegate* unmanaged[Cdecl]<ke_node_types*, ke_event_desc*, global::KernelEngine.Framework.Nodes.EventId*, KernelEngine.Result.Native.Result> register_event;

    [NativeTypeName("ke_result (*)(struct ke_node_types *, const char *, ke_node_type_id *)")]
    public delegate* unmanaged[Cdecl]<ke_node_types*, sbyte*, global::KernelEngine.Framework.Nodes.NodeTypeId*, KernelEngine.Result.Native.Result> find_type;

    [NativeTypeName("ke_result (*)(struct ke_node_types *, const char *, ke_part_id *)")]
    public delegate* unmanaged[Cdecl]<ke_node_types*, sbyte*, global::KernelEngine.Framework.Nodes.PartId*, KernelEngine.Result.Native.Result> find_part;

    [NativeTypeName("ke_result (*)(struct ke_node_types *, ke_node_type_id, const char *, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_node_types*, global::KernelEngine.Framework.Nodes.NodeTypeId, sbyte*, void*, nuint, KernelEngine.Result.Native.Result> add_root;
}
