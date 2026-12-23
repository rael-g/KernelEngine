#ifndef KARNIX_FRAMEWORK_COMPONENTS_H_
#define KARNIX_FRAMEWORK_COMPONENTS_H_

#include <karnix/ecs/ecs.h>
#include <karnix/ecs/variant.h>

#include <stdalign.h>

#ifdef __cplusplus
extern "C"
{
#endif

    typedef struct ke_hierarchy
    {
        ke_entity parent;
        ke_entity first_child;
        ke_entity last_child;
        ke_entity next_sibling;
        ke_entity prev_sibling;
    } ke_hierarchy;

    typedef struct ke_node_name
    {
        ke_name name; ///< Kept by address; NULL for a node without a name.
    } ke_node_name;

    /// The node an event is addressed to, beside the event's own component on the event's entity.
    /// An event with no node here is delivered to every node of the types that handle it.
    typedef struct ke_event_target
    {
        ke_entity node; ///< KE_ENTITY_INVALID addresses every node.
    } ke_event_target;

#define KE_PART_NAME_HIERARCHY "hierarchy"
#define KE_PART_NAME_NAME      "name"
#define KE_PART_NAME_EVENT_TARGET "event_target"

/// How `ke_hierarchy` is registered: its name, size, alignment, and no field table.
static const ke_component_desc ke_hierarchy_desc = { KE_PART_NAME_HIERARCHY, sizeof(ke_hierarchy), alignof(ke_hierarchy), NULL };
/// How `ke_node_name` is registered: its name, size, alignment, and no field table.
static const ke_component_desc ke_node_name_desc = { KE_PART_NAME_NAME, sizeof(ke_node_name), alignof(ke_node_name), NULL };

/// How `ke_event_target` is registered: its name, size, alignment, and no field table.
static const ke_component_desc ke_event_target_desc = { KE_PART_NAME_EVENT_TARGET, sizeof(ke_event_target), alignof(ke_event_target), NULL };

#ifdef __cplusplus
}
#endif

#endif
