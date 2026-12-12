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

public unsafe partial struct ke_node_type_desc
{
    [NativeTypeName("const char *")]
    public sbyte* name;

    [NativeTypeName("size_t")]
    public nuint fields_size;

    [NativeTypeName("size_t")]
    public nuint fields_alignment;

    [NativeTypeName("const ke_component_field *")]
    public KernelEngine.Ecs.Native.ke_component_field* fields;

    [NativeTypeName("const void *")]
    public void* initial;

    [NativeTypeName("const ke_node_with *")]
    public ke_node_with* with;

    [NativeTypeName("ke_node_ready_fn")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void*, KernelEngine.Result.Native.Result> ready;

    [NativeTypeName("ke_node_update_fn")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void*, float, KernelEngine.Result.Native.Result> update;

    [NativeTypeName("ke_node_update_fn")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void*, float, KernelEngine.Result.Native.Result> fixed_update;

    [NativeTypeName("ke_node_ready_fn")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void*, KernelEngine.Result.Native.Result> exit;

    [NativeTypeName("const ke_node_handler *")]
    public ke_node_handler* handlers;

    public void* user_data;
}
