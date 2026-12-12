#ifndef KERNEL_ENGINE_PHYSICS_NODE_TYPES_H_
#define KERNEL_ENGINE_PHYSICS_NODE_TYPES_H_

#include <kernel_engine/physics/component_fields.h>
#include <kernel_engine/framework/spatial_node_types.h>
#include <stdalign.h>

/// What a body reads of a contact of its node that began: the other body, the normal and the relative velocity.
typedef ke_collision2d ke_collision_enter2d;
/// What a body reads of a contact of its node that ended.
typedef ke_collision2d ke_collision_exit2d;

/// How the event raised to a body when a contact begins is registered: addressed to that body.
static const ke_event_desc ke_collision_enter2d_desc = { KE_PHYSICS_EVENT_COLLISION_ENTER, sizeof(ke_collision2d), alignof(ke_collision2d), KE_EVENT_ADDRESSED };
/// How the event raised to a body when a contact ends is registered: addressed to that body.
static const ke_event_desc ke_collision_exit2d_desc = { KE_PHYSICS_EVENT_COLLISION_EXIT, sizeof(ke_collision2d), alignof(ke_collision2d), KE_EVENT_ADDRESSED };

/// A static body node is born on the first layer, meeting every layer.
static const ke_static_body2d ke_static_body2d_node_initial = { .collision_layer = 1, .collision_mask = 0xFFFFFFFFu };
/// A rigidbody node is born on the first layer, meeting every layer, at full gravity.
static const ke_rigidbody2d ke_rigidbody2d_node_initial = { .collision_layer = 1, .collision_mask = 0xFFFFFFFFu, .gravity_scale = 1.0f };
/// A kinematic body node is born on the first layer, meeting every layer.
static const ke_kinematic_body2d ke_kinematic_body2d_node_initial = { .collision_layer = 1, .collision_mask = 0xFFFFFFFFu };
/// A body's run-time state is born zeroed: no body yet, no shape set, nothing attached.
static const ke_body2d_runtime_component ke_body2d_runtime_node_initial = { 0 };

/// The components of the static body node type and how they are born.
static const ke_node_with ke_static_body2d_node_with[] = { { &ke_static_body2d_desc, &ke_static_body2d_node_initial }, { &ke_body2d_runtime_component_desc, &ke_body2d_runtime_node_initial }, { &ke_node2d_desc, &ke_transform2d_node_initial }, { NULL, NULL } };
/// The components of the rigidbody node type and how they are born.
static const ke_node_with ke_rigidbody2d_node_with[] = { { &ke_rigidbody2d_desc, &ke_rigidbody2d_node_initial }, { &ke_body2d_runtime_component_desc, &ke_body2d_runtime_node_initial }, { &ke_node2d_desc, &ke_transform2d_node_initial }, { NULL, NULL } };
/// The components of the kinematic body node type and how they are born.
static const ke_node_with ke_kinematic_body2d_node_with[] = { { &ke_kinematic_body2d_desc, &ke_kinematic_body2d_node_initial }, { &ke_body2d_runtime_component_desc, &ke_body2d_runtime_node_initial }, { &ke_node2d_desc, &ke_transform2d_node_initial }, { NULL, NULL } };

/// The node types physics' components make, for a host to register through `register_type`.
static const ke_node_type_desc ke_physics_node_types[] = {
    { .name = "static_body2d", .with = ke_static_body2d_node_with },
    { .name = "rigidbody2d", .with = ke_rigidbody2d_node_with },
    { .name = "kinematic_body2d", .with = ke_kinematic_body2d_node_with },
};

/// The number of entries in `ke_physics_node_types`.
#define KE_PHYSICS_NODE_TYPE_COUNT 3

#endif
