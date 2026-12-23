using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Physics;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Physics.Native;

public unsafe partial struct ke_physics_2d_debug_sink
{
    public void* handle;

    [NativeTypeName("void (*)(struct ke_physics_2d_debug_sink *, const ke_vec2 *, uint32_t, ke_vec4)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d_debug_sink*, System.Numerics.Vector2*, uint, System.Numerics.Vector4, void> polygon;

    [NativeTypeName("void (*)(struct ke_physics_2d_debug_sink *, ke_vec2, float, float, ke_vec4)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d_debug_sink*, System.Numerics.Vector2, float, float, System.Numerics.Vector4, void> circle;

    [NativeTypeName("void (*)(struct ke_physics_2d_debug_sink *, ke_vec2, ke_vec2, ke_vec4)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d_debug_sink*, System.Numerics.Vector2, System.Numerics.Vector2, System.Numerics.Vector4, void> segment;

    [NativeTypeName("void (*)(struct ke_physics_2d_debug_sink *, ke_vec2, float, ke_vec4)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d_debug_sink*, System.Numerics.Vector2, float, System.Numerics.Vector4, void> point;
}
