#ifndef KERNEL_ENGINE_PHYSICS_COMPONENT_FIELDS_H_
#define KERNEL_ENGINE_PHYSICS_COMPONENT_FIELDS_H_

#include <kernel_engine/ecs/component_field.h>
#include <kernel_engine/ecs/ecs.h>
#include <kernel_engine/physics/components.h>
#include <stdalign.h>
#include <stddef.h>
#include <stdint.h>

/// The fields of `ke_static_body2d_component` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_static_body2d_component_fields[] = {
    { "shapes", KE_VARIANT_STRING, offsetof(ke_static_body2d_component, shapes), sizeof(((ke_static_body2d_component *)0)->shapes), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "collision_layer", KE_VARIANT_INT, offsetof(ke_static_body2d_component, collision_layer), sizeof(((ke_static_body2d_component *)0)->collision_layer), { KE_VARIANT_INT, { .i = 1 } }, NULL, 0 },
    { "collision_mask", KE_VARIANT_INT, offsetof(ke_static_body2d_component, collision_mask), sizeof(((ke_static_body2d_component *)0)->collision_mask), { KE_VARIANT_INT, { .i = 4294967295 } }, NULL, 0 },
};

/// The fields of `ke_rigidbody2d_component` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_rigidbody2d_component_fields[] = {
    { "shapes", KE_VARIANT_STRING, offsetof(ke_rigidbody2d_component, shapes), sizeof(((ke_rigidbody2d_component *)0)->shapes), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "collision_layer", KE_VARIANT_INT, offsetof(ke_rigidbody2d_component, collision_layer), sizeof(((ke_rigidbody2d_component *)0)->collision_layer), { KE_VARIANT_INT, { .i = 1 } }, NULL, 0 },
    { "collision_mask", KE_VARIANT_INT, offsetof(ke_rigidbody2d_component, collision_mask), sizeof(((ke_rigidbody2d_component *)0)->collision_mask), { KE_VARIANT_INT, { .i = 4294967295 } }, NULL, 0 },
    { "linear_velocity", KE_VARIANT_VEC2, offsetof(ke_rigidbody2d_component, linear_velocity), sizeof(((ke_rigidbody2d_component *)0)->linear_velocity), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "angular_velocity", KE_VARIANT_FLOAT, offsetof(ke_rigidbody2d_component, angular_velocity), sizeof(((ke_rigidbody2d_component *)0)->angular_velocity), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "impulse", KE_VARIANT_VEC2, offsetof(ke_rigidbody2d_component, impulse), sizeof(((ke_rigidbody2d_component *)0)->impulse), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "gravity_scale", KE_VARIANT_FLOAT, offsetof(ke_rigidbody2d_component, gravity_scale), sizeof(((ke_rigidbody2d_component *)0)->gravity_scale), { KE_VARIANT_FLOAT, { .f = 1.0 } }, NULL, 0 },
    { "linear_damping", KE_VARIANT_FLOAT, offsetof(ke_rigidbody2d_component, linear_damping), sizeof(((ke_rigidbody2d_component *)0)->linear_damping), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "angular_damping", KE_VARIANT_FLOAT, offsetof(ke_rigidbody2d_component, angular_damping), sizeof(((ke_rigidbody2d_component *)0)->angular_damping), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "freeze_rotation", KE_VARIANT_BOOL, offsetof(ke_rigidbody2d_component, freeze_rotation), sizeof(((ke_rigidbody2d_component *)0)->freeze_rotation), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "collision_detection", KE_VARIANT_INT, offsetof(ke_rigidbody2d_component, collision_detection), sizeof(((ke_rigidbody2d_component *)0)->collision_detection), { KE_VARIANT_NULL, { 0 } }, (const char *const[]){ "discrete", "continuous" }, 2 },
};

/// The fields of `ke_kinematic_body2d_component` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_kinematic_body2d_component_fields[] = {
    { "shapes", KE_VARIANT_STRING, offsetof(ke_kinematic_body2d_component, shapes), sizeof(((ke_kinematic_body2d_component *)0)->shapes), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "collision_layer", KE_VARIANT_INT, offsetof(ke_kinematic_body2d_component, collision_layer), sizeof(((ke_kinematic_body2d_component *)0)->collision_layer), { KE_VARIANT_INT, { .i = 1 } }, NULL, 0 },
    { "collision_mask", KE_VARIANT_INT, offsetof(ke_kinematic_body2d_component, collision_mask), sizeof(((ke_kinematic_body2d_component *)0)->collision_mask), { KE_VARIANT_INT, { .i = 4294967295 } }, NULL, 0 },
    { "linear_velocity", KE_VARIANT_VEC2, offsetof(ke_kinematic_body2d_component, linear_velocity), sizeof(((ke_kinematic_body2d_component *)0)->linear_velocity), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "angular_velocity", KE_VARIANT_FLOAT, offsetof(ke_kinematic_body2d_component, angular_velocity), sizeof(((ke_kinematic_body2d_component *)0)->angular_velocity), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
};

/// How `ke_static_body2d_component` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_static_body2d_component_desc = { KE_COMPONENT_NAME_STATIC_BODY2D, sizeof(ke_static_body2d_component), alignof(ke_static_body2d_component), ke_static_body2d_component_fields, (uint32_t)(sizeof ke_static_body2d_component_fields / sizeof ke_static_body2d_component_fields[0]) };

/// How `ke_rigidbody2d_component` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_rigidbody2d_component_desc = { KE_COMPONENT_NAME_RIGIDBODY2D, sizeof(ke_rigidbody2d_component), alignof(ke_rigidbody2d_component), ke_rigidbody2d_component_fields, (uint32_t)(sizeof ke_rigidbody2d_component_fields / sizeof ke_rigidbody2d_component_fields[0]) };

/// How `ke_kinematic_body2d_component` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_kinematic_body2d_component_desc = { KE_COMPONENT_NAME_KINEMATIC_BODY2D, sizeof(ke_kinematic_body2d_component), alignof(ke_kinematic_body2d_component), ke_kinematic_body2d_component_fields, (uint32_t)(sizeof ke_kinematic_body2d_component_fields / sizeof ke_kinematic_body2d_component_fields[0]) };

/// How `ke_body2d_runtime_component` is registered: its name, size, alignment, and no field table.
static const ke_component_desc ke_body2d_runtime_component_desc = { KE_COMPONENT_NAME_BODY2D_RUNTIME, sizeof(ke_body2d_runtime_component), alignof(ke_body2d_runtime_component), NULL, 0 };

/// How the event raised to a body when a contact begins is registered: its name, size, alignment, and no field table.
static const ke_component_desc ke_collision_enter2d_event_desc = { KE_PHYSICS_EVENT_COLLISION_ENTER, sizeof(ke_collision2d), alignof(ke_collision2d), NULL, 0 };
/// How the event raised to a body when a contact ends is registered: its name, size, alignment, and no field table.
static const ke_component_desc ke_collision_exit2d_event_desc = { KE_PHYSICS_EVENT_COLLISION_EXIT, sizeof(ke_collision2d), alignof(ke_collision2d), NULL, 0 };

#endif
