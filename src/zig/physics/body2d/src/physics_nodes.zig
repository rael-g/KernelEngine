//! Registers physics' node types, the catalogue `ke_physics_node_types` describes, through a `ke_node_types`.

const std = @import("std");
const abi_ecs = @import("abi_ecs");
const abi_framework = @import("abi_framework");
const abi_part = @import("abi_part");
const abi_result = @import("abi_result");
const abi_physics_node_types = @import("abi_physics_node_types");
const abi_physics_components = @import("abi_physics_components");
const node_catalogue = @import("node_catalogue");

const R = @import("result").Result(.{});

/// The factory: registers every type of the catalogue through `types`, stopping at the first it refuses.
pub export fn ke_physics_nodes_create(types: ?*abi_framework.c.ke_node_types, out_owner: ?*abi_part.c.ke_owner) callconv(.c) abi_result.c.ke_result {
    const registry = types orelse return R.code(error.InvalidArgument);
    const collision_size = @sizeOf(abi_physics_components.c.ke_collision2d);
    const collision_alignment = @alignOf(abi_physics_components.c.ke_collision2d);
    const events = [_]abi_framework.c.ke_event_desc{
        .{ .name = abi_physics_components.c.KE_PHYSICS_EVENT_COLLISION_ENTER, .size = collision_size, .alignment = collision_alignment, .addressed = true },
        .{ .name = abi_physics_components.c.KE_PHYSICS_EVENT_COLLISION_EXIT, .size = collision_size, .alignment = collision_alignment, .addressed = true },
    };
    for (&events) |*event| {
        var id: abi_framework.c.ke_event_id = 0;
        const made = registry.register_event.?(registry, event, &id);
        if (made != R.ok) return made;
    }
    return node_catalogue.register(types, &abi_physics_node_types.c.ke_physics_node_types, out_owner);
}

const zsub = @import("zsub");

test "every physics' node type is registered through the node types it is given" {
    var types: zsub.For(abi_framework.c.ke_node_types) = undefined;
    try types.init();
    defer types.deinit();
    _ = types.when(.register_event).writesFresh(2);
    _ = types.when(.register_type).writesFresh(2);
    var owner: abi_part.c.ke_owner = undefined;
    try R.check(ke_physics_nodes_create(types.api(), &owner));
    try types.received(.register_event).times(2);
    try types.received(.register_type).times(abi_physics_node_types.c.KE_PHYSICS_NODE_TYPE_COUNT);
    owner.destroy.?(owner.ref);
}
