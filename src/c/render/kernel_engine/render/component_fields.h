#ifndef KERNEL_ENGINE_RENDER_COMPONENT_FIELDS_H_
#define KERNEL_ENGINE_RENDER_COMPONENT_FIELDS_H_

#include <kernel_engine/ecs/component_field.h>
#include <kernel_engine/ecs/ecs.h>
#include <kernel_engine/render/components.h>
#include <stdalign.h>
#include <stddef.h>
#include <stdint.h>

/// The fields of `ke_camera` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_camera_fields[] = {
    { "fov", KE_VARIANT_FLOAT, offsetof(ke_camera, fov), sizeof(((ke_camera *)0)->fov), { KE_VARIANT_FLOAT, { .f = 60.0 } }, NULL, 0 },
    { "near_plane", KE_VARIANT_FLOAT, offsetof(ke_camera, near_plane), sizeof(((ke_camera *)0)->near_plane), { KE_VARIANT_FLOAT, { .f = 0.1 } }, NULL, 0 },
    { "far_plane", KE_VARIANT_FLOAT, offsetof(ke_camera, far_plane), sizeof(((ke_camera *)0)->far_plane), { KE_VARIANT_FLOAT, { .f = 1000.0 } }, NULL, 0 },
    { "orthographic_size", KE_VARIANT_FLOAT, offsetof(ke_camera, orthographic_size), sizeof(((ke_camera *)0)->orthographic_size), { KE_VARIANT_FLOAT, { .f = 5.0 } }, NULL, 0 },
    { "orthographic", KE_VARIANT_BOOL, offsetof(ke_camera, orthographic), sizeof(((ke_camera *)0)->orthographic), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "cull_mask", KE_VARIANT_INT, offsetof(ke_camera, cull_mask), sizeof(((ke_camera *)0)->cull_mask), { KE_VARIANT_INT, { .i = 4294967295 } }, NULL, 0 },
};

/// The fields of `ke_directional_light` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_directional_light_fields[] = {
    { "direction", KE_VARIANT_VEC3, offsetof(ke_directional_light, direction), sizeof(((ke_directional_light *)0)->direction), { KE_VARIANT_VEC3, { .v3 = { 0.2f, 1.0f, 0.5f } } }, NULL, 0 },
    { "color", KE_VARIANT_VEC3, offsetof(ke_directional_light, color), sizeof(((ke_directional_light *)0)->color), { KE_VARIANT_VEC3, { .v3 = { 1.0f, 1.0f, 1.0f } } }, NULL, 0 },
    { "intensity", KE_VARIANT_FLOAT, offsetof(ke_directional_light, intensity), sizeof(((ke_directional_light *)0)->intensity), { KE_VARIANT_FLOAT, { .f = 1.0 } }, NULL, 0 },
    { "ambient", KE_VARIANT_VEC3, offsetof(ke_directional_light, ambient), sizeof(((ke_directional_light *)0)->ambient), { KE_VARIANT_VEC3, { .v3 = { 0.2f, 0.2f, 0.2f } } }, NULL, 0 },
};

/// The fields of `ke_point_light` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_point_light_fields[] = {
    { "color", KE_VARIANT_VEC3, offsetof(ke_point_light, color), sizeof(((ke_point_light *)0)->color), { KE_VARIANT_VEC3, { .v3 = { 1.0f, 1.0f, 1.0f } } }, NULL, 0 },
    { "intensity", KE_VARIANT_FLOAT, offsetof(ke_point_light, intensity), sizeof(((ke_point_light *)0)->intensity), { KE_VARIANT_FLOAT, { .f = 1.0 } }, NULL, 0 },
    { "radius", KE_VARIANT_FLOAT, offsetof(ke_point_light, radius), sizeof(((ke_point_light *)0)->radius), { KE_VARIANT_FLOAT, { .f = 10.0 } }, NULL, 0 },
};

/// The fields of `ke_spot_light` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_spot_light_fields[] = {
    { "direction", KE_VARIANT_VEC3, offsetof(ke_spot_light, direction), sizeof(((ke_spot_light *)0)->direction), { KE_VARIANT_VEC3, { .v3 = { 0.0f, -1.0f, 0.0f } } }, NULL, 0 },
    { "color", KE_VARIANT_VEC3, offsetof(ke_spot_light, color), sizeof(((ke_spot_light *)0)->color), { KE_VARIANT_VEC3, { .v3 = { 1.0f, 1.0f, 1.0f } } }, NULL, 0 },
    { "intensity", KE_VARIANT_FLOAT, offsetof(ke_spot_light, intensity), sizeof(((ke_spot_light *)0)->intensity), { KE_VARIANT_FLOAT, { .f = 1.0 } }, NULL, 0 },
    { "range", KE_VARIANT_FLOAT, offsetof(ke_spot_light, range), sizeof(((ke_spot_light *)0)->range), { KE_VARIANT_FLOAT, { .f = 20.0 } }, NULL, 0 },
    { "inner_angle", KE_VARIANT_FLOAT, offsetof(ke_spot_light, inner_angle), sizeof(((ke_spot_light *)0)->inner_angle), { KE_VARIANT_FLOAT, { .f = 25.0 } }, NULL, 0 },
    { "outer_angle", KE_VARIANT_FLOAT, offsetof(ke_spot_light, outer_angle), sizeof(((ke_spot_light *)0)->outer_angle), { KE_VARIANT_FLOAT, { .f = 35.0 } }, NULL, 0 },
};

/// The fields of `ke_ambient_light` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_ambient_light_fields[] = {
    { "color", KE_VARIANT_VEC3, offsetof(ke_ambient_light, color), sizeof(((ke_ambient_light *)0)->color), { KE_VARIANT_VEC3, { .v3 = { 0.05f, 0.05f, 0.05f } } }, NULL, 0 },
};

/// The fields of `ke_mesh` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_mesh_fields[] = {
    { "mesh", KE_VARIANT_NAME, offsetof(ke_mesh, primitive), sizeof(ke_name), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "color", KE_VARIANT_VEC4, offsetof(ke_mesh, base_color), sizeof(((ke_mesh *)0)->base_color), { KE_VARIANT_VEC4, { .v4 = { 1.0f, 1.0f, 1.0f, 1.0f } } }, NULL, 0 },
    { "roughness", KE_VARIANT_FLOAT, offsetof(ke_mesh, roughness), sizeof(((ke_mesh *)0)->roughness), { KE_VARIANT_FLOAT, { .f = 1.0 } }, NULL, 0 },
    { "alpha_mode", KE_VARIANT_INT, offsetof(ke_mesh, alpha_mode), sizeof(((ke_mesh *)0)->alpha_mode), { KE_VARIANT_INT, { .i = 0 } }, (const char *const[]){ "opaque", "mask", "blend" }, 3 },
    { "alpha_cutoff", KE_VARIANT_FLOAT, offsetof(ke_mesh, alpha_cutoff), sizeof(((ke_mesh *)0)->alpha_cutoff), { KE_VARIANT_FLOAT, { .f = 0.5 } }, NULL, 0 },
    { "ior", KE_VARIANT_FLOAT, offsetof(ke_mesh, ior), sizeof(((ke_mesh *)0)->ior), { KE_VARIANT_FLOAT, { .f = 1.5 } }, NULL, 0 },
    { "distortion_strength", KE_VARIANT_FLOAT, offsetof(ke_mesh, distortion_strength), sizeof(((ke_mesh *)0)->distortion_strength), { KE_VARIANT_FLOAT, { .f = 0.05 } }, NULL, 0 },
    { "layers", KE_VARIANT_INT, offsetof(ke_mesh, layers), sizeof(((ke_mesh *)0)->layers), { KE_VARIANT_INT, { .i = 1 } }, NULL, 0 },
};

/// The fields of `ke_sprite2d` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_sprite2d_fields[] = {
    { "texture", KE_VARIANT_NAME, offsetof(ke_sprite2d, texture), sizeof(ke_name), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "region", KE_VARIANT_VEC4, offsetof(ke_sprite2d, region), sizeof(((ke_sprite2d *)0)->region), { KE_VARIANT_VEC4, { .v4 = { 0.0f, 0.0f, 1.0f, 1.0f } } }, NULL, 0 },
    { "size", KE_VARIANT_VEC2, offsetof(ke_sprite2d, size), sizeof(((ke_sprite2d *)0)->size), { KE_VARIANT_VEC2, { .v2 = { 1.0f, 1.0f } } }, NULL, 0 },
    { "pivot", KE_VARIANT_VEC2, offsetof(ke_sprite2d, pivot), sizeof(((ke_sprite2d *)0)->pivot), { KE_VARIANT_VEC2, { .v2 = { 0.5f, 0.5f } } }, NULL, 0 },
    { "flip_h", KE_VARIANT_BOOL, offsetof(ke_sprite2d, flip_h), sizeof(((ke_sprite2d *)0)->flip_h), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "flip_v", KE_VARIANT_BOOL, offsetof(ke_sprite2d, flip_v), sizeof(((ke_sprite2d *)0)->flip_v), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "color", KE_VARIANT_VEC4, offsetof(ke_sprite2d, color), sizeof(((ke_sprite2d *)0)->color), { KE_VARIANT_VEC4, { .v4 = { 1.0f, 1.0f, 1.0f, 1.0f } } }, NULL, 0 },
    { "alpha_mode", KE_VARIANT_INT, offsetof(ke_sprite2d, alpha_mode), sizeof(((ke_sprite2d *)0)->alpha_mode), { KE_VARIANT_INT, { .i = 0 } }, (const char *const[]){ "opaque", "mask", "blend" }, 3 },
    { "alpha_cutoff", KE_VARIANT_FLOAT, offsetof(ke_sprite2d, alpha_cutoff), sizeof(((ke_sprite2d *)0)->alpha_cutoff), { KE_VARIANT_FLOAT, { .f = 0.5 } }, NULL, 0 },
    { "attached", KE_VARIANT_BOOL, offsetof(ke_sprite2d, attached), sizeof(((ke_sprite2d *)0)->attached), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
};

/// How `ke_camera` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_camera_desc = { KE_COMPONENT_NAME_CAMERA, sizeof(ke_camera), alignof(ke_camera), ke_camera_fields, (uint32_t)(sizeof ke_camera_fields / sizeof ke_camera_fields[0]) };

/// How `ke_directional_light` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_directional_light_desc = { KE_COMPONENT_NAME_DIRECTIONAL_LIGHT, sizeof(ke_directional_light), alignof(ke_directional_light), ke_directional_light_fields, (uint32_t)(sizeof ke_directional_light_fields / sizeof ke_directional_light_fields[0]) };

/// How `ke_point_light` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_point_light_desc = { KE_COMPONENT_NAME_POINT_LIGHT, sizeof(ke_point_light), alignof(ke_point_light), ke_point_light_fields, (uint32_t)(sizeof ke_point_light_fields / sizeof ke_point_light_fields[0]) };

/// How `ke_spot_light` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_spot_light_desc = { KE_COMPONENT_NAME_SPOT_LIGHT, sizeof(ke_spot_light), alignof(ke_spot_light), ke_spot_light_fields, (uint32_t)(sizeof ke_spot_light_fields / sizeof ke_spot_light_fields[0]) };

/// How `ke_ambient_light` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_ambient_light_desc = { KE_COMPONENT_NAME_AMBIENT_LIGHT, sizeof(ke_ambient_light), alignof(ke_ambient_light), ke_ambient_light_fields, (uint32_t)(sizeof ke_ambient_light_fields / sizeof ke_ambient_light_fields[0]) };

/// How `ke_mesh` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_mesh_desc = { KE_COMPONENT_NAME_MESH, sizeof(ke_mesh), alignof(ke_mesh), ke_mesh_fields, (uint32_t)(sizeof ke_mesh_fields / sizeof ke_mesh_fields[0]) };

/// How `ke_sprite2d` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_sprite2d_desc = { KE_COMPONENT_NAME_SPRITE2D, sizeof(ke_sprite2d), alignof(ke_sprite2d), ke_sprite2d_fields, (uint32_t)(sizeof ke_sprite2d_fields / sizeof ke_sprite2d_fields[0]) };

/// How `ke_skybox` is registered: its name, size, alignment, and no field table.
static const ke_component_desc ke_skybox_desc = { KE_COMPONENT_NAME_SKYBOX, sizeof(ke_skybox), alignof(ke_skybox), NULL, 0 };

#endif
