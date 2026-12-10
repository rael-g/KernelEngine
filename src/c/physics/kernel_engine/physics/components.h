#ifndef KERNEL_ENGINE_PHYSICS_COMPONENTS_H_
#define KERNEL_ENGINE_PHYSICS_COMPONENTS_H_

#include <kernel_engine/math/math.h>
#include <kernel_engine/physics/physics_2d.h>
#include <kernel_engine/ecs/ecs.h>
#include <kernel_engine/ecs/transform.h>
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

#define KE_PHYSICS_SHAPE_SET_NAME_MAX 64

    /// [table]
    /// [node:Body2D,base:Node2D]
    /// A 2D rigid body. Holds the motion of its entity; its pose is the entity's
    /// ke_transform2d_component, which the body is created at, which moves it when written,
    /// and which the simulation writes each tick. The entity is the identity of the body: a
    /// caller never acquires, passes, or releases a body handle. The body is destroyed on the
    /// first update in which the entity no longer holds the component.
    typedef struct ke_body2d_component
    {
        /// Read when the body is created; a later change does not reach it.
        ke_body_type_2d type;
        ke_vec2         velocity;
        /// Added to the body's momentum before the next step, in newton-seconds, then cleared.
        /// Writes in between add up.
        ke_vec2         impulse;
        /// Radians per second, CCW positive.
        float           angular_velocity;
        /// Multiplies world gravity for this body alone. 1 = normal, 0 = weightless. Read when
        /// the body is created.
        float           gravity_scale; ///< [default:1]
        /// Keeps the body's angle fixed against every torque, including contacts. Read when the
        /// body is created.
        bool            fixed_rotation;

        /// [internal] The body for this entity, assigned when the component is reconciled.
        /// Callers do not write it.
        ke_body_2d      body;
    } ke_body2d_component;

    /// [table]
    /// [node:Collider2D,base:Node2D]
    /// One collision fixture, attached to the nearest ancestor that carries a
    /// ke_body2d_component. The fixture is attached by reconciling this component against
    /// the hierarchy. A caller never names a body.
    typedef struct ke_collider2d_component
    {
        ke_shape_kind_2d kind;
        /// Half-width and half-height from the node's origin. Read for a box shape.
        ke_vec2          half_extents; ///< [default:0.5 0.5]
        /// Read for a circle shape.
        float            radius; ///< [default:0.5]
        /// Mass per unit area. Drives the owning body's mass and inertia.
        float            density; ///< [default:1]
        /// Coulomb friction against other fixtures. 0 is frictionless.
        float            friction; ///< [default:0.3]
        /// Bounciness. 0 absorbs the impact, 1 returns all of it.
        float            restitution;
        /// Which of the 32 collision layers this shape occupies.
        uint32_t         layer; ///< [default:1]
        /// Which layers this shape tests against. Two shapes touch only when each
        /// one's layer bit is set in the other's mask.
        uint32_t         mask; ///< [default:4294967295]

        /// [internal] Whether the fixture has been attached to its body. Set once the
        /// ancestor body exists. Callers do not write it.
        bool             attached;
    } ke_collider2d_component;

    /// How a body is protected from tunnelling through thin shapes at speed.
    typedef enum ke_collision_detection_2d
    {
        KE_COLLISION_DETECTION_2D_DISCRETE   = 0, /**< Tested once per step. */
        KE_COLLISION_DETECTION_2D_CONTINUOUS = 1, /**< Swept along its motion, so it does not pass through a thin shape. */
    } ke_collision_detection_2d;

    /// [table]
    /// [node:StaticBody2D,base:Node2D]
    /// A body that never moves: floors, walls, bricks. It is destroyed with its node.
    typedef struct ke_static_body2d_component
    {
        /// [utf8] The name of the shape set its collision shapes come from.
        char     shapes[KE_PHYSICS_SHAPE_SET_NAME_MAX];
        /// Which of the 32 collision layers this body occupies.
        uint32_t collision_layer; ///< [default:1]
        /// Which layers this body tests against. Two bodies touch only when each one's layer bit
        /// is set in the other's mask.
        uint32_t collision_mask; ///< [default:4294967295]
    } ke_static_body2d_component;

    /// [table]
    /// [node:Rigidbody2D,base:Node2D]
    /// A body driven by forces, collisions and gravity. Its pose is the node's transform, which
    /// the simulation writes each fixed step.
    typedef struct ke_rigidbody2d_component
    {
        /// [utf8] The name of the shape set its collision shapes come from.
        char                      shapes[KE_PHYSICS_SHAPE_SET_NAME_MAX];
        /// Which of the 32 collision layers this body occupies.
        uint32_t                  collision_layer; ///< [default:1]
        /// Which layers this body tests against.
        uint32_t                  collision_mask; ///< [default:4294967295]
        /// Meters per second. Written by the simulation each step.
        ke_vec2                   linear_velocity;
        /// Radians per second, CCW positive. Written by the simulation each step.
        float                     angular_velocity;
        /// Added to the body's momentum before the next step, in newton-seconds, then cleared.
        /// Writes in between add up.
        ke_vec2                   impulse;
        /// Multiplies world gravity for this body alone. 1 = normal, 0 = weightless. Read when the
        /// body is created.
        float                     gravity_scale; ///< [default:1]
        /// How fast the linear velocity dies out on its own, in 1/s. Read when the body is created.
        float                     linear_damping;
        /// How fast the angular velocity dies out on its own, in 1/s. Read when the body is created.
        float                     angular_damping;
        /// Keeps the body's angle fixed against every torque, including contacts. Read when the
        /// body is created.
        bool                      freeze_rotation;
        /// Read when the body is created.
        ke_collision_detection_2d collision_detection;
    } ke_rigidbody2d_component;

    /// [table]
    /// [node:KinematicBody2D,base:Node2D]
    /// A body moved by its velocity alone: forces and gravity do not act on it, and it pushes what it touches.
    typedef struct ke_kinematic_body2d_component
    {
        /// [utf8] The name of the shape set its collision shapes come from.
        char     shapes[KE_PHYSICS_SHAPE_SET_NAME_MAX];
        /// Which of the 32 collision layers this body occupies.
        uint32_t collision_layer; ///< [default:1]
        /// Which layers this body tests against.
        uint32_t collision_mask; ///< [default:4294967295]
        /// Meters per second.
        ke_vec2  linear_velocity;
        /// Radians per second, CCW positive. Written by the simulation each step.
        float    angular_velocity;
    } ke_kinematic_body2d_component;

    /// What a body is told of a contact: the other body's node, the normal pointing from the other
    /// body to this one, and this body's velocity relative to the other's after the step.
    typedef struct ke_collision2d
    {
        ke_entity other;
        ke_vec2   normal;
        ke_vec2   relative_velocity;
    } ke_collision2d;

    /// What the three kinds of body share at run time, born zeroed and written by the simulation
    /// alone. Callers do not write it.
    typedef struct ke_body2d_runtime_component
    {
        /// The body of the node, assigned when the node is first seen.
        ke_body_2d      body;
        /// The shape set the body took, assigned once the name resolved.
        ke_shape_set_2d set;
        /// Whether the shapes have been attached to the body.
        bool            attached;
    } ke_body2d_runtime_component;

#ifdef __cplusplus
}
#endif

/// The name the `body2d` component is registered under.
#define KE_COMPONENT_NAME_BODY2D "body2d"
/// The name the `collider2d` component is registered under.
#define KE_COMPONENT_NAME_COLLIDER2D "collider2d"
/// The name of the event raised to a body when a contact with another body begins.
#define KE_PHYSICS_EVENT_COLLISION_ENTER "physics2d.collision_enter"
/// The name of the event raised to a body when a contact with another body ends.
#define KE_PHYSICS_EVENT_COLLISION_EXIT "physics2d.collision_exit"
/// The name the `static_body2d` component is registered under.
#define KE_COMPONENT_NAME_STATIC_BODY2D "static_body2d"
/// The name the `rigidbody2d` component is registered under.
#define KE_COMPONENT_NAME_RIGIDBODY2D "rigidbody2d"
/// The name the `kinematic_body2d` component is registered under.
#define KE_COMPONENT_NAME_KINEMATIC_BODY2D "kinematic_body2d"
/// The name the `body2d_runtime` component is registered under.
#define KE_COMPONENT_NAME_BODY2D_RUNTIME "body2d_runtime"

#endif
