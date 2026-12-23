using System.Numerics;

using global::Karnix.Ecs;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Ecs.Native;

public unsafe partial struct ke_ecs_commands
{
    public void* handle;

    [NativeTypeName("ke_result (*)(ke_ecs_commands *, ke_entity *)")]
    public delegate* unmanaged[Cdecl]<ke_ecs_commands*, global::Karnix.Ecs.Entity*, Karnix.Result.Native.Result> spawn;

    [NativeTypeName("ke_result (*)(ke_ecs_commands *, ke_entity, ke_component_id, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_ecs_commands*, global::Karnix.Ecs.Entity, global::Karnix.Ecs.ComponentId, void*, nuint, Karnix.Result.Native.Result> attach;

    [NativeTypeName("ke_result (*)(ke_ecs_commands *, ke_entity, ke_component_id)")]
    public delegate* unmanaged[Cdecl]<ke_ecs_commands*, global::Karnix.Ecs.Entity, global::Karnix.Ecs.ComponentId, Karnix.Result.Native.Result> detach;

    [NativeTypeName("ke_result (*)(ke_ecs_commands *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_ecs_commands*, global::Karnix.Ecs.Entity, Karnix.Result.Native.Result> despawn;

    [NativeTypeName("ke_result (*)(ke_ecs_commands *, ke_defer_fn, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_ecs_commands*, delegate* unmanaged[Cdecl]<ke_ecs*, void*, Karnix.Result.Native.Result>, void*, nuint, Karnix.Result.Native.Result> defer;
}
