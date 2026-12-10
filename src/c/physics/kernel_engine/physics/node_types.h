#ifndef KERNEL_ENGINE_PHYSICS_NODE_TYPES_H_
#define KERNEL_ENGINE_PHYSICS_NODE_TYPES_H_

#include <kernel_engine/physics/component_fields.h>
#include <kernel_engine/framework/spatial_node_types.h>

/// A static body node is born on the first layer, meeting every layer.
static const ke_static_body2d_component ke_static_body2d_node_initial = { .collision_layer = 1, .collision_mask = 0xFFFFFFFFu };
/// A rigidbody node is born on the first layer, meeting every layer, at full gravity.
static const ke_rigidbody2d_component ke_rigidbody2d_node_initial = { .collision_layer = 1, .collision_mask = 0xFFFFFFFFu, .gravity_scale = 1.0f };
/// A kinematic body node is born on the first layer, meeting every layer.
static const ke_kinematic_body2d_component ke_kinematic_body2d_node_initial = { .collision_layer = 1, .collision_mask = 0xFFFFFFFFu };
/// A body's run-time state is born zeroed: no body yet, no shape set, nothing attached.
static const ke_body2d_runtime_component ke_body2d_runtime_node_initial = { 0 };

/// The components of the static body node type and how they are born.
static const ke_node_with ke_static_body2d_node_with[] = { { &ke_static_body2d_component_desc, &ke_static_body2d_node_initial, sizeof ke_static_body2d_node_initial }, { &ke_body2d_runtime_component_desc, &ke_body2d_runtime_node_initial, sizeof ke_body2d_runtime_node_initial }, { &ke_transform2d_component_desc, &ke_transform2d_node_initial, sizeof ke_transform2d_node_initial } };
/// The components of the rigidbody node type and how they are born.
static const ke_node_with ke_rigidbody2d_node_with[] = { { &ke_rigidbody2d_component_desc, &ke_rigidbody2d_node_initial, sizeof ke_rigidbody2d_node_initial }, { &ke_body2d_runtime_component_desc, &ke_body2d_runtime_node_initial, sizeof ke_body2d_runtime_node_initial }, { &ke_transform2d_component_desc, &ke_transform2d_node_initial, sizeof ke_transform2d_node_initial } };
/// The components of the kinematic body node type and how they are born.
static const ke_node_with ke_kinematic_body2d_node_with[] = { { &ke_kinematic_body2d_component_desc, &ke_kinematic_body2d_node_initial, sizeof ke_kinematic_body2d_node_initial }, { &ke_body2d_runtime_component_desc, &ke_body2d_runtime_node_initial, sizeof ke_body2d_runtime_node_initial }, { &ke_transform2d_component_desc, &ke_transform2d_node_initial, sizeof ke_transform2d_node_initial } };

/// The node types physics' components make, for a host to register through `register_type`.
static const ke_node_type_desc ke_physics_node_types[] = {
    { .name = "static_body2d", .with = ke_static_body2d_node_with, .with_count = 3 },
    { .name = "rigidbody2d", .with = ke_rigidbody2d_node_with, .with_count = 3 },
    { .name = "kinematic_body2d", .with = ke_kinematic_body2d_node_with, .with_count = 3 },
};

/// The number of entries in `ke_physics_node_types`.
#define KE_PHYSICS_NODE_TYPE_COUNT 3

#endif
