using System.Numerics;

using global::KernelEngine.Ecs;
using global::KernelEngine.Physics;

using KernelEngine.Common.Native;
using KernelEngine.Result.Native;

namespace KernelEngine.Physics.Native;

public unsafe partial struct ke_physics_2d
{
    public void* handle;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_vec2)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, System.Numerics.Vector2, void> set_gravity;

    [NativeTypeName("void (*)(struct ke_physics_2d *, float)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, float, void> step;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, ke_body_type_2d, ke_vec2, ke_body_2d *)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.BodyType2D, System.Numerics.Vector2, global::KernelEngine.Physics.Body2d*, KernelEngine.Result.Native.Result> create_body;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.Body2d, void> destroy_body;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, const char *, const ke_shape_desc_2d *, uint32_t, ke_shape_set_2d *)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, sbyte*, global::KernelEngine.Physics.ShapeDesc2d*, uint, global::KernelEngine.Physics.ShapeSet2d*, KernelEngine.Result.Native.Result> create_shape_set;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, const char *, ke_shape_set_2d *)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, sbyte*, global::KernelEngine.Physics.ShapeSet2d*, KernelEngine.Result.Native.Result> find_shape_set;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, ke_shape_set_2d)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.ShapeSet2d, KernelEngine.Result.Native.Result> retain_shape_set;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, ke_shape_set_2d)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.ShapeSet2d, KernelEngine.Result.Native.Result> release_shape_set;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, ke_body_2d, ke_shape_set_2d, ke_collision_filter_2d, bool)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.Body2d, global::KernelEngine.Physics.ShapeSet2d, global::KernelEngine.Physics.CollisionFilter2d, bool, KernelEngine.Result.Native.Result> add_shape_set;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, float, float)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.Body2d, float, float, void> set_body_damping;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, bool)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.Body2d, bool, void> set_body_continuous;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, ke_contact_event_2d *, uint32_t, uint32_t *)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.ContactEvent2d*, uint, uint*, KernelEngine.Result.Native.Result> contacts;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, ke_body_state_2d *)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.Body2d, global::KernelEngine.Physics.BodyState2d*, void> get_body_state;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, ke_vec2, float)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.Body2d, System.Numerics.Vector2, float, void> set_body_position;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, ke_vec2)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.Body2d, System.Numerics.Vector2, void> set_body_velocity;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, ke_vec2)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.Body2d, System.Numerics.Vector2, void> apply_impulse;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, bool)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.Body2d, bool, void> set_body_fixed_rotation;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, float)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::KernelEngine.Physics.Body2d, float, void> set_body_gravity_scale;
}
