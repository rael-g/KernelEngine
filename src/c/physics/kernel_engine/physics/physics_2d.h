#ifndef KERNEL_ENGINE_PHYSICS_PHYSICS_2D_H_
#define KERNEL_ENGINE_PHYSICS_PHYSICS_2D_H_

#include <kernel_engine/math/math.h>
#include <kernel_engine/result/result.h>
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /** Opaque rigid-body handle owned by a ke_physics_2d instance. 0 is reserved as "invalid". */
    typedef struct ke_body_2d { uint32_t bits; } ke_body_2d;
#define KE_BODY_2D_INVALID ((ke_body_2d){ 0 })

    typedef enum ke_body_type_2d
    {
        KE_BODY_TYPE_2D_STATIC    = 0, /**< Never moves; infinite mass. Floors, walls. */
        KE_BODY_TYPE_2D_KINEMATIC = 1, /**< Moved by code (set_position/set_velocity), unaffected by forces. */
        KE_BODY_TYPE_2D_DYNAMIC   = 2, /**< Driven by forces, collisions, gravity. */
    } ke_body_type_2d;

    /**
     * Which of the 32 collision layers a fixture occupies, and which it tests
     * against. Two fixtures touch only when each one's layer bit is set in the
     * other's mask, so a mask written on one side alone never produces a contact.
     */
    typedef struct ke_collision_filter_2d
    {
        uint32_t layer;
        uint32_t mask;
    } ke_collision_filter_2d;

    /** The shapes a set holds. */
    typedef enum ke_shape_kind_2d
    {
        KE_SHAPE_KIND_2D_BOX    = 0, /**< Box, sized by half_extents. */
        KE_SHAPE_KIND_2D_CIRCLE = 1, /**< Circle, sized by radius. */
    } ke_shape_kind_2d;

    /** Opaque handle to an immutable shape set owned by a ke_physics_2d instance. 0 is reserved as "invalid". */
    typedef struct ke_shape_set_2d { uint32_t bits; } ke_shape_set_2d;
#define KE_SHAPE_SET_2D_INVALID ((ke_shape_set_2d){ 0 })

    /**
     * One shape of a set: its kind and size, where it sits against the body origin, and its
     * surface and mass.
     */
    typedef struct ke_shape_desc_2d
    {
        ke_shape_kind_2d kind;
        /** Half-width and half-height. Read for a box. */
        ke_vec2          half_extents;
        /** Read for a circle. */
        float            radius;
        /** Where the shape's center sits from the body origin. */
        ke_vec2          offset;
        /** Radians, CCW positive, about the offset center. */
        float            angle;
        /** Coulomb friction against other shapes. 0 is frictionless. */
        float            friction;
        /** Bounciness. 0 absorbs the impact, 1 returns all of it. */
        float            bounciness;
        /** Mass per unit area. Drives the body's mass and inertia. */
        float            density;
    } ke_shape_desc_2d;

    typedef enum ke_contact_kind_2d
    {
        KE_CONTACT_KIND_2D_BEGIN  = 0, /**< Two shapes started touching. */
        KE_CONTACT_KIND_2D_END    = 1, /**< Two shapes stopped touching. */
        KE_CONTACT_KIND_2D_IMPACT = 2, /**< Reported once for a contact that begins, when the bodies were closing along the normal, before the step, faster than the world's hit threshold. */
    } ke_contact_kind_2d;

    /**
     * One contact of a step between two bodies. The normal points from body_a to body_b.
     */
    typedef struct ke_contact_event_2d
    {
        ke_contact_kind_2d kind;
        ke_body_2d         body_a;
        ke_body_2d         body_b;
        ke_vec2            normal;
        /** Meters per second, the speed the bodies approached along the normal before the step. Meaningful on an impact, zero otherwise. */
        float              approach_speed;
    } ke_contact_event_2d;

    /**
     * Snapshot of a body's pose + motion at a point in time. Position is the body's local
     * origin in world space; angle is in radians.
     */
    typedef struct ke_body_state_2d
    {
        float x, y;
        float angle;             /**< radians, CCW positive */
        float velocity_x;
        float velocity_y;
        float angular_velocity;  /**< radians per second */
    } ke_body_state_2d;

    /**
     * A 2D rigid-body physics world. One instance is one world; several worlds take
     * several instances. Not thread-safe — call all methods on the same thread.
     */
    typedef struct ke_physics_2d
    {
        void *handle;

        /**
         * Sets world gravity (m/s^2). Default is (0, -9.81).
         */
        void (*set_gravity)(struct ke_physics_2d *self, ke_vec2 gravity);

        /**
         * Advances the simulation by dt seconds. Variable steps are accepted, but
         * deterministic replay requires the caller to supply a fixed one.
         */
        void (*step)(struct ke_physics_2d *self, float dt);

        /**
         * Creates a body at the given world position.
         * @param out_body [out] Receives the body; KE_BODY_2D_INVALID on failure.
         * @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null out_body, or
         *         KE_RESULT_OUT_OF_MEMORY.
         */
        ke_result (*create_body)(struct ke_physics_2d *self, ke_body_type_2d type, ke_vec2 position, ke_body_2d *out_body);

        /** Destroys the body and all its fixtures. Safe on KE_BODY_2D_INVALID. */
        void (*destroy_body)(struct ke_physics_2d *self, ke_body_2d body);

        /**
         * Creates an immutable shape set under a name, with one reference held by the caller.
         * @param name [utf8] The set's name, unique among live sets.
         * @param shapes [array_of:count] The shapes of the set, copied.
         * @param out_set [out] Receives the set; KE_SHAPE_SET_2D_INVALID on failure.
         * @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null name, shapes or out_set, no shape, or a
         *         shape with a size that is not finite and positive, KE_RESULT_ALREADY_EXISTS for a name a
         *         live set holds, or KE_RESULT_OUT_OF_MEMORY.
         */
        ke_result (*create_shape_set)(struct ke_physics_2d *self, const char *name, const ke_shape_desc_2d *shapes, uint32_t count, ke_shape_set_2d *out_set);

        /**
         * Finds a live shape set by name, without taking a reference.
         * @param name [utf8] The set's name.
         * @param out_set [out] Receives the set; KE_SHAPE_SET_2D_INVALID when none has the name.
         * @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null name or out_set, or KE_RESULT_NOT_FOUND.
         */
        ke_result (*find_shape_set)(struct ke_physics_2d *self, const char *name, ke_shape_set_2d *out_set);

        /**
         * Takes one more reference to the set.
         * @return KE_OK, or KE_RESULT_NOT_FOUND for a set that does not exist.
         */
        ke_result (*retain_shape_set)(struct ke_physics_2d *self, ke_shape_set_2d set);

        /**
         * Gives up one reference to the set; the last one destroys it and frees its name. A body
         * that was given the set keeps its fixtures.
         * @return KE_OK, or KE_RESULT_NOT_FOUND for a set that does not exist.
         */
        ke_result (*release_shape_set)(struct ke_physics_2d *self, ke_shape_set_2d set);

        /**
         * Attaches every shape of the set to the body, each placed at its own offset.
         * @param filter Layers the fixtures occupy and test against.
         * @param contact_events Whether contacts of these fixtures are reported by `contacts`; a
         *        contact is reported when either of its two sides opted in.
         * @return KE_OK, or KE_RESULT_NOT_FOUND for a body or a set that does not exist.
         */
        ke_result (*add_shape_set)(struct ke_physics_2d *self, ke_body_2d body, ke_shape_set_2d set, ke_collision_filter_2d filter, bool contact_events);

        /**
         * Sets how fast a body's motion dies out on its own, linear and angular, in 1/s. Bodies
         * start with none.
         */
        void (*set_body_damping)(struct ke_physics_2d *self, ke_body_2d body, float linear, float angular);

        /**
         * Turns continuous collision detection on or off for the body, so it does not tunnel through
         * thin shapes at speed. Bodies start with it off.
         */
        void (*set_body_continuous)(struct ke_physics_2d *self, ke_body_2d body, bool continuous);

        /**
         * Reads the contacts the last step produced, begin, end and impact, in the order they were
         * found. They stay valid until the next step; reading does not consume them.
         * @param out_events [out,array_of:capacity] Receives the contacts; may be NULL when @p capacity is zero.
         * @param capacity Maximum number of contacts to write.
         * @param out_count [out] Receives the number written, or the number needed when @p capacity is short.
         * @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null out_count, or KE_RESULT_OUT_OF_MEMORY
         *         when @p capacity is short, nothing written.
         */
        ke_result (*contacts)(struct ke_physics_2d *self, ke_contact_event_2d *out_events, uint32_t capacity, uint32_t *out_count);

        /**
         * Reads the body's current pose and motion.
         * @param out [out] Receives position, angle, and velocities.
         */
        void (*get_body_state)(struct ke_physics_2d *self, ke_body_2d body, ke_body_state_2d *out);

        /**
         * Teleports the body and skips collision response.
         */
        void (*set_body_position)(struct ke_physics_2d *self, ke_body_2d body, ke_vec2 position, float angle);

        /**
         * Sets linear velocity directly (m/s).
         */
        void (*set_body_velocity)(struct ke_physics_2d *self, ke_body_2d body, ke_vec2 velocity);

        /**
         * Applies a linear impulse (kg*m/s) at the body center.
         */
        void (*apply_impulse)(struct ke_physics_2d *self, ke_body_2d body, ke_vec2 impulse);

        /**
         * Locks or unlocks the body's rotation. A locked body keeps its current angle and
         * ignores every torque, including the one a contact imparts. Bodies start unlocked.
         */
        void (*set_body_fixed_rotation)(struct ke_physics_2d *self, ke_body_2d body, bool fixed);

        /**
         * Scales world gravity for this body alone. 1 leaves it at the world's value, 0
         * makes the body weightless, and a negative value makes it fall upward.
         */
        void (*set_body_gravity_scale)(struct ke_physics_2d *self, ke_body_2d body, float scale);

    } ke_physics_2d;

    /// [owner]
    typedef struct ke_physics_2d_handle
    {
        ke_physics_2d *ref;
        void (*destroy)(ke_physics_2d *self);
    } ke_physics_2d_handle;

/// Setting every 2D physics world reads, a number: the horizontal gravity it starts with, in metres per
/// second squared; set_gravity changes it later.
#define KE_PHYSICS_2D_SETTING_GRAVITY_X "gravity_x"
/// Setting every 2D physics world reads, a number: the vertical gravity it starts with, in metres per
/// second squared; set_gravity changes it later.
#define KE_PHYSICS_2D_SETTING_GRAVITY_Y "gravity_y"

#ifdef __cplusplus
}
#endif

#endif
