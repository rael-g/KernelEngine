#include <stddef.h>
#include <kernel_engine/framework/node_ids.h>
const unsigned long long layout_values[] = {
    sizeof(ke_node_component),
    offsetof(ke_node_component, component),
    offsetof(ke_node_component, data),
    offsetof(ke_node_component, size),
    0,
};
