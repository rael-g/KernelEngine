#include <stddef.h>
#include <karnix/framework/node_ids.h>
const unsigned long long layout_values[] = {
    sizeof(ke_node_part),
    offsetof(ke_node_part, part),
    offsetof(ke_node_part, data),
    offsetof(ke_node_part, size),
    0,
};
