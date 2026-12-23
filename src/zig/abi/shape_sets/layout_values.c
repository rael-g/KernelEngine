#include <stddef.h>
#include <kernel_engine/physics/shape_sets_2d.h>
const unsigned long long layout_values[] = {
    sizeof(ke_shape_sets_2d),
    offsetof(ke_shape_sets_2d, handle),
    offsetof(ke_shape_sets_2d, create),
    offsetof(ke_shape_sets_2d, remove),
    0,
};
