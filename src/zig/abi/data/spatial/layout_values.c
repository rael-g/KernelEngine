#include <stddef.h>
#include <karnix/ecs/transform.h>
#include <karnix/ecs/component_fields.h>
const unsigned long long layout_values[] = {
    sizeof(ke_node3d),
    offsetof(ke_node3d, position),
    offsetof(ke_node3d, rotation),
    offsetof(ke_node3d, scale),
    sizeof(ke_node2d),
    offsetof(ke_node2d, position),
    offsetof(ke_node2d, rotation),
    offsetof(ke_node2d, scale),
    offsetof(ke_node2d, depth),
    sizeof(ke_world_transform_component),
    offsetof(ke_world_transform_component, matrix),
    0,
};
