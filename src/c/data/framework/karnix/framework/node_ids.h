#ifndef KARNIX_FRAMEWORK_NODE_IDS_H_
#define KARNIX_FRAMEWORK_NODE_IDS_H_

#include <karnix/ecs/ecs.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /// [id] A part of a node, found by name with `find_part`: the same integer as a component id.
    typedef ke_component_id ke_part_id;

    /// [id] An event type registered with `register_event`: the same integer as a component id.
    typedef ke_component_id ke_event_id;

    /// [id] A node type registered with `register_type`: the same integer as a component id.
    typedef ke_component_id ke_node_type_id;

    /// [borrowed] A part a spawned node starts with in place of its type's initial value.
    typedef struct ke_node_part
    {
        ke_part_id      part;      ///< One of the parts the type carries.
        const void     *data;      ///< [array_of:size] The part's bytes, copied by the spawn.
        size_t          size;      ///< The part's registered size.
    } ke_node_part;

#ifdef __cplusplus
}
#endif

#endif
