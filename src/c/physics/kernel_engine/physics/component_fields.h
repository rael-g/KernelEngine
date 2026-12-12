#ifndef KERNEL_ENGINE_PHYSICS_COMPONENT_FIELDS_H_
#define KERNEL_ENGINE_PHYSICS_COMPONENT_FIELDS_H_

#include <kernel_engine/ecs/component_field.h>
#include <kernel_engine/ecs/ecs.h>
#include <kernel_engine/physics/components.h>
#include <stdalign.h>
#include <stddef.h>
#include <stdint.h>

/// The fields of `ke_static_body2d` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_static_body2d_fields[] = {
    { "shapes", KE_VARIANT_NAME, offsetof(ke_static_body2d, shapes), sizeof(ke_name), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "collision_layer", KE_VARIANT_INT, offsetof(ke_static_body2d, collision_layer), sizeof(((ke_static_body2d *)0)->collision_layer), { KE_VARIANT_INT, { .i = 1 } }, NULL, 0 },
    { "collision_mask", KE_VARIANT_INT, offsetof(ke_static_body2d, collision_mask), sizeof(((ke_static_body2d *)0)->collision_mask), { KE_VARIANT_INT, { .i = 4294967295 } }, NULL, 0 },
};

/// The fields of `ke_rigidbody2d` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_rigidbody2d_fields[] = {
    { "shapes", KE_VARIANT_NAME, offsetof(ke_rigidbody2d, shapes), sizeof(ke_name), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "collision_layer", KE_VARIANT_INT, offsetof(ke_rigidbody2d, collision_layer), sizeof(((ke_rigidbody2d *)0)->collision_layer), { KE_VARIANT_INT, { .i = 1 } }, NULL, 0 },
    { "collision_mask", KE_VARIANT_INT, offsetof(ke_rigidbody2d, collision_mask), sizeof(((ke_rigidbody2d *)0)->collision_mask), { KE_VARIANT_INT, { .i = 4294967295 } }, NULL, 0 },
    { "linear_velocity", KE_VARIANT_VEC2, offsetof(ke_rigidbody2d, linear_velocity), sizeof(((ke_rigidbody2d *)0)->linear_velocity), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "angular_velocity", KE_VARIANT_FLOAT, offsetof(ke_rigidbody2d, angular_velocity), sizeof(((ke_rigidbody2d *)0)->angular_velocity), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "impulse", KE_VARIANT_VEC2, offsetof(ke_rigidbody2d, impulse), sizeof(((ke_rigidbody2d *)0)->impulse), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "gravity_scale", KE_VARIANT_FLOAT, offsetof(ke_rigidbody2d, gravity_scale), sizeof(((ke_rigidbody2d *)0)->gravity_scale), { KE_VARIANT_FLOAT, { .f = 1.0 } }, NULL, 0 },
    { "linear_damping", KE_VARIANT_FLOAT, offsetof(ke_rigidbody2d, linear_damping), sizeof(((ke_rigidbody2d *)0)->linear_damping), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "angular_damping", KE_VARIANT_FLOAT, offsetof(ke_rigidbody2d, angular_damping), sizeof(((ke_rigidbody2d *)0)->angular_damping), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "freeze_rotation", KE_VARIANT_BOOL, offsetof(ke_rigidbody2d, freeze_rotation), sizeof(((ke_rigidbody2d *)0)->freeze_rotation), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "collision_detection", KE_VARIANT_INT, offsetof(ke_rigidbody2d, collision_detection), sizeof(((ke_rigidbody2d *)0)->collision_detection), { KE_VARIANT_NULL, { 0 } }, (const char *const[]){ "discrete", "continuous" }, 2 },
};

/// The fields of `ke_kinematic_body2d` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_kinematic_body2d_fields[] = {
    { "shapes", KE_VARIANT_NAME, offsetof(ke_kinematic_body2d, shapes), sizeof(ke_name), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "collision_layer", KE_VARIANT_INT, offsetof(ke_kinematic_body2d, collision_layer), sizeof(((ke_kinematic_body2d *)0)->collision_layer), { KE_VARIANT_INT, { .i = 1 } }, NULL, 0 },
    { "collision_mask", KE_VARIANT_INT, offsetof(ke_kinematic_body2d, collision_mask), sizeof(((ke_kinematic_body2d *)0)->collision_mask), { KE_VARIANT_INT, { .i = 4294967295 } }, NULL, 0 },
    { "linear_velocity", KE_VARIANT_VEC2, offsetof(ke_kinematic_body2d, linear_velocity), sizeof(((ke_kinematic_body2d *)0)->linear_velocity), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "angular_velocity", KE_VARIANT_FLOAT, offsetof(ke_kinematic_body2d, angular_velocity), sizeof(((ke_kinematic_body2d *)0)->angular_velocity), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
};

/// How `ke_static_body2d` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_static_body2d_desc = { KE_COMPONENT_NAME_STATIC_BODY2D, sizeof(ke_static_body2d), alignof(ke_static_body2d), ke_static_body2d_fields, (uint32_t)(sizeof ke_static_body2d_fields / sizeof ke_static_body2d_fields[0]) };

/// How `ke_rigidbody2d` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_rigidbody2d_desc = { KE_COMPONENT_NAME_RIGIDBODY2D, sizeof(ke_rigidbody2d), alignof(ke_rigidbody2d), ke_rigidbody2d_fields, (uint32_t)(sizeof ke_rigidbody2d_fields / sizeof ke_rigidbody2d_fields[0]) };

/// How `ke_kinematic_body2d` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_kinematic_body2d_desc = { KE_COMPONENT_NAME_KINEMATIC_BODY2D, sizeof(ke_kinematic_body2d), alignof(ke_kinematic_body2d), ke_kinematic_body2d_fields, (uint32_t)(sizeof ke_kinematic_body2d_fields / sizeof ke_kinematic_body2d_fields[0]) };

/// How `ke_body2d_runtime_component` is registered: its name, size, alignment, and no field table.
static const ke_component_desc ke_body2d_runtime_component_desc = { KE_COMPONENT_NAME_BODY2D_RUNTIME, sizeof(ke_body2d_runtime_component), alignof(ke_body2d_runtime_component), NULL, 0 };

/// How the event raised to a body when a contact begins is registered: its name, size, alignment, and no field table.
static const ke_component_desc ke_collision_enter2d_event_desc = { KE_PHYSICS_EVENT_COLLISION_ENTER, sizeof(ke_collision2d), alignof(ke_collision2d), NULL, 0 };
/// How the event raised to a body when a contact ends is registered: its name, size, alignment, and no field table.
static const ke_component_desc ke_collision_exit2d_event_desc = { KE_PHYSICS_EVENT_COLLISION_EXIT, sizeof(ke_collision2d), alignof(ke_collision2d), NULL, 0 };

#endif
