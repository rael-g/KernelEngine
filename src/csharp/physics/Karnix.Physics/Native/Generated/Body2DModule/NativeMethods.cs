using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Ecs;
using global::Karnix.Framework.Nodes;
using global::Karnix.Logger;
using global::Karnix.Physics;

using Karnix.Ecs.Native;
using Karnix.Framework.Nodes.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;

namespace Karnix.Physics.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_physics_body2d", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_physics_body2d_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result physics_body2d_create([NativeTypeName("ke_ecs *")] Karnix.Ecs.Native.ke_ecs* ecs, ke_physics_2d* physics, [NativeTypeName("ke_node_types *")] Karnix.Framework.Nodes.Native.ke_node_types* types, [NativeTypeName("ke_nodes *")] Karnix.Framework.Nodes.Native.ke_nodes* nodes, [NativeTypeName("ke_schedule *")] Karnix.Schedule.Native.ke_schedule* fixed_post_update, [NativeTypeName("ke_schedule_set_id")] uint fixed_post_update_set, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_module);

    [DllImport("ke_physics_body2d", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_physics_body2d_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* physics_body2d_parts([NativeTypeName("size_t *")] nuint* out_count);

    [DllImport("ke_physics_body2d", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_physics_body2d_set_log_callback", ExactSpelling = true)]
    public static extern void physics_body2d_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_physics_body2d", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_physics_nodes_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result physics_nodes_create([NativeTypeName("ke_node_types *")] Karnix.Framework.Nodes.Native.ke_node_types* types, [NativeTypeName("ke_owner *")] Karnix.Part.Native.ke_owner* out_owner);
}
