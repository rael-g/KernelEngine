#include <stddef.h>
#include <kernel_engine/framework/nodes.h>
const unsigned long long layout_values[] = {
    sizeof(ke_nodes),
    offsetof(ke_nodes, handle),
    offsetof(ke_nodes, commands),
    offsetof(ke_nodes, spawn),
    offsetof(ke_nodes, initial),
    offsetof(ke_nodes, carries),
    offsetof(ke_nodes, handles),
    offsetof(ke_nodes, raise),
    offsetof(ke_nodes, set_text),
    offsetof(ke_nodes, name),
    0,
};
