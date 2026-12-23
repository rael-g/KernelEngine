# Framework

This is a map: the pieces of the framework provider, what each receives and what it hands on. How a
piece works inside is on the generated page of its file. Contracts are under `framework/` of `src/c/api/` and `src/c/spi/`,
the provider under `src/zig/framework/`, the managed projection under `src/csharp/framework/`.

## The pieces

The framework is one provider, `ke_framework`, with one factory header per piece. A piece is reached
only through its vtable.

| piece | contract | factory | receives | hands on |
|---|---|---|---|---|
| input actions | `ke_input_actions`, `ke_input_action_states` | `ke_input_actions_create` | a configuration and the section it reads | named actions |
| action evaluation | `ke_owner` | `ke_input_actions_evaluation_create` | `ke_input_action_states`, `ke_input`, then the schedule and set its system joins | the "input.actions" system, evaluating the actions once per tick |
| scene hierarchy | `ke_owner` | `ke_scene_hierarchy_create` | `ke_ecs`, then the schedule and set its system joins | world matrices, through one system |
| scene tree | `ke_scene_tree` | `ke_scene_tree_create` | `ke_ecs` | nodes as entities |
| node types | `ke_node_types`, `ke_nodes` | `ke_node_types_create` | `ke_scheduler`, `ke_ecs`, `ke_scene_tree`, an optional `ke_input_actions` with its `ke_input_action_states` | node types and event types, the roots a program adds in code; through `ke_nodes`, spawning and raising for a system that is not a behaviour |
| node systems | `ke_owner` | `ke_node_types_systems_create` | `ke_node_types`, then a schedule and set for each of its four groups of systems | each behaviour a system of its schedule, for every type registered before or after |
| scene files | `ke_scene_files` | `ke_scene_files_create` | `ke_ecs`, `ke_node_types`, `ke_nodes`, `ke_asset_resolver`, `ke_io` | the nodes a scene file describes, the `scene_slot` node type, and `open` for the first slot |
| asset resolver | `ke_asset_resolver` | `ke_asset_resolver_create` | `ke_image_loader`, `ke_font_loader`, a project root, a `ke_io` | textures, meshes, materials, fonts; render service handles |

The managed side projects each of them as a class built by its factory: `DefaultInputActions`,
`DefaultSceneTree`, `DefaultNodeTypes`, `DefaultSceneFiles`, `DefaultAssetResolver`. The C# node
SDK over `ke_node_types` is mapped in `node-types.md`.

## What ties the pieces together

**The tree is a view over the ecs.** A node is an entity carrying the hierarchy, name and world
transform components. The hierarchy piece is a separate module the host makes over the same ecs and
one of its schedules; its system computes the world transforms the tree's nodes carry.

**The tree is made of nodes.** A node is an entity of one node type, and the type says which
parts it carries: its own fields and the parts it names in `with`. A node's children are nodes; a
behaviour walks the tree in nodes (`child`, `parent`, `first_child`) and reaches a part of any node
it holds with `part`, by an id the game found once with `find_part`.

**A node is born from its type.** `spawn` records a node carrying its type's tag, its fields and
the components its type names in `with`, each holding the type's initial value unless the spawn
gives another. A scene file is a list of spawns: `ke_scene_files` reads it and spawns through the
node types, then writes each authored block through the component's field table.

**A field table belongs to the ecs once registered.** `component_register` copies the table, names
included, so a table only has to live for the call that registers it.

**A scene changes by a slot.** A `scene_slot` node holds a scene file path; when the path differs
from the one it last instantiated, its children are destroyed and the file at the path is
instantiated under it. A program opens its first slot with `ke_scene_files.open`; a behaviour
changes the slot above it with `ctx->change_scene`.

**A node leaves through its exit.** `ctx->destroy` marks a node and its subtree as leaving; each
type's `exit` visits them in the next PreUpdate, and the "nodes.reap" system removes the
subtree once all of it has run its exit.

**The asset resolver holds the project root.** It is the one piece that interprets "res://"; the
scene files resolve a scene reference through it.

## What the parts agree on without a contract

- Component names: "transform", "transform2d", "world_transform", "hierarchy", "name",
  "scene_slot".
- A node type's tag is registered as "node.<name>", its fields as "<name>".
- Mesh paths: "res://primitives/quad", "plane", "cube", "sphere".
- System names: "input.actions", "scene.propagate_transforms" and "nodes.reap".
