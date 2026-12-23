# Physics

This is a map: the parts of the 2D physics domain, what each receives and what it hands on. How a
part works inside is on the generated page of its file. Contracts are under `physics/` of `src/c/api/` and `src/c/spi/`,
plugins under `src/zig/physics/`.

## The parts

| part | contract | plugin | receives | hands on |
|---|---|---|---|---|
| world | `ke_physics_2d`, `ke_shape_sets_2d` | box2d | a `ke_job_system` and its settings (`KE_PHYSICS_2D_SETTING_GRAVITY_X`, `KE_PHYSICS_2D_SETTING_GRAVITY_Y`), then body requests and `set_gravity`, and the shape sets a game makes by name | body ids, the set a name holds, body state and the contacts of a step |
| components | `ke_static_body2d`, `ke_rigidbody2d`, `ke_kinematic_body2d`, `ke_body2d_runtime_component` | none | scene fields, script writes | the description of a body, its shape set by name, and the run-time state the module keeps |
| node types | `ke_physics_node_types` | body2d | a `ke_node_types` | `static_body2d`, `rigidbody2d` and `kinematic_body2d`, each with its role's component, the run-time component and a transform |
| module | `ke_owner`; `ke_physics_body2d_create` | body2d | `ke_ecs`, `ke_physics_2d`, `ke_node_types`, `ke_nodes`, then the schedule and set its system joins | one system, and the components registered with their field tables |
| managed | `Box2DPhysics2D`, `PhysicsBody2D` | `KernelEngine.Physics` | what their factories take | the world and the module, the instances `physics` and `bodies` of the default composition |

**Game code edits components, never handles.** A body is a node of one of the three types; its
shapes are the name of a shape set the game made through `ke_shape_sets_2d`, written in
the `shapes` field. The body id the world returns is stored in the `ke_body2d_runtime_component`,
which the module alone writes, and is the only link between the two sides.

**The module is one system.** `ke_physics_body2d_create` registers "physics.body2d" on the schedule
and set of its hook, `fixed_post_update` in the default composition, after the scripts' fixed update,
so the world steps by the fixed step whatever the frame time. It reads and writes the three body
components, the run-time component and "transform2d".

**The transform is the pose.** The body components hold motion only. For each node, "physics.body2d"
creates the body at the position and rotation of "transform2d" when the run-time component has none,
attaches the shape set once its name resolves, pushes the transform, the velocity and a pending impulse
into the world when they differ from it, steps the world with the `dt` it is given, and pulls
velocities back into the component and position and angle into "transform2d". A body whose entity no
longer holds the component is destroyed, and its shape set released. After the step the contacts that
began or ended are raised, as `physics2d.collision_enter` and `physics2d.collision_exit`, to each of
the two nodes whose type lists the event; listing it is also what turns contact events on for the
node's shapes.

**The world is one thread's.** One `ke_physics_2d` is one world; its handles are the body's index
plus one, with `KE_BODY_2D_INVALID` as zero. The default composition makes it as the instance `physics`, with
the section "physics" as its settings, beside the `bodies` that sync them.

## What the parts agree on without a contract

- The system name "physics.body2d", and the log tags "box2d" and "physics.body2d".
- The section "runtime.physics_2d", which the SDKs hand to the world.
- Two shapes touch only when each one's `collision_layer` bit is in the other's `collision_mask`; the
  module builds the `ke_collision_filter_2d` from those two fields of the body.
- Which fields of the body components are read only when the body is created is a rule of the
  module (gravity scale, damping, freeze rotation, collision detection).
