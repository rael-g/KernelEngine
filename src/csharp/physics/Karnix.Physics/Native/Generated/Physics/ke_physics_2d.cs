using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Physics;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Physics.Native;

public unsafe partial struct ke_physics_2d
{
    public void* handle;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_vec2)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, System.Numerics.Vector2, void> set_gravity;

    [NativeTypeName("void (*)(struct ke_physics_2d *, float)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, float, void> step;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, ke_body_type_2d, ke_vec2, ke_body_2d *)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.BodyType2D, System.Numerics.Vector2, global::Karnix.Physics.Body2d*, Karnix.Result.Native.Result> create_body;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.Body2d, void> destroy_body;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, const char *, ke_shape_set_2d *)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, sbyte*, global::Karnix.Physics.ShapeSet2d*, Karnix.Result.Native.Result> find_shape_set;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, ke_shape_set_2d)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.ShapeSet2d, Karnix.Result.Native.Result> retain_shape_set;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, ke_shape_set_2d)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.ShapeSet2d, Karnix.Result.Native.Result> release_shape_set;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, ke_body_2d, ke_shape_set_2d, ke_collision_filter_2d, bool)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.Body2d, global::Karnix.Physics.ShapeSet2d, global::Karnix.Physics.CollisionFilter2d, bool, Karnix.Result.Native.Result> add_shape_set;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, float, float)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.Body2d, float, float, void> set_body_damping;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, bool)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.Body2d, bool, void> set_body_continuous;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, ke_contact_event_2d *, uint32_t, uint32_t *)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.ContactEvent2d*, uint, uint*, Karnix.Result.Native.Result> contacts;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, ke_body_state_2d *)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.Body2d, global::Karnix.Physics.BodyState2d*, void> get_body_state;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, ke_vec2, float)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.Body2d, System.Numerics.Vector2, float, void> set_body_position;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, ke_vec2)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.Body2d, System.Numerics.Vector2, void> set_body_velocity;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, ke_vec2)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.Body2d, System.Numerics.Vector2, void> apply_impulse;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, bool)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.Body2d, bool, void> set_body_fixed_rotation;

    [NativeTypeName("void (*)(struct ke_physics_2d *, ke_body_2d, float)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, global::Karnix.Physics.Body2d, float, void> set_body_gravity_scale;

    [NativeTypeName("ke_result (*)(struct ke_physics_2d *, ke_physics_2d_debug_sink *)")]
    public delegate* unmanaged[Cdecl]<ke_physics_2d*, ke_physics_2d_debug_sink*, Karnix.Result.Native.Result> debug_draw;
}
