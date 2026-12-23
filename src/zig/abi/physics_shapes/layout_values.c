#include <stddef.h>
#include <kernel_engine/physics/body_2d.h>
#include <kernel_engine/physics/shape_2d.h>
const unsigned long long layout_values[] = {
    sizeof(ke_body_2d),
    offsetof(ke_body_2d, bits),
    sizeof(ke_collision_filter_2d),
    offsetof(ke_collision_filter_2d, layer),
    offsetof(ke_collision_filter_2d, mask),
    sizeof(ke_shape_set_2d),
    offsetof(ke_shape_set_2d, bits),
    sizeof(ke_shape_desc_2d),
    offsetof(ke_shape_desc_2d, kind),
    offsetof(ke_shape_desc_2d, half_extents),
    offsetof(ke_shape_desc_2d, radius),
    offsetof(ke_shape_desc_2d, offset),
    offsetof(ke_shape_desc_2d, angle),
    offsetof(ke_shape_desc_2d, friction),
    offsetof(ke_shape_desc_2d, bounciness),
    offsetof(ke_shape_desc_2d, density),
    0,
};
