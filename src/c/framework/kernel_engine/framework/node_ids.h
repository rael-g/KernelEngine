#ifndef KERNEL_ENGINE_FRAMEWORK_NODE_IDS_H_
#define KERNEL_ENGINE_FRAMEWORK_NODE_IDS_H_

#include <kernel_engine/ecs/ecs.h>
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

    /// [borrowed] A component a spawned node starts with in place of its type's initial value.
    typedef struct ke_node_component
    {
        ke_component_id component; ///< One of the components the type carries.
        const void     *data;      ///< [array_of:size] The component's bytes, copied by the spawn.
        size_t          size;      ///< The component's registered size.
    } ke_node_component;

#ifdef __cplusplus
}
#endif

#endif
