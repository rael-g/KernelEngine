#ifndef KERNEL_ENGINE_ECS_COMPONENT_FIELDS_H_
#define KERNEL_ENGINE_ECS_COMPONENT_FIELDS_H_

#include <kernel_engine/ecs/component_field.h>
#include <kernel_engine/ecs/ecs.h>
#include <kernel_engine/ecs/transform.h>
#include <stdalign.h>
#include <stddef.h>
#include <stdint.h>

/// The fields of `ke_node3d` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_node3d_fields[] = {
    { "position", KE_VARIANT_VEC3, offsetof(ke_node3d, position), sizeof(((ke_node3d *)0)->position), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "rotation", KE_VARIANT_QUAT, offsetof(ke_node3d, rotation), sizeof(((ke_node3d *)0)->rotation), { KE_VARIANT_QUAT, { .q = { 0.0f, 0.0f, 0.0f, 1.0f } } }, NULL, 0 },
    { "scale", KE_VARIANT_VEC3, offsetof(ke_node3d, scale), sizeof(((ke_node3d *)0)->scale), { KE_VARIANT_VEC3, { .v3 = { 1.0f, 1.0f, 1.0f } } }, NULL, 0 },
};

/// The fields of `ke_node2d` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_node2d_fields[] = {
    { "position", KE_VARIANT_VEC2, offsetof(ke_node2d, position), sizeof(((ke_node2d *)0)->position), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "rotation", KE_VARIANT_FLOAT, offsetof(ke_node2d, rotation), sizeof(((ke_node2d *)0)->rotation), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "scale", KE_VARIANT_VEC2, offsetof(ke_node2d, scale), sizeof(((ke_node2d *)0)->scale), { KE_VARIANT_VEC2, { .v2 = { 1.0f, 1.0f } } }, NULL, 0 },
    { "depth", KE_VARIANT_FLOAT, offsetof(ke_node2d, depth), sizeof(((ke_node2d *)0)->depth), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
};

/// How `ke_node3d` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_node3d_desc = { KE_COMPONENT_NAME_TRANSFORM, sizeof(ke_node3d), alignof(ke_node3d), ke_node3d_fields, (uint32_t)(sizeof ke_node3d_fields / sizeof ke_node3d_fields[0]) };

/// How `ke_node2d` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_node2d_desc = { KE_COMPONENT_NAME_TRANSFORM2D, sizeof(ke_node2d), alignof(ke_node2d), ke_node2d_fields, (uint32_t)(sizeof ke_node2d_fields / sizeof ke_node2d_fields[0]) };

/// How `ke_world_transform_component` is registered: its name, size, alignment, and no field table.
static const ke_component_desc ke_world_transform_component_desc = { KE_COMPONENT_NAME_WORLD_TRANSFORM, sizeof(ke_world_transform_component), alignof(ke_world_transform_component), NULL, 0 };

#endif
