#ifndef KERNEL_ENGINE_RENDER_UI_COMPONENT_FIELDS_H_
#define KERNEL_ENGINE_RENDER_UI_COMPONENT_FIELDS_H_

#include <kernel_engine/ecs/component_field.h>
#include <kernel_engine/ecs/ecs.h>
#include <kernel_engine/render/ui/components.h>
#include <stdalign.h>
#include <stddef.h>
#include <stdint.h>

/// The fields of `ke_ui_quad` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_ui_quad_fields[] = {
    { "texture_bits", KE_VARIANT_INT, offsetof(ke_ui_quad, texture_bits), sizeof(((ke_ui_quad *)0)->texture_bits), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "dst_x", KE_VARIANT_FLOAT, offsetof(ke_ui_quad, dst_x), sizeof(((ke_ui_quad *)0)->dst_x), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "dst_y", KE_VARIANT_FLOAT, offsetof(ke_ui_quad, dst_y), sizeof(((ke_ui_quad *)0)->dst_y), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "dst_w", KE_VARIANT_FLOAT, offsetof(ke_ui_quad, dst_w), sizeof(((ke_ui_quad *)0)->dst_w), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "dst_h", KE_VARIANT_FLOAT, offsetof(ke_ui_quad, dst_h), sizeof(((ke_ui_quad *)0)->dst_h), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "u0", KE_VARIANT_FLOAT, offsetof(ke_ui_quad, u0), sizeof(((ke_ui_quad *)0)->u0), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "v0", KE_VARIANT_FLOAT, offsetof(ke_ui_quad, v0), sizeof(((ke_ui_quad *)0)->v0), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "u1", KE_VARIANT_FLOAT, offsetof(ke_ui_quad, u1), sizeof(((ke_ui_quad *)0)->u1), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "v1", KE_VARIANT_FLOAT, offsetof(ke_ui_quad, v1), sizeof(((ke_ui_quad *)0)->v1), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "color", KE_VARIANT_VEC4, offsetof(ke_ui_quad, color), sizeof(((ke_ui_quad *)0)->color), { KE_VARIANT_VEC4, { .v4 = { 1.0f, 1.0f, 1.0f, 1.0f } } }, NULL, 0 },
};

/// The fields of `ke_label` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_label_fields[] = {
    { "font", KE_VARIANT_NAME, offsetof(ke_label, font), sizeof(ke_name), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "font_size", KE_VARIANT_FLOAT, offsetof(ke_label, font_size), sizeof(((ke_label *)0)->font_size), { KE_VARIANT_FLOAT, { .f = 32.0 } }, NULL, 0 },
    { "anchor", KE_VARIANT_VEC2, offsetof(ke_label, anchor), sizeof(((ke_label *)0)->anchor), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "offset", KE_VARIANT_VEC2, offsetof(ke_label, offset), sizeof(((ke_label *)0)->offset), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "color", KE_VARIANT_VEC4, offsetof(ke_label, color), sizeof(((ke_label *)0)->color), { KE_VARIANT_VEC4, { .v4 = { 1.0f, 1.0f, 1.0f, 1.0f } } }, NULL, 0 },
    { "text", KE_VARIANT_TEXT, offsetof(ke_label, text), sizeof(ke_text), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
};

/// How `ke_ui_quad` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_ui_quad_desc = { KE_COMPONENT_NAME_UI_QUAD, sizeof(ke_ui_quad), alignof(ke_ui_quad), ke_ui_quad_fields, (uint32_t)(sizeof ke_ui_quad_fields / sizeof ke_ui_quad_fields[0]) };

/// How `ke_label` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_label_desc = { KE_COMPONENT_NAME_LABEL, sizeof(ke_label), alignof(ke_label), ke_label_fields, (uint32_t)(sizeof ke_label_fields / sizeof ke_label_fields[0]) };

#endif
