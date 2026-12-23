#include <stddef.h>
#include <kernel_engine/ecs/ecs.h>
#include <kernel_engine/ecs/component_field.h>
const unsigned long long layout_values[] = {
    sizeof(ke_component_field),
    offsetof(ke_component_field, name),
    offsetof(ke_component_field, type),
    offsetof(ke_component_field, offset),
    offsetof(ke_component_field, size),
    offsetof(ke_component_field, default_value),
    offsetof(ke_component_field, enum_names),
    offsetof(ke_component_field, enum_count),
    sizeof(ke_component_desc),
    offsetof(ke_component_desc, name),
    offsetof(ke_component_desc, size),
    offsetof(ke_component_desc, alignment),
    offsetof(ke_component_desc, fields),
    sizeof(ke_component_meta),
    offsetof(ke_component_meta, cid),
    offsetof(ke_component_meta, size),
    offsetof(ke_component_meta, alignment),
    offsetof(ke_component_meta, fields),
    offsetof(ke_component_meta, field_count),
    0,
};
