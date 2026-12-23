#ifndef KARNIX_PHYSICS_PHYSICS_2D_H_
#define KARNIX_PHYSICS_PHYSICS_2D_H_

#include <karnix/math/math.h>
#include <karnix/physics/body_2d.h>
#include <karnix/physics/shape_2d.h>
#include <karnix/result/result.h>
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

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
     * [interface] Receives the primitives a world draws of itself, in the world's own coordinates, each with the
     * colour the world gives what it shows. A sink holds no state the world reads and fails nothing: it draws, or
     * drops what it cannot.
     */
    typedef struct ke_physics_2d_debug_sink
    {
        void *handle;

        /**
         * A closed polygon, its vertices in counter-clockwise order.
         * @param vertices [array_of:count] Valid during the call.
         * @param count How many vertices there are.
         * @param color Red, green, blue and alpha, each in [0, 1].
         */
        void (*polygon)(struct ke_physics_2d_debug_sink *self, const ke_vec2 *vertices, uint32_t count, ke_vec4 color);

        /**
         * A circle, with the radius that turns with @p angle drawn so a rotation can be seen.
         * @param center The middle of the circle.
         * @param radius Its radius.
         * @param angle Radians, counter-clockwise positive, of the circle's body.
         * @param color Red, green, blue and alpha, each in [0, 1].
         */
        void (*circle)(struct ke_physics_2d_debug_sink *self, ke_vec2 center, float radius, float angle, ke_vec4 color);

        /**
         * A segment.
         * @param a One end.
         * @param b The other end.
         * @param color Red, green, blue and alpha, each in [0, 1].
         */
        void (*segment)(struct ke_physics_2d_debug_sink *self, ke_vec2 a, ke_vec2 b, ke_vec4 color);

        /**
         * A point, a contact for instance.
         * @param position Where it is.
         * @param size Its size in the world's own units.
         * @param color Red, green, blue and alpha, each in [0, 1].
         */
        void (*point)(struct ke_physics_2d_debug_sink *self, ke_vec2 position, float size, ke_vec4 color);
    } ke_physics_2d_debug_sink;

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
         * Finds a shape set created through ke_shape_sets_2d by its name, without taking a reference.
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
         * Gives up one reference taken with retain_shape_set. A set whose name was removed is destroyed
         * with its last reference; a body that was given the set keeps its fixtures.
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

        /**
         * Draws what the world holds to @p sink: the shapes of every body, and the points where bodies touch.
         * Called on the thread that steps the world; nothing is retained after it returns.
         * @param sink [borrowed] Receives each primitive during the call.
         * @return KE_OK, or KE_RESULT_INVALID_ARGUMENT for a null sink.
         */
        ke_result (*debug_draw)(struct ke_physics_2d *self, ke_physics_2d_debug_sink *sink);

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
