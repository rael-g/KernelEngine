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

public unsafe partial struct ke_node_type_desc
{
    [NativeTypeName("const char *")]
    public sbyte* name;

    [NativeTypeName("size_t")]
    public nuint fields_size;

    [NativeTypeName("size_t")]
    public nuint fields_alignment;

    [NativeTypeName("const ke_component_field *")]
    public Karnix.Ecs.Native.ke_component_field* fields;

    [NativeTypeName("const void *")]
    public void* initial;

    [NativeTypeName("const ke_node_with *")]
    public ke_node_with* with;

    [NativeTypeName("ke_node_ready_fn")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void*, Karnix.Result.Native.Result> ready;

    [NativeTypeName("ke_node_update_fn")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void*, float, Karnix.Result.Native.Result> update;

    [NativeTypeName("ke_node_update_fn")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void*, float, Karnix.Result.Native.Result> fixed_update;

    [NativeTypeName("ke_node_ready_fn")]
    public delegate* unmanaged[Cdecl]<ke_node_ctx*, void*, Karnix.Result.Native.Result> exit;

    [NativeTypeName("const ke_node_handler *")]
    public ke_node_handler* handlers;

    public void* user_data;
}
