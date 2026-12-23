#include <stddef.h>
#include <karnix/framework/components.h>
const unsigned long long layout_values[] = {
    sizeof(ke_hierarchy),
    offsetof(ke_hierarchy, parent),
    offsetof(ke_hierarchy, first_child),
    offsetof(ke_hierarchy, last_child),
    offsetof(ke_hierarchy, next_sibling),
    offsetof(ke_hierarchy, prev_sibling),
    sizeof(ke_node_name),
    offsetof(ke_node_name, name),
    sizeof(ke_event_target),
    offsetof(ke_event_target, node),
    0,
};
