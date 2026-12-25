# Decisions

Each design decision of the engine with its reason, numbered in the order it was taken and dated. A decision
on origin is not rewritten: a change is a new decision that emends or supersedes it, and the old one is marked
with the number of the new. Where a domain has a normative specification, the specification wins
([conventions/docs.md](conventions/docs.md)).

## ABI

**D001. `struct_size` everywhere, at once (2026-11-13).** Every vtable, `_desc` and settings-carrying struct in
`src/c/` gets a first field `uint32_t struct_size`, filled by whoever creates it with `sizeof`. Never in some
contracts only. Evolution is by appending at the end; the check happens once, at the boundary that receives
the struct (factory, registration). A slot an old implementation lacks is refused at that boundary by whoever
needs it. A change of meaning is a new contract beside the old (COM, CLAP), never an edit. Projections hide
the field. A value an appended field takes for an old caller is a decision of its own (it touches "no defaults").
Order: kabic → headers → plugins → snapshot and gates.

**D002. Contract enums are open (2026-11-13).** A value is only ever added, never reused or removed; an
implementation receiving a value it does not know refuses with `KE_RESULT_NOT_SUPPORTED`. New vocabulary
enters without an extension mechanism.

**D003. A node's birth value is its type's `initial` (2026-11-19).** The single source of a component's
starting value is the `initial` of the node type, written by the type's author. Per-instance values come from
the scene, a spawn with values, or `ready`. `ke_component_field.default_value`, the `[default:]` tags in
contract headers and seeding defaults in `component_add` all go; `component_add` zeroes. A component added
directly with no node type (e.g. `ui_quad`) is a design question. Removing the field tables themselves
belongs to D021.

**D004. Simulation state outside the ECS is snapshottable (2026-11-13).** Every contract holding simulation
state outside the ECS (`ke_physics_2d` first) gets `snapshot`/`restore`, so rollback and undo work.

**D005. A setting is read once; what changes is a slot (2026-11-17).** `ke_configuration` has no
subscribe or change callback; it keeps `set_*` so code builds the configuration before creation.

**D027. A contract struct is an interface or data, never both (2026-12-10).** A struct with a function that
takes the struct itself (a slot) is an interface: slots and `handle`, nothing else. Any other struct is data;
a function pointer in it is a value (a callback, a `destroy`), never a slot. A callback that needs both
receives them as two arguments: the data struct and the interface. `ke_node_ctx`, `ke_schedule_ctx`,
`ke_async_ctx` and `ke_part` are split accordingly.

**D066. Work given to a system always reaches its callback, once, with a status (2026-12-24).** *Rule.* Whoever
hands `data` to a call that returns before the work ends learns when it is no longer used, by a call and never by
asking. Releasing the completion early changes nothing, since the news does not come through it.
*`dispatch` and `submit`.* The body is called exactly once after the slot succeeded. It is told a status: KE_OK, and
it does the work; any other, and it only gives back what `data` holds, for the work was cancelled before it started
(KE_RESULT_CANCELLED), could not start (the reason), or was still waiting when its system was destroyed
(KE_RESULT_CANCELLED). With a status other than KE_OK there are no dependency results, and the completion finishes
with that status, whatever the body returns. Work already running when it is cancelled still learns it by `cancelled`.
*`parallel_for`.* The range body runs only to do work, any number of times, none included. An `after`, optional, is
called exactly once when no range will run again, with what the work finished with.
*Order.* The last call happens before the completion finishes, so who waited knows it already happened. When the slot
itself fails nothing is called, and `data` stays with the caller.
*Owner.* What gives work whose callback uses it cancels that work and waits for its end before it is destroyed: the
last call always comes, and it must find its owner alive. Each instance answers for the work it gave.
*Precedent.* libuv's `after_work_cb`, called also after a cancel; the completion io_uring gives a cancelled request.
`MPI_Request_free` leaves the owner of the buffer without news, and its standard discourages it.
*GPU.* The two callbacks of the device keep the same promise.

**D065. Memory is a dependency a factory is given (2026-12-24).** *Contract.* `ke_allocator`, in `data/memory`,
has `alloc`, `resize` and `free`, each told the size of the block, and is called from any thread: a file opened on a
thread of the I/O is closed on another. It is the first dependency of a factory, and a slot of its part, which the
assembly binds as any other; a host that adds one allocator writes nothing more.
*Rule.* An implementation makes no heap of its own. Logging is the exception that needs none: it runs before any
instance exists, and writes its line in a buffer of fixed size.
*Arena.* Memory with one lifetime, such as the texts of one call, comes from an arena the implementation makes over
its allocator. An arena is not a contract: nobody outside sees it.
*Frame.* `ke_schedule_ctx` gives a system body an arena, as a `ke_allocator` whose `free` does nothing. What is taken
from it lives until the run of the schedule ends, so a system reads what one ordered before it left there. The schedule
owns the arenas, one for each call it hands out at once, over the allocator it was given, and empties them before its
next run. Two calls that run together never have the same one, so an arena needs no lock and a job never learns which
worker it is on. A body that divides its work with `parallel_for` keeps an arena for each worker index a range is told.
Work that outlives the run takes none of it.
*Implementation.* The first, `allocator_c`, is over `malloc`. One over CΔ's `Heap.General()` replaces it as the
default with the CΔ release that gives it a heap per thread; until then sharing it between threads is illegal, and no
provider changes when it does. Concurrency in an allocator is CΔ's to solve, never a provider's.
*Outside it.* What a library a provider wraps allocates by itself stays with the library: SDL takes one allocator for
the whole process, which is no choice of a provider's.
*Order.* The providers in CΔ take it now; those in Zig when One ABI opens them.
*Test.* Each provider is made, and called, with memory that runs out at its first block, its second, and so on: every
failure is `KE_RESULT_OUT_OF_MEMORY` and gives back all that was taken.

## Projections and languages

**D006. kabic's generic output first (2026-10-30, reaffirmed 2026-11-11/13).** Before an extension, ask why
the generic output does not suffice and whether the concept belongs to kabic's core. kabic never emits C;
C is written by hand and kabic projects it.

**D007. A generated project has no helper code (2026-11-19).** Legitimate hand code in projections is only
what has a personality of its own: the SDK, kabic extensions, generators. Ownership of a native handle is
kabic's: each generated wrapper carries a private owner over `SafeHandle`; no consumer supplies an owner
class.

**D008. No showcase language (2026-11-20).** Every language is a language; support may differ, labels do not
exist ("supported", "official", "experimental" are not used while the API is unversioned). C stays first
because it is the contract. A new language enters only once kabic is stable (existing backends untouched
across several new headers in a row), each with a minimal SDK. A visual language is a file loaded over the
API, not a kabic backend. When the SDK arc closes, `AGENTS.md` stops treating C# as the main game language.

**D009. kabic will be replaced by CΔ.** CΔ is designed and built in its own
repository with its own process; KernelEngine work does not touch it. Until it lands, kabic
stays the generator, and nothing more is invested in it than a defect demands.

**D022. The engine is written in CΔ, over C first contracts (2026-12-04).** Contracts stay C, made to be
consumed by C; CΔ's C export does no marshalling and refuses types that are not C ABI compatible, so a
contract written in CΔ has exactly the shape of its C header. No migration push: a new plugin is written in
CΔ, and a Zig plugin is moved to CΔ when it needs refactoring. The engine shows CΔ's whole potential.

**D023. One projection workflow, each language idiomatic (2026-12-04).** The contract carries C first plus
the semantic metadata CΔ reads; projections are generated from it with no per-language adjustment by the
engine. Each language comes out idiomatic, and a game is written the same way in C# and in CΔ. A C#
programmer is not made to handle spans, slices or allocators; how the C# projection looks is found out
when it is built.

**D024. The host and dependency injection pattern is shared (2026-12-04).** The native assembly composes
the engine; the host and DI pattern of C# carries over to CΔ, the same workflow in both.

**D010. `KE_NODE_EXTENDS` is debt (2026-11-25).** A node type is composition (name, fields, `with`,
behaviours), not inheritance; the macro is renamed to say composition (e.g. `KE_NODE_WITH`) and the C Pong
updated.

## Framework and games

**D011. Pong in C and C# is the metric for now (2026-11-09).** Games climb in complexity, each in C and C#,
C first; what they trip on becomes work. Pong in Zig and Lua waits for kabic's Zig surface.
Amended 2026-12-10: games climb in C and CΔ, C first.

**D012. Pause is a system condition; time scale is the host's or the game's `dt`.**

**D013. Waiting is a contract concept, not a language one (2026-11-20).** Gameplay sequencing (wait for
time, event, completion, animation) gets a primitive in the contract that C and Zig can use without
closures; C# `await` is a projection over it. The shape is still to design.

## Scenes

**D033. Scenes: overrides by path, variants as instances, slots that load asynchronously (2026-12-10).** A scene
is the prefab: a scene file instanced with `scene = "res://..."` is a reusable tree; persistence is the scene
outside the slots, and additive scenes are several `scene_slot` nodes. Neither is a new concept.
*Overrides.* A scene changes any node inside an instance through `[[override]]` entries, each naming a `path`
relative to the scene (`PaddleLeft/Visual`, at any depth) and the properties it sets, applied after the instance
is made, in file order. A path that does not exist is a load error; every error is reported at once.
*Variants.* A variant is a scene whose root is an instance of another scene, plus overrides; it follows every
change of the original, since instances resolve at load.
*Slots.* A `scene_slot` whose path changes requests the new scene's assets (D032) and keeps the old scene until
the new one is READY, then swaps; `unload_first` frees the old scene before loading, for scenes that do not fit
the memory budget together. It exposes `progress` (0 to 1, read-only) and raises `SceneLoaded`. A loading screen
is a scene in another slot that reads `progress`.
*Code first.* An override is `find_node` by path and a property write, a variant is `instantiate` and writes, a
slot change is writing `path`; the file only calls them.

**D034. Saving is persisting a subtree; the engine gives the mechanism, the game decides what to save
(2026-12-10).** Emended by D064. `ke_scene_files.save(node, path)` writes a live subtree as a scene file and `instantiate` reads it
back. A save that keeps some data is a node of the game's own type with the properties it wants, persisted
alone; a save of the whole world persists the world's root. The engine decides neither what is saved, nor when,
nor how many slots exist.
*What persists.* Only node properties. Each domain exposes as `state` fields the runtime state that matters (a
body's velocity, an animator's time, a source's playback position); a scene file does not set them, a save
writes and reads them. Hidden runtime components are not saved; they are rebuilt from the properties on
instantiation. Positions, velocities and times come back exact; the simulation does not continue bit for bit,
since a backend's internal state (cached contacts) is not a property, and bit-exact replay belongs to networking.
*By name.* A save records type, field and path, never offsets or ids. A field referring to a node is of the field
type `node`, written as the node's path and resolved on load; scenes and overrides use it as well.
*Robustness.* The write is atomic (a temporary file, then a rename) and keeps the previous save as `.bak`. A
header carries a checksum, the game's version and the packs and mods loaded with their hashes; a file failing its
checksum is refused whole. A missing field takes its type's `initial`; an unknown field is skipped; a field whose
type changed needs a migration the game registers by version, or is an error; a node of an unknown type is
dropped with its subtree; a path that does not resolve becomes null. Every such case goes into a report the load
returns, and the game decides whether to refuse, warn the player or go on. Save files carry no code.
*When.* `save` captures at a safe point (the end of the frame, commands applied), then writes through `ke_io`
and answers with a completion.
*Where.* A `user://` root of `ke_file_system` maps to the platform's user storage (SDL3's on consoles).
*Encoding.* The scene's text, compressed with zstd; a binary encoding of the same tree may come when a game needs
it. A save may name a base scene and write only overrides and removals (`[[remove]] path = ...`) against it; a
full snapshot is the default.

## Physics

**D028. Physics 2D: engine nodes on top, a contract any engine keeps below (2026-12-10).** *The contract.*
`ke_physics_2d` promises only what Box2D, Rapier and Chipmunk all keep: world gravity, a step with substeps,
and sleep; static, kinematic and dynamic bodies with velocity, force, impulse, torque, damping, gravity scale,
fixed rotation, continuous detection and mass; circle, box, convex polygon, capsule, segment and chain shapes,
each with an offset, friction, bounciness, density, `trigger` and `one_way`; a 32-bit layer and mask; hinge,
distance, spring, slider, wheel, fixed and target joints; raycast, shape cast and overlap by point, circle and
box, filtered by mask; a kinematic move and slide; contact begin and end, impact with its approach speed, and
trigger enter and exit, drained after the step. It promises no callback inside the solver and no per-pair
response matrix.
*The surface.* Bodies are engine node types: `StaticBody2D`, `Rigidbody2D`, `KinematicBody2D`, `Trigger2D`,
and `CharacterController2D`, whose velocity is the one desired: the engine slides it in the step and gives back
`is_grounded` and `collision_flags`. Each type has only the properties its role means. Joints are node types
too, `HingeJoint2D` and the rest, naming their bodies by path. No node requires a parent or a child of a given
type, and game code never sees a component.
*Shapes* (amended 2026-12-10). The property `shapes` names an immutable, shared shape set; the engine resolves
the name to the set, as it does a mesh. A scene declares a set inline (`[shape_set.<name>]`) or a property
names a file; code creates a set under a name through the same API.
*Layers.* `collision_layer` and `collision_mask`, 32 bits, written the same in code and in a file, as binary
literals in every sample.
*Events and queries*, with Unity's vocabulary: `CollisionEnter2D` and `CollisionExit2D` reach a body with a
`Collision2D` (the other node, the normal, the relative velocity); `TriggerEnter2D` and `TriggerExit2D` reach a
trigger. `Raycast`, `CircleCast`, `BoxCast`, `OverlapPoint`, `OverlapCircle` and `OverlapBox` are calls of the
node's context returning a `RaycastHit2D`.
These node types replace `body2d` and `collider2d`. The ladder implements it by rungs: Breakout (bodies, box
and circle, collision events, layers), Flappy (triggers), the 2D platformer (the character, the chain, one-way,
queries), joints when a game asks.

**D030. Physics 3D: the shape of D028 in three dimensions; deformables and particles are their own contracts
(2026-12-10).** *The contract.* `ke_physics_3d` promises only what Box3D, Jolt, PhysX, Bullet and Rapier all keep:
world gravity, a step with substeps, and sleep; static, kinematic and dynamic bodies with velocity, force, torque,
impulse, damping, gravity scale, locks per axis of rotation and of translation, continuous detection and mass;
sphere, box, capsule and convex hull shapes, plus triangle mesh and heightfield on static and kinematic bodies
only, each with an offset, friction, bounciness, density and `trigger`; a 32-bit layer and mask; fixed, hinge
(with motor and limits), slider, spherical (with cone and twist limits) and distance joints; raycast, sphere,
box and capsule cast, and overlap, filtered by mask; a kinematic move and slide; contact begin and end, impact with its approach speed,
and trigger enter and exit, drained after the step. Cylinders, six-degree joints, vehicles, soft bodies and
cloth are extensions. The factory takes the `ke_job_system`, and the step's parallel work runs on it.
*The surface* mirrors D028: `StaticBody3D`, `Rigidbody3D`, `KinematicBody3D`, `Trigger3D`,
`CharacterController3D`; `shapes` naming a shape set whose mesh and heightfield entries name assets;
`collision_layer` and `collision_mask` in bits; `CollisionEnter3D` and `CollisionExit3D` with a `Collision3D`,
`TriggerEnter3D` and `TriggerExit3D`; `Raycast`, `SphereCast`, `BoxCast`, `CapsuleCast` and the overlaps
returning a `RaycastHit3D`; `FixedJoint3D`, `HingeJoint3D`, `SliderJoint3D`, `SphericalJoint3D`,
`DistanceJoint3D`. Vehicles, ragdolls, destruction and buoyancy are built over this contract, never beside it.
*The boundary.* Rigid bodies that touch are solved by one engine per world. Deformables (cloth, soft bodies,
hair and ropes) and particles are their own contracts, each with its own library, fed every frame with collider
proxies (spheres, capsules, planes, an SDF) from the poses of the rigid bodies, one-way: a body pushes them, they
never push a body. Each gets its full design before the rung that needs it, as does navigation before the small
3D game.
*Implementations.* Box3D first, a C API with the architecture of the Box2D plugin; Jolt second, once a 3D game
runs, to prove the contract neutral.

## Audio

**D029. Audio: a platform device below, a portable mixer above, nodes on top (2026-12-10).** *Device.*
`ke_audio_device` is the platform: it opens an output and pulls samples from one source through a fill callback;
only it is ported per target. The `none` device pulls by the frame's `dt`.
*Mixer.* `ke_audio_mixer` is written once and reused on every target; it takes the device and registers as its
source. It promises only what every engine keeps: clips held in memory or streamed; voices started, stopped and
asked whether they play, and a voice's playback position, with volume, pitch and pan live, loop, fades and a delayed start; mixer groups in a
tree up to the master, with volume, mute, low-pass and high-pass; a listener and positioned voices with inverse,
linear or exponential attenuation between a minimum and a maximum distance. Reverb, compressor and EQ are
extensions. `mix` runs on the device's thread and every other slot on the game's; the mixer passes commands
between them without a lock.
*Surface.* Engine node types: `AudioSource`, `AudioSource2D` and `AudioSource3D`, with `clip`, `volume`,
`pitch`, `playing` and `mixer_group`, the role coming from the type, never from a blend; `AudioListener2D` and
`AudioListener3D`; `AudioMixerGroup`, whose parent node is its parent group, living in a scene that is not
unloaded. `clip` names an `AudioClip`, a resource declared in a scene or a file or created by code under a
name: one or more files drawn at random, a random range of pitch and volume, the loop, `load_type` (whole or
streamed) and the attenuation. A one-shot is a node spawned from a template with `release = when_done`; a
finished sound raises `AudioFinished`.
*Policy.* Voice limits, snapshots and ducking are game policy above the contracts.

## Animation

**D031. Animation: one mechanism that animates properties by name; skeletons below it (2026-12-10).**
*Clips.* An `AnimationClip` animates node properties by path and field name, found through the field tables
(D021), or bones, and carries events at times; a sprite's animation is a clip over its `frame`, with no node type
of its own. A clip is a resource with a name, declared in a scene or a file (glTF animations, `.anim.toml`) or
created by code under a name.
*Controller.* An `AnimatorController` resource describes states, transitions with conditions, blend trees,
layers with bone masks and root motion; code writes only parameters.
*Surface.* Engine node types: `Animator` (`controller` or a plain `clip`, `playing`, `speed`, the parameters;
raises `AnimationEvent` and `AnimationFinished`); `Tween`, a node spawned from a template with `target`,
`property`, `to`, `duration` and `easing`, released when done, as a one-shot sound; `SkinnedMesh3D`, whose
skeleton comes from the asset, bones being data in the skeleton and never nodes; `BoneAttachment3D`, a node
following a bone by name.
*Contract.* `ke_animation` holds clips and skeletons and samples and blends poses in batches on the
`ke_job_system`; it hands skin matrices to the render, which gains skinning (joint indices and weights in the
vertex, a matrix palette).
*Implementation.* ozz-animation behind a C shell in the plugin.
*Rungs.* The 2D platformer: property clips, sprite animation, `Tween`, a simple controller. The small 3D game:
skeletons, skinning, blend trees, attachments, root motion. The full render: IK, morph targets, spring bones.

## Assets

**D032. Assets: import to a ready format, one generic server, names the same in code and file (2026-12-10).** Emended by D064.
*Three moments.* Import turns a source into the runtime format: glTF meshes optimized and quantized, textures as
KTX2 with Basis and mips, transcoded at load to the GPU's format, short audio as PCM and long as Ogg or Opus for
streaming, fonts as atlases. It caches into `build/assets/`, keyed by the hash of the source, the importer's
version, the options and the platform; options exist only when not the default, in a `<file>.import.toml`
beside the source. In development a source is imported on first use, asynchronously, through a fast path
(RGBA8 with mips); a project setting previews the final quality. At runtime `ke_asset_server` reads through
`ke_io` and decodes on `ke_async`, never blocking; an asset is PENDING, then READY or FAILED. Packing imports
everything for the target into a pack (a table of contents, entries compressed with zstd and aligned for direct
reads) holding what the scenes and the project reach through the dependency graph, plus the assets code loads
by a computed name, which the project declares. The pack is one more implementation of `ke_file_system`: a game
reads loose files in development and the pack when shipped, through the same code.
*A generic server.* The asset domain knows no other domain. Each domain registers its kind: a loader, an
importer (which may live only in tools) and a typed handle its own contract declares (`ke_mesh_asset`,
`ke_audio_clip_asset`, `ke_shape_set_2d_asset`). Loaders only decode, on the CPU; the render uploads by asset id;
the CPU copy is freed once its consumer holds its own.
*Names.* Every asset has a name, the same in code and in a file: `res://path#label` for a file and its
sub-assets, a name given by code for what code creates. A node property always names. A scene declares assets
inline in a section named after the kind (`[shape_set.brick]`); such a declaration is a sub-asset of the scene
file, and a name in a scene resolves in the scene first, then globally. Identity is the path; renaming is the
editor's refactor. The variant gains an array type.
*Memory.* A node naming an asset holds a reference, released on its exit; an asset nobody references waits in an
LRU bounded by a memory budget, a setting, before it is freed. Mip and audio streaming come later, on the same
budgets.
*Failure.* A FAILED asset logs its cause and hands a neutral stand-in (a magenta texture, silence).
*Development.* `ke_io` gains file watching; a changed source is imported again, the asset's generation rises
and its consumers take it again.
*Model.* A `Model` node names a model file and creates its parts, hidden from the node tree.
*Libraries.* cgltf, ufbx (importer only), meshoptimizer, libktx with basisu, zstd, stb_image, miniaudio's
decoders.
*Plugin.* The server is a CΔ plugin, after the first CΔ plugin, with unit tests on substitutes from its first
commit.
It replaces the asset proposal of 2026-10-22; its per-frame marking gives way to references held by nodes.

**D064. A pack is an index and its entries, a large game is several packs, and the player's files are opened for
each call (2026-12-24).** Emends D032, D034 and D045.
*Pack.* D032's pack is one file: a version, an index sorted by path, and the entries in a deterministic order. An
entry that is compressed already (KTX2, whose levels are compressed one by one, audio, video) is stored as it is, so
a part of it is read at its offset; any other is one zstd frame with its checksum, read whole. Blocks inside an
entry come in a later version if a measurement asks. The index is checked whole when the pack opens, and a damaged
pack is refused then. No encryption.
*Several packs.* A pack is at most 1 GiB on every platform; a larger game is several, cut by the scenes that reach
the entries, what many scenes share in one of its own. They mount in the layers of D053, as a patch, a DLC or a mod
does. A path goes to the layer below only when a layer does not have it; any other failure is reported.
*Mounts.* `file_system_mounts` is one `ke_file_system` over several, each taking the paths that begin with its
prefix: `res://` for the packs and `user://` for the player's files. It is made whole when the game starts, so a DLC
or a mod installed later is there on the next start.
*Writing a pack.* `ke_pack_writer` is an API that takes files and writes a pack; the export and the editor call it, and
no game carries it. It comes with the pack, in the assets.
*Under the pack.* A pack is a `ke_file_system` that reads another one, and never knows where its bytes come from.
`res://` is read through SDL's streams, which seek, with the title storage kept open for a platform that has to mount
it; a platform package that needs another way replaces that one implementation, and the pack stays the same. Android
packages store a pack uncompressed.
*Player's files.* Every call opens the user storage, waits until it is ready and closes it, on an I/O thread, since
closing is what keeps a write. They live in a directory of their own there, `player/`, because a phone looks for the
files of the game in the same place first. `write_file` promises the earlier file only where the platform replaces a
file in one step; elsewhere the `.bak` and the checksum of D034 protect a save, so `save` writes the `.bak` before it
touches the file.

## Platforms

**D014. Platform abstraction goes through SDL3 (2026-11-21).** Window, input, gamepad,
touch, lifecycle, `ke_file_system` and the audio device are implemented over SDL3; GLFW and the `std` file
system leave once the SDL versions reach parity. `ke_io` and what is already agnostic stay off SDL; the GPU
gains an SDL_GPU implementation of `ke_gpu_device` (D042, amended 2026-12-11). The contracts stay ours.

**D015. Retro platforms: the engine fixes contracts, the community carries backends (2026-11-21/25).** One
GPU family at a time, the classic programmable family first; vtables are kept on every platform; a lighter
inline ECS may sit behind `ke_ecs`. Shelved.

**D016. C# on consoles is a property of C#, not an engine problem (2026-11-20).**

## Render

**D017. A second GPU backend proves the contract (2026-11-11/17).** `ke_gpu_device` has the WebGPU shape; a
Vulkan backend forces each decision to serve both. Image parity Vulkan × WebGPU becomes a gate; lavapipe
runs it without a GPU.

## Ecosystem and tooling

**D018. Editor and CLI share one API under them, language-agnostic (2026-11-09).** Their data comes from the
native tree and the field descriptions every language delivers alike. The CLI only touches manifests, never
game source. Writing a field by name moves out of the scene loader into an API the loader, editor and CLI
use.

**D019. Coverage is measured before it gates (2026-11-09/18).** Zig coverage runs under kcov with LLVM
codegen; a gate with a floor that only rises is decided after the merged report exists.

**D020. The Zig local cache is bounded and lives under `build/` (2026-11-20).** In order: `--cache-dir
build/zig-cache` on every invocation and ZLS pointed at the root `build.zig`; a size ceiling step; then a
redesign of how far base headers reach (needs an approved design before code).

**D021. Reflection comes from docir, for every game language; it waits for the editor (2026-11-19,
revised 2026-12-04).** The contract: a component's fields (name, type, offset, size, enum names) reach the
engine as a runtime table at registration, C first. The editor must read the types a game defines in the
game's own language, so the producer is one multi-language reader with one model: docir, which reads C, C#
(and so CΔ, a subset of C#) and Zig, and more languages later. A language's comptime (Zig's or CΔ's) only sees
what its own compiler compiles, which is why neither is the producer. Admission: docir stays useful to a C
library that never heard of the engine, fits read/link/write-query, and carries no engine concept. Its value
is the editor's: inspector, scene and prefab fields by name (D018), save and load, undo by field, hot reload
migration, data bridges to scripts, network replication, ABI layout checks. It is built when the editor arc
opens; until then a C game declares a component once through the C SDK's defines, and the engine's headers
keep their tables, checked by `check_component_fields`.

## Composition

**D025. No composition is the SDK's; templates and "the last added wins" (2026-12-05).** The engine is free
composition: the game composes it, never the SDK. `ke_composition_standard` goes, with its windowed and
headless compositions and their projections. A template is a composition like any other (a sequence of
`add_instance`, `bind`, `order`, code first, a file on top); the SDK may ship two or three, none required, and
a game adds the ones it wants before its own instances. Resolution rule in `ke_assembly`: a slot that takes one
instance with more than one candidate, and neither a `bind` nor a `set_default` choosing, takes the candidate
added last instead of failing as ambiguous; a template added later replaces an earlier one's piece, and the
game, added last, always wins. An instance that lost every slot it was a candidate for and that nothing else
consumes is not created. A template may include smaller ones; `desktop` is `runtime`, `render` and `audio` plus the window, the window
target and the window runner. The last added wins everywhere a composition can say a thing twice: an instance
name declared again replaces the earlier declaration, and every bind to that name follows it; a slot that takes
one instance takes the last instance bound to it; the last `set_default` of a contract is the default; a bind
repeated on a slot that takes many counts once. Resolve logs every replacement. A template added later, such as
one with an SDL window and render, replaces a larger template's pieces by redeclaring them. A part name or an
external name taken twice stays a failure. `KE_ASSEMBLY_FAILURE_AMBIGUOUS` leaves the contract and its value 4
is never reused (D002). Headless is not adding a window. The SDK's templates: `runtime` (job, async, io, input, world, schedules,
scheduler, layout, scene tree, node types), `render` (device, render, fonts, ui, labels, extraction history,
no target and no runner), `audio` (audio device, sound), `desktop` (as above) and `physics2d`.

## Tests

**D026. A test composes the engine, advances frames and queries the API; a frame is read back by its render
target (2026-12-06).** As Bevy, Godot, Unity and Unreal do: fixed `dt` and frame count, input injected at the
device, seeds fixed, and assertions by querying the world through the API, reached with `ke_assembly.get`,
never by parsing logs; a script file sits on top of that code. `ke_gpu_render_target` gains a slot `read`: the first call asks the next present to copy its frame and
answers `KE_RESULT_PENDING` until the copy completes, then hands the pixels (size and format are the
target's); no frame is copied unasked. The window target implements it for screenshots, the texture target
for goldens; the RenderDoc target answers `KE_RESULT_NOT_SUPPORTED`. The texture target becomes a part that
creates its own texture from settings. Recording and replaying a played session waits for the editor.

## Diagnostics

**D035. Diagnostics: immediate debug draw, a profiler of coarse zones, each domain drawing through a sink of its
own (2026-12-10).** *Debug draw.* `ke_debug_draw` draws in immediate mode: line, box, sphere, capsule, arrow and
text, in the world or on the screen, each with a colour and a duration (zero is one frame). It is callable from
any job, into a buffer per worker, without a lock. A render pass draws everything, its text with a small embedded
bitmap font kept for diagnostics only. A shipped build composes the `none` implementation. It is a service, not a
node.
*Domains.* A domain that can show itself defines its own sink of primitives in its own contract (physics:
`debug_draw(self, sink)` with polygons, circles, segments and points) and never names `ke_debug_draw`; a small
part bridges each sink to `ke_debug_draw`. Which domains draw is a setting.
*Profiler.* `ke_profiler` takes zone begin and end, a frame mark, plots and durations measured elsewhere. Zones
are coarse: the job system opens one per system and per job by name, with nothing written by the game, never one
per entity. The render measures GPU time with timestamp queries, an extension of the GPU contract (D042), and hands
durations, so the contract names no GPU type. The first implementation writes a buffer per worker and a Chrome/Perfetto trace file through `ke_io`, and
starts no thread. `none` costs only the call.
*Console.* The console is D049's, its development UI in `ke_tool_ui` (D039).

## Input

**D036. Input: the platform reports devices, actions map them portably, one actions instance per player
(2026-12-10).** *Platform.* `ke_input` is the platform, implemented over SDL3. It reports keyboard and mouse
(with the raw mouse delta), gamepads in the standard layout (SDL3's mapping database: buttons, sticks,
triggers), touch points, committed text in UTF-8 apart from keys and IME composition as its own event, and
device connection and removal as events. Each device has an id. Rumble and the cursor mode (shown, hidden,
locked, relative) are slots.
*Actions.* `ke_input_actions` binds through one slot, `bind(action, const ke_binding_desc *)`, whose descriptor is
a flat struct of a kind and the fields each kind uses, with no union. A binding carries triggers (press,
release, hold with a duration, tap with a maximum, multi-tap, chord requiring another action) and modifiers
(deadzone, scale, invert). A map of higher priority that uses a binding removes it from the maps below; a UI or a
pause menu blocks the game that way, with no code. Every schedule that reads actions (the frame, the fixed step)
has edges of its own, and a press is kept until that schedule's next tick. An edge also carries the fraction of the tick at which it happened
(sub-tick), read by D047's input and lag compensation. Nodes query actions in `update`;
actions are not events, which would add a frame of latency.
*Rebinding.* `listen(action)` captures the next input. A player's overrides live in a `user://` file in the same
format as the project's `[actions]`, applied over it and saved through D034. `binding_name(action, device kind)`
names the current binding, so a UI shows the right prompt.
*Players.* Each local player is an instance of `ke_input_actions` made in the composition, filtered to its
devices by `set_devices(ids)`. Joining on a button press is game or SDK code; the engine has no concept of a
player.
*Later, with no change of shape:* the gyroscope as another binding kind, touch gestures. An on-screen stick is
UI.

## Cameras

**D037. Cameras: `Camera2D` and `Camera3D` carry their behaviour as properties, compete for a named view by
priority, and nodes interpolate between fixed steps (2026-12-10).** *Nodes.* The `camera` type splits into
`Camera2D` and `Camera3D`, by role. Properties: projection (orthographic or perspective, size or field of view,
near, far); `view`, a name, empty for the main view; `viewport` (a normalized rectangle, full screen by
default), `order` and `target` (a named texture asset, D032); `cull_mask`, bits matched against the
`visibility_layer` of visual nodes.
*Following.* `follow` and `look_at` are fields of type `node` (D034); `offset`, `damping`, `deadzone` (a screen
rectangle in which the target moves without moving the camera) and, in 2D, `limits` the camera does not leave.
Keeping a 3D camera out of walls is an arm over the physics raycast, designed with the 3D milestone.
*Priority and blend.* Among the cameras of one `view`, the one with the highest `priority` is live, and its
`viewport` and `target` are the view's. When the live camera changes, position, rotation and field of view or
size blend over `blend` seconds; the projection switches at the start of the blend. A cutscene is a camera of
higher priority.
*Shake.* Code writes `shake` (0 to 1), which decays by `shake_decay` per second; the offset is proportional to its
square, drawn from continuous noise.
*Pixel art.* `pixel_snap` (2D) rounds the camera to the pixels of its target. Pixel-perfect output is a camera
rendering to a small `target`, shown by a screen node at an integer scale: composition, not a mode.
*Coordinates.* `screen_to_world` and `world_to_screen` per camera; in 3D, a ray from the screen for the physics
raycast.
*Order.* Cameras resolve following, blend and shake after physics and transform propagation and before
extraction, stated as component access.
*Interpolation.* `Node2D` and `Node3D` have `interpolate`: the framework keeps each such node's transform from the
last two fixed steps and hands the render the interpolated one, so a node moved in the fixed step does not stutter
at any frame rate; the world is shown up to one fixed step late. `reset_interpolation(node)` makes a jump
(respawn, room change) instant.
*Phasing.* Several views and render targets need the render to run its passes per view and come with the Render
arc; the platformer uses one view.

## Tilemaps

**D038. Tilemaps: a `TileSet` asset, one `TileMapLayer2D` node per layer, seamless merged collision, LDtk
imported (2026-12-10).** *TileSet.* A kind registered with the asset server (D032): the atlas and the tile size;
per tile, collision shapes (a shape set, D028), one-way, animation frames and custom data by name, read with
`tile_data(tile, name)`.
*Node.* `TileMapLayer2D` is one layer: `tileset`, `layout` (square now; isometric and hexagonal later, with no
change of shape), `visibility_layer`, `collision_layer` and `collision_mask`. Code edits it with `set_cell` and
`get_cell`. Several layers are several nodes. The cells live in the scene as one compacted field (run-length
encoded, base64).
*Chunks.* The layer is split into chunks of a size that is a setting. Each chunk is drawn as the implementation
chooses (a mesh per chunk first, an index texture resolved by a shader if needed); a changed cell rebuilds only
its chunk.
*Collision.* Contours are computed over the whole layer, merging tiles of one class (solid, one-way per
direction, physics material), and split into chain shapes per chunk with ghost vertices from the neighbouring
chunks, so neither tile seams nor chunk edges snag. A changed cell rebuilds only the contours it touches.
*Coupling.* The node's plugin receives the render and, optionally, physics through injection; a game without
physics has visual tilemaps, and no contract names another.
*LDtk.* An importer (D032) turns a `.ldtk` into a `TileSet` and a scene: tile layers become `TileMapLayer2D`
nodes, entity layers become nodes instanced from scenes (`res://scenes/<Identifier>.scene.toml` by default,
remapped by the import options; an entity with no scene is an import error). Autotiling and terrains are LDtk's.
Saving the file reloads the level while running. Tiled may come as another importer.

## UI

**D039. UI: `Control` nodes over a `ke_ui` backend, RmlUi first; shared text and draw list; tools in Dear ImGui
(2026-12-10).** *Nodes.* UI is `Control` nodes. Any `Control` lays out its children through properties, with no
container types: `layout` (row, column, or free with anchors), `gap`, `padding` and `align` on the parent;
`grow`, `min_size` and `max_size` on the child. Widgets are node types: first `Label`, `Button`, `Image`, `Panel`
(9-slice) and `ProgressBar`; later `TextField`, `Toggle`, `Slider`, `ScrollView`, `List` (virtualized) and
`Dropdown`. A `Canvas` root has `reference_size`, `scale_mode` (fit or expand) and `order`. Events `Pressed` and
`Changed` reach the nodes.
*Theme.* A `Theme` asset (D032) in TOML selects styles by type, class and state only (`[style.Button]`,
`[style.Button.hover]`, `[style.Button.primary]`), with no cascading selectors. `theme` passes from parent to
child; a property written on a node beats the theme.
*Input and focus.* The UI has an action map of high priority (D036). Focus moves to the nearest node in the
pressed direction; `focus_left` and its siblings (fields of type `node`) override it. The pointer hit-tests the
layout's rectangles.
*Text.* `ke_text` shapes with HarfBuzz and draws from MSDF atlases (msdfgen), with fallback fonts from the theme
and line breaking by libunibreak; a simpler stb_truetype implementation, Latin only, may exist. `Label` has
`rich` for simple markup. Localization tables are assets: `text_key` shows a translation, `text` is literal.
*Backend.* `ke_ui` is the backend contract, at element level: create an element, set a property, set a parent,
drain events, produce a draw list. A node types plugin maps `Control` nodes onto it, synchronized by field
changes, and back from the backend for values the player edits (a `TextField`'s `text`). The first
implementation wraps RmlUi behind a C shell: the theme becomes generated RCSS, a node's own properties inline
style, gamepad navigation feeds its `nav`, and `ke_text` implements its font engine interface. A composed
implementation of our own comes when a platform or a measured need asks for it; with it comes `ke_ui_layout`,
promising the flexbox subset Yoga and Clay both keep (direction, gap, padding, align, grow, minimum, maximum,
free placement), not defined before it has a consumer.
*Draw list.* `ke_draw_list` carries triangles, texture, clip rectangle and transform, with a sampling mode per
batch (plain or distance field); one render pass draws it for every producer. RmlUi's filters and masks wait for
render layers, and the theme does not expose them.
*Tools.* `ke_tool_ui` is Dear ImGui (through dcimgui) for the console's development UI and debug inspectors,
drawn through the same draw list. The console of D035 comes with diagnostics and does not wait for the game UI.

## 2D drawing

**D040. 2D drawing: draw order is the contract and batching the implementation's; parallax applied per view; 2D
lights over a white ambient (2026-12-10).** *Order.* `Node2D` has `z_index`, relative to its parent unless
`z_relative` is off; equal `z_index` keeps tree order; a node with `y_sort` orders its children by their global
y origin. The 2D pass batches instanced quads over the shared quad, joining only what is adjacent in that order;
the contract promises the order, never the batching.
*Parallax.* `Parallax2D` takes any children: `scroll_scale` (0 still, 1 with the world), `repeat_size` (endless
repetition), `autoscroll`. Its offset is applied at extraction for each view, from that view's interpolated
camera (D037), never to its transform: several views each see their own, and physics never sees the background
move.
*Lights.* `PointLight2D` (colour, energy, radius, falloff, an optional `texture` shaping it),
`DirectionalLight2D` and `AmbientLight2D`. `LightOccluder2D` takes `shapes`, a shape set (D028); tiles have
`occluder`, and the merged contours of D038 occlude as well. Lights and sprites match by `light_mask` bits. A
sprite may have a `normal_map`, packed by the importer at the same atlas coordinates as its colour. A sprite's
colour is its texture times (ambient plus lights), and the ambient is white by default: a scene with no light
node draws as before, and there is no lit mode to switch on. The shadow technique (1D shadow maps, signed
distance fields) is the implementation's. Light blend modes other than additive, and a separate shadow mask,
come later with no change of shape.

## Navigation

**D041. Navigation: `ke_navigation_2d` and `ke_navigation_3d` over Recast/Detour; agents compute, games move
(2026-12-10).** *Contracts.* Each covers what Recast/Detour, Godot's server and a grid A* all keep: path queries
with an area filter, the nearest point on the mesh and a raycast over it, agents with avoidance (a desired
velocity in, a safe velocity out), links, obstacles, area costs, and baking from triangles. The 3D implementation
is Recast/Detour behind a C shell; the 2D one bakes with Clipper2 (obstacles grown by the agent's radius, free
space triangulated) and queries with Detour. A grid A* for tilemaps may come as a second 2D implementation.
`ke_navigation_2d` serves games seen from above; side-view platformer enemies patrol with physics queries (D028),
and a graph of platforms and jumps would be another design.
*Geometry.* Navigation defines its own `ke_nav_geometry_sink` and names neither physics nor tilemaps; bridge
parts feed it from static colliders, solid tilemap cells (D038) and meshes.
*Profiles.* An agent profile is an asset (D032) with a radius, a height and a step, declared inline
(`[nav_agent_profile.giant]`) or created by code. A region bakes for every profile an agent uses; a new profile
is baked asynchronously by tiles, and its agents wait PENDING until it is ready.
*Nodes.* `NavigationRegion2D/3D`: `sources`, collision bits naming what is baked; its mesh is an asset baked at
import, or at runtime by tiles on `ke_async` for worlds that change. `NavigationAgent2D/3D` takes `target` (a
point, or a field of type `node`), `speed`, `profile`, `avoidance` and `area_costs`, and publishes the state
field `desired_velocity`, which the game applies to its body; it never moves anything itself.
`NavigationLink2D/3D`: two points and a cost; an agent reaching one raises `LinkReached` and waits until the game
writes `traversing_link = false`. `NavigationObstacle2D/3D` carves the mesh at runtime.
*Cost.* Agents update in the fixed step, and D037 smooths what is shown. Path queries run on the job system
within a budget of queries per frame, a setting; one over budget continues next frame, its agent PENDING. The
crowd updates as a single job.
*Out of the engine.* AI decision (behaviour trees, state machines) is game logic; the SDK may offer one when the
games show repetition.

## Render

**D042. Render: a core GPU contract and extensions, SDL_GPU as the second backend, techniques as pass plugins,
beautiful graphics in two steps (2026-12-11).** *GPU contract.* The core is what WebGPU and SDL_GPU both keep.
What only some backends have is an extension reached through `get_extension`: GPU timestamps, bindless, ray
query, mesh shaders, GPU-driven draw counts (`DrawIndirectCount`). A backend without one answers that it lacks
it, and every pass using it has a path without it or is not composed. Each backend translates bindings in its own
`ke_render_resource_binder`, and Slang emits each one's convention.
*Backends.* The WebGPU backend is written against `webgpu.h`: wgpu-native on native targets, the browser's
through emscripten on the web; wgpu-native's own features are extensions. SDL_GPU (Vulkan, D3D12, Metal) is the second backend, for
native platforms and consoles: Xbox (D3D12, GDK) and Switch (Vulkan, NDA fork) are documented, PlayStation is
unconfirmed. It comes after the L4 debt is paid (`gpu_commands` generic over the contract) and goes over the
contract of today; splitting `ke_gpu_device` waits until an extension asks for it. A Vulkan backend of our own,
or NVRHI, comes only when a technique needs an extension neither core backend has. D035's GPU durations are such
an extension.
*Techniques.* Each technique is a pass plugin; quality is the composition (which passes) plus each pass's
settings, never a quality enum. Algorithms are delegated at shader level: the shaders of Filament (Apache-2.0),
the FidelityFX SDK and XeGTAO (MIT) enter through Slang, some needing subgroup operations (an extension); their
CPU side is ours. A whole-renderer library (Filament) is refused: it starts threads of its own (rule 4) and does
not grow by pass plugins.
*Surface.* `Environment3D` carries sky, fog, exposure, tonemap and grading, ambient occlusion, bloom and GI as
properties; `EnvironmentVolume3D` takes a shape set, a `priority` and a blend on entry (as D037). 3D lights have
`shadows`. `ReflectionProbe3D`, `Decal3D` and `FogVolume3D` are nodes.
*Step 5a.* The L4 debt; blend state per target in the ABI; `ke.globals`, the samplers and the material template
catalogue; culling by bounds, automatic instancing, depth prepass, LOD generated by meshoptimizer at import
(D032) with dithered crossfade, pipelines precompiled at load from what packing knows (materials, passes, vertex
layouts); split-sum IBL, cascaded shadows with PCF and texel snapping in one atlas, spot and point shadows,
bloom, analytic sky (Hosek-Wilkie), reflection probes, FXAA; auto-exposure, the Khronos PBR Neutral tonemap with
a grading LUT, FSR1; the SDL_GPU backend.
*Step 5b.* Motion vectors, jitter and TAA; GTAO; temporal SSR; volumetric fog in froxels; FSR2.
*GI.* Baked irradiance probes and reflection probes, the bake tracing with Embree (Apache-2.0, CPU) at import;
lightmaps wait for a game that asks.
*Later.* SDF GI, ray tracing and the visibility buffer, each behind its extension.
Each item is done with its golden, and the second backend passes the same goldens.

## Particles

**D043. Particles: a `ke_particles` contract, effects as assets, Effekseer first, collision as an extension
(2026-12-11).** *Contract.* The core covers what Effekseer and a GPU simulation of our own both keep: play an
effect at a transform (answering an instance), move it, set its time scale, parameters and triggers by name, stop
with a fade or at once, ask whether it is alive, and draw data per view. Collision (against the depth buffer, and
against proxies fed through a sink of the particles' own, bridged from physics as in D035) is an extension.
Particles never push a body.
*Nodes.* `ParticleEmitter2D/3D` have `effect` (an asset, D032), `emitting`, `speed_scale` and `local_coords`, and
expose the effect's parameters as properties. A one-shot effect is a node spawned from a template and released
when done, raising `ParticlesFinished`. Emitters update every frame from the interpolated transform (D037). A
running effect is not saved (D034); it restarts from its node on load.
*Implementations.* A game composes one. Effekseer comes first: the MIT runtime behind a C shell, updated as a job
of ours with its own worker threads never launched, drawn through a renderer of ours over the GPU contract. It
plays imported `.efkefc` effects authored in Effekseer's editor, with dynamic inputs named by the import options.
Its built-in materials come first; custom node materials are an item of their own, tried through Slang. An effect
sorts as a whole against other transparent surfaces. A GPU simulation of our own in compute, for effects in TOML
as a stack of modules, comes when a game asks for volume or collision, and offers the collision extension. A
router composing several implementations by asset kind is named, and built when a game needs two.

## Soft bodies

**D044. Soft bodies: a `ke_soft_body_3d` contract in the physics domain, Jolt first, one-way collision through
kinematic proxies (2026-12-11).** *Contract.* `ke_soft_body_3d`, beside `ke_physics_3d` in `src/c/physics/`,
covers what Jolt, Chaos and PhysX's position-based solvers all keep: a body made from a mesh with one particle per
unique position (positions welded at import, D032, each render vertex pointing to its particle); pins; stiffness,
damping, mass, and pressure for volume; a wind input of its own; one-way collision against proxies fed through a
sink of its own, bridged from physics (a body pushes the cloth, the cloth never pushes a body, D030); deformed
positions and normals out. Self-collision, two-way interaction, tearing and a simulation mesh coarser than the
render mesh are extensions. Solver substeps are a setting.
*Implementation.* Jolt's soft bodies first, in a `PhysicsSystem` holding only the soft bodies and kinematic
proxies mirrored from the main physics; a kinematic proxy has infinite mass, which gives the one-way meaning with
no extra code. It runs on our `ke_job_system` and starts no thread. Only bodies passing a soft body's
`collision_mask` and near it are mirrored. A game whose main physics is Jolt shares one world, and two-way
interaction is then the extension.
*Nodes.* `Cloth3D` and `SoftBody3D`: `mesh`, stiffness, damping, `pressure` (`SoftBody3D` only),
`collision_mask`. Pinned vertices come from a `_PIN` vertex attribute in the glTF, painted in the modelling tool;
on a `SkinnedMesh3D` they take their skinned positions from `ke_animation` (D031), elsewhere `pin_to` (a field of
type `node`) carries them. `Rope3D`: `start` and `end` (fields of type `node`), its length and segments, drawn as
a tube the plugin generates.
*Wind.* `WindZone3D` (direction, strength, turbulence; global or bounded by a shape set). A small wind part
reads the zones and feeds each consumer's own wind input: soft bodies, particles (with the extension) and the
render's vegetation. No contract names another.
*Rate and state.* Soft bodies step in the fixed step; the render takes interpolated positions (D037) in a dynamic
vertex buffer. A soft body far from every camera stops simulating, by setting. Its state is not saved (D034); it
restarts from the rest pose on load.
*Out.* Real fluids (SPH, FLIP): water is the render's, spray is particles. 2D ropes are joint chains (D028).

## Platform

**D045. Platform over SDL3: one `platform_sdl` library, a runner that owns the loop where the system demands it,
storage mapped to `res://` and `user://`, Android first (2026-12-11).** Emended by D064. *Library.* `platform_sdl` exports the
factories of `ke_window`, `ke_input`, the audio device and `ke_file_system`. Events enter one internal queue per
consumer (window, input, audio), filled by pumping under the desktop runner and by `SDL_AppEvent` under the SDL
runner; each instance drains its own queue the same way in both. The SDL input takes the window by injection and
refuses, through `get_extension`, a window that is not SDL's, as a composition error. What SDL lets a hint switch
off stays off; its device and platform mechanisms follow D029.
*Runner.* A host writes three functions: init, one frame, quit. `runner_desktop` loops them; `runner_sdl`,
inside `platform_sdl`, drives them through SDL's main callbacks, which the browser, iOS and Android require. The
C and the SDK ship it as a template; a hand loop stays possible.
*Window.* `ke_window` gains lifecycle events (suspend, resume, low memory, focus lost and gained), the DPI scale
(read by D039's `Canvas`) and a screen mode (windowed, borderless fullscreen, exclusive). Several windows come
with the editor.
*Lifecycle.* The host raises `AppSuspended` and `AppResumed` as broadcasts in the tree, for the game to save
(D034) or pause; the render stops presenting while suspended; the audio device pauses itself; `LowMemory`
empties the asset LRU (D032). Each domain reacts through its own contract; the host only translates.
*Storage.* `res://` is `SDL_OpenTitleStorage` (read-only, the APK on Android); `user://` is
`SDL_OpenUserStorage` (D034's saves, under each platform's rules). D032's pack is a `ke_file_system` over
`res://`.
*Transition.* GLFW and the `std` file system leave once both Pongs and Breakout pass their tests over SDL.
*First target.* Android, for C and CΔ (C# elsewhere stays shelved). The NDK, the SDL Android project, Java and
Gradle enter through dependency management. The browser comes after, with the runner ready.
*Language.* The plugin is written in CΔ, with SDL3's headers annotated in `.ann` manifests; a `cdc` gap goes to
findings.

## Node surface

**D046. The node surface speaks of parts, names, text and references, never of components; a C game reads as
clean, idiomatic C11 (2026-12-12).** *Parts.* A node type still carries the parts its `with` names (no
inheritance). `ke_node_ctx.part(ctx, node, id, size)` returns a part of any node, or NULL for a node without it
or a size that is not the part's; the id is found once, at registration. `get`, `component`, `find_component`
and `ancestor` leave the context. The engine's part structs drop `_component` (`ke_rigidbody2d`, `ke_node2d`,
`ke_label`). Ids are typed by what they name: `ke_part_id`, `ke_event_id` and `ke_node_type_id`, the same
integer as a component id underneath. A part is found by name with `ke_node_types.find_part` (`KE_PART_NAME_*`),
once, by the game, for the parts it uses; `find_component` and `KE_COMPONENT_NAME_*` leave the node surface.
*Field types.* The variant gains three types, known to field tables, scene files and saves (D034):
- `ke_name`: an interned, immutable `const char *`, compared with `==`, for paths and identifiers.
- Text: a `const char *` the framework owns per node. It is read as a field and written only through `set_text`.
  The framework copies it on spawn and from `initial`, and frees it with the node.
- `ke_node_ref`: a path from the node, resolved when the scene loads. A path that does not resolve is a load
  error, reported with the others; an unwritten reference is invalid.

No part or game field holds a fixed char array.
*Descriptors.* The static tables of a descriptor (fields, `with`, handlers) end with a zeroed entry and carry no
count. `initial` is `fields_size` bytes, with no size of its own.
*Behaviours.* `update` and `fixed_update` take `dt`; `ready`, `exit` and handlers do not. A type lists its
handlers as `{event name, function, size}` entries, resolved at registration; each handler sees a cursor over
its own event. Registration refuses a size that is not the event's. The single `on` and its event list leave.
*Events.* An event's desc states its form, `KE_EVENT_ADDRESSED` (raised to one node, which alone reads it) or
`KE_EVENT_BROADCAST` (raised to none, read by every node whose type handles it). A domain declares its own
events in its own headers (the physics its collisions) as a name macro and a data type, never as data; the
plugin that registers an event keeps the id `register_event` gives it. A handler entry is plain C for every
event, `{ NAME, function, sizeof(type) }` or `{ NAME, function, 0 }`, and an event desc is a designated
initializer. `raise` and `raise_to` take the data as `const void *` and its size; each refuses the other form
and a size that is not the event's. An event without data has size 0 and is raised with `NULL, 0`. A handler
reads `node.event`.
*Actions.* An input action is only ever a `ke_action_ref` field. Its default name comes from the type's
`initial`, and a scene may rename it. It is resolved when the scene loads, and again when the action maps
change; `axis` and `pressed` take it as `const`. A name no map holds is not a load error: it reads 0 or false
and is logged once. `pressed_named` and `axis_named` leave the context.
*C SDK.* A macro exists where C11 lacks reflection or the plain form is too verbose, never to hide the API.
Reflection: `KE_STRUCT` and `KE_FIELD_TABLE` over a list `(S, F, P)`, where `F` is a member a file may set and
`P` state no file sets; `KE_FIELD`; `KE_NODE_FIELDS(type)` (the size, alignment and field table of a node type)
and `KE_EVENT_DATA(type)` (the size and alignment of an event's data), each expanding to designators inside a
designated initializer; no macro defines data in a header. Verbosity: `KE_TRY` and `KE_COUNT`. Functions:
`ke_sdk_set_textf` and `ke_sdk_label_textf(ctx, label_part, node, format, ...)`. The SDK is C11 without optional
features (no VLA). Everything else is plain C: `ctx->part(..., sizeof *body)`, `ctx->raise(ctx, id, &e, sizeof
e)`, designated initializers. Each language's SDK shapes the rest in its own way (CΔ by comptime, later).
*Gate.* The C Breakout, rewritten on this surface, is read and approved as a C developer would read it, before the C#
and CΔ follow.

## Network

**D047. Networking in three layers: a transport, and one contract per family of synchronisation, each a game
composes alone; authority is per node (2026-12-12).** *Domain.* `src/c/network/`. Every implementation is a
plugin written in CΔ, with the headers of the libraries it wraps annotated in `.ann` manifests.
*Transport.* `ke_network_transport` carries messages between peers.
- `host` (port, peer ceiling and channels from its settings), `connect(address)`, which gives a peer id, and
  `disconnect`. One instance holds any number of connections: client to server, a mesh of peers, server to
  server.
- Channels are declared at creation, each reliable ordered, unreliable sequenced or unreliable. `send(peer,
  channel, bytes)` and `broadcast`.
- `poll` never blocks and runs in a system of the frame; `next(out_event)` then gives connections,
  disconnections and messages, whose bytes live until the next `poll`.
- Per peer: round trip, loss and bytes, read by the replication and by D035.
- Unreliable means *may* be lost, never *must* be, so a reliable-only transport keeps the contract. Encryption,
  relay and NAT traversal are extensions (`get_extension`).
- Implementations in order: an in-process loopback with seeded latency, jitter and loss, which every test uses;
  ENet; WebRTC and WebSocket with D045's browser; GameNetworkingSockets when platform services want Steam's
  relay. A library's own mechanisms follow D029.

*Replication.* `ke_replication` is family (a): state flows from the peer with authority over a node to the peers
it is relevant to.
- *Authority.* Every replicated node has one authoritative peer and one owning player. A peer hosts one or more
  players (D036's `set_devices`). A server-authoritative game is the configuration where the server holds every
  authority. Transferring authority is an operation of the contract, and serves host migration, distributed
  authority and handing a node from one server to another.
- *Roles.* An instance is a server, a client, or a host that also plays, set by its settings.
- *Declaration.* `replicate(type, desc)` names, in code, the fields of a node type and of its parts that travel
  (`node2d.position`), each with an optional quantization and an `interpolate` mark. The project file sits on
  top (rule 9). The type's field table already gives the type, offset and size of each field.
- *Wire.* Field types decide how a field travels: a `ke_node_ref` as a network id, a `ke_name` as an index in a
  name table whose text is sent once, text as text. Network ids are global, prefixed by the peer that made them,
  so a node keeps its id across authorities. No game code sees a network id.
- *Where behaviours run.* A replicated type runs where its node has authority (the default) or everywhere (a
  HUD); a predicted type also runs inside the prediction. Game code holds no authority test.
- *Physics.* On a peer without authority, the body of a replicated, unpredicted node is moved by the replication
  as kinematic, and never simulated.
- *Spawn and scenes.* A node of a replicated type spawned by its authority appears on the peers it is relevant
  to. When the scene changes, the peers load the same scene, and the nodes its file makes match by path without
  a spawn message. The new scene replicates to a peer only after that peer reports `SceneLoaded` (D033).
- *State.* At each send (`send_rate`), a peer gets, on an unreliable channel, the fields that changed since the
  last state it acknowledged. A peer that joins late has acknowledged nothing and gets the whole state, with no
  special case.
- *Relevance and priority.* These are part of the core, not an option. Per peer, `set_relevant(node, peer,
  bool)`, a priority, and a bandwidth budget the priority fills; a far node updates less often. Policy is a
  swappable part (grid, distance, visibility, or the game's). The visibility policy is the anti-wallhack
  mechanism: what a peer cannot see is never sent.
- *Input.* Peers send the state of their players' actions every tick, with redundancy. On the authority,
  `ctx->pressed` and `ctx->axis` answer with the input of the node's owning player, so game code is the same
  with and without a network.
- *Events.* An event's desc gains a network direction, sent on a reliable channel: a broadcast from the
  authority reaches every peer; an addressed event from the authority reaches the owner's peer; an addressed
  event from a peer, on a node its player owns, reaches the authority, which treats it as a request.
- *Players.* `PlayerJoined` and `PlayerLeft` are broadcast events. The game decides what happens to the nodes of
  a player who left.
- *Serving.* Serialization per peer runs on the job system. A dedicated server is a composition with no window,
  render or audio; animation poses are evaluated on its CPU where hitboxes need them.

*Prediction.* Family (b), over (a).
- Every state carries the fixed-step tick. The authority echoes, per peer, the last input tick it applied.
- A peer runs the fixed step of the nodes it predicts (its players' nodes and the types declared `predicted`)
  with local input, keeps a history of their fields per tick, and on a divergent state restores that tick and
  re-simulates to the present.
- Physics prediction starts with kinematic bodies and code-driven character controllers. Predicting dynamic
  bodies is an extension of the physics contract, where an implementation can capture and restore its world.
- *Clock.* A predicting peer runs ahead of the authority by half the round trip plus a margin, by scaling its
  fixed step slightly. The same scale lets a loaded server dilate time.
- *Lag compensation.* Each input carries the tick and the interpolation fraction the peer was seeing. The
  authority keeps the collision shapes of relevant nodes for a window (a setting, the most a shot can rewind),
  and a physics query "as it was at T" answers a shot.

*Rollback.* `ke_rollback` is family (c): peer to peer, deterministic. Only inputs travel. Every tick the game
state is captured; a late input rolls back to its tick and re-simulates, and a missing remote input is predicted
by repeating the last one. A checksum per tick, exchanged between peers, detects a desync. A game that uses it
promises the fixed step only, deterministically configured physics, no reliance on the frame's `dt`, and the
same binary on every peer. Our own implementation, after GGPO's algorithm.
*Engine capabilities (b) and (c) need, designed now and built with (b):* the scheduler re-runs the fixed phase N
times for a set of nodes, and scales its fixed step; the ECS captures and restores component columns, copying
text fields (D046) as the spawn does.
*Outside the engine:* orchestrating many servers (zones, meshing, balancing), matchmaking and lobbies (platform
services), client-side anti-cheat, and blockchain ownership, which is a service like a store, not
synchronisation. Per-node authority and global ids keep them possible.
*Test.* An online Pong: one paddle per player, the ball and the score with the server. A headless test runs
server and client as two worlds in one process over the loopback with simulated latency and loss, and checks
that the client's ball converges with the server's within a tolerance.
*Order.* Transport (loopback, ENet); replication and the online Pong; the engine capabilities and prediction
with lag compensation; rollback when a rung of the ladder asks for it.

## Editing

**D048. Editing is an API first; a CLI, an MCP server and a web GUI are its clients (2026-12-12).** Emended by D060.
*Model.* `ke_edit` opens documents of two kinds:
- A tree: a scene, opened as an ECS world with no schedule, where nothing runs. A running game is the same
  world with its schedule, so one set of operations serves both. Each open node keeps its origin (the scene
  file it came from, and which fields are overridden, D033). Saving goes through `ke_scene_files.save` (D034)
  and writes only the differences against the scene an instance came from.
- Settings: the project file, action maps, themes and import settings, validated by `settings_schema`.

*Operations.* Set a field, add, remove, rename or reparent a node, instance a scene, override a field; set or
remove a settings key. Each returns `ke_result` and is validated. A transaction groups operations and reports
every error at once; a dry run reports without applying. Every operation keeps the old value the field table
reads, so undo is intrinsic: each entry records its client, a client's undo reverts its own last operation,
and an undo is refused, with the reason, when another client changed the same target since. Every change is
a serialisable message, and subscribers are notified of it.
*Addressing.* The protocol addresses nodes by path (`/Main/Paddle`, `%Paddle`). An in-process client may use
entities. While a document is open, a `ke_node_ref` is an entity and becomes a path only when saved, so
renaming never breaks a reference.
*Live world.* Operations on a running world are commands applied at the safe point between ticks (D034's). A
live change can be saved back into its document.
*Code and data.* The editor edits data (scene and settings files) and inspects what code made. It never
rewrites code.
*Preview.* A node type may register an `edit` behaviour, which runs in the edit world when a field of its node
changes, to preview what code builds. A type without one runs nothing.
*Reflection.* Node types, fields (type, initial value, range), parts, events, actions and commands (D049),
each with its documentation from docir.
*Protocol.* JSON-RPC 2.0 over stdio and WebSocket, served by a part that only a composition including it has.
It listens on localhost only, and requires a token given at launch.
*Clients.* `ke-edit`, a CLI. An MCP adapter, whose tools are the operations and commands, and whose resources
are the documents and the reflection. A web GUI served by the edit server, which comes with D045's browser
phase, its viewport the engine in WASM over WebGPU. Before that, editing is code, the CLI and MCP. A native
edit server always owns the files: it opens, saves, imports and watches them. Play-in-editor runs the game as
its own process, connected as a live world.
*Format.* A canonical scene format, which is what `save` writes and what a person would write, and
`ke-scene fmt`, so a GUI save never rewrites a hand-written file.

## Commands and console

**D049. Commands are callbacks the game registers; the console is a client with a swappable evaluator; every
part is optional (2026-12-12).** *Registry.* `ke_commands` holds commands registered in code: a name, an
arguments struct with its field table (`KE_STRUCT`, `KE_FIELD_TABLE`), an optional result struct described
the same way, and a handler. The engine registers its own (`quit`, `change_scene`, `disconnect`, set a field
or a slot); the game registers its own. Parsers, Lua, the CLI and MCP fill the same struct, so validation,
completion and tool schemas come from the field table.
*Handler.* It runs at the safe point between ticks, with a node context like a behaviour's, and no power a
behaviour lacks. It receives who called (a local player's console, a remote administrator, an edit client)
and the context (whether there is a network, whether this peer has authority). It replies with `reply(text)`
and its result struct. The engine imposes no permission model: the game decides what is a cheat, what is
allowed online, and what a release composition registers at all. A command that starts something long
replies that it started.
*Variables.* A console variable is a slot or a field exposed through reflection, set by D048's "set a field".
There is no second variable system; settings stay read once.
*Console.* A UI, a history and an evaluator. It is a log destination, filtered by level and library. Its UI is
`ke_tool_ui` (D039) for development, or the game's own UI where the console is part of the product.
*Evaluators.* A command parser (`give_item %Lydia sword 3`), small, for any language. Lua 5.4, where the
registered commands are functions and node fields are read and written through reflection
(`node("%Ball").position`):
- no `io`, `os`, `debug` or `package` libraries, and no bytecode `load`;
- every call under `lua_pcall`, a panic function that never aborts, and no `lua_error` from an engine function
  that holds resources; it returns `nil` and a message instead;
- an instruction budget per evaluation (a count hook) and a memory budget (the plugin's allocator), both
  settings;
- one Lua state per client;
- Lua is the console's evaluator only, never the engine's scripting language.

A CΔ evaluator follows when CΔ has a runtime interpreter, requested as a finding.
*Files and binds.* A command file is a loader over the registry (rule 9), for development and server
administration; a player's preferences stay in each domain's `user://` files. A bind runs a command on an
action's edge (D036).
*Clients.* The console; D048's protocol, which gives remote administration of a dedicated server and MCP
tools, and an `eval` of the Lua evaluator in development compositions only.
*Optional.* The registry, the console and each evaluator are separate parts; a game composes those it wants,
or none.

## Headers by audience

**D050. The contracts are split by audience into data, api and spi; implementations are providers
(2026-12-15).** Emended by D061. *Roots.* `src/c/` holds three roots, each with a directory per domain, the include text
unchanged (`kernel_engine/<domain>/...`):
- `data/`: the vocabulary both sides share (parts, events, math, `ke_result`, keys, log levels, `ke_settings`,
  `ke_part`);
- `api/`: the surfaces a game calls, and the data only they use (`ke_node_type_desc`, `ke_event_desc`, the
  cursor);
- `spi/`: the surfaces providers implement and consume among themselves, and the data only they use (GPU
  descriptors, ECS queries, scheduler descriptors).

`api/` and `spi/` include `data/`, never each other; `data/` includes only `data/`. "Contract" still names
every header of `src/c/`, and rule 10 keeps its meaning.
*Who sees what.* Each build's include roots make the compiler enforce it. A game sees `api/` and `data/`. A
provider sees `spi/` and `data/`, plus the `api/` headers it implements or uses to register node types. A
provider's own `_parts.h` and `_log.h` include only `data/` and are the host's; its `_create.h` may include
`spi/` and is not bound for games.
*Surfaces.* A surface is whole, the game's or the providers', never both; the test is "would a game, in any
language, call this?". A mixed surface is split, and one provider may implement both halves:
- `physics_2d`: the world is spi; shapes by name and queries are api;
- `input_actions`: maps, enabling, remapping and saving are api; evaluation is spi;
- `window`: title, screen mode and D054's colour filter are api; the native handle and surface are spi;
- the assembly: adding parts, instances and templates (`add_template(a, <template factory>)`), composing and
  running are api; what compositions use inside is spi;
- `node_types`: registration and `ke_node_ctx` are api; the framework's systems are spi;
- `scene_files`: opening and instantiating are api; loading is spi.

`ke_audio` is spi, the surface audio nodes use. Render, ECS, scheduling, tasks, I/O, file system, loaders,
cache, configuration, the audio device and mixer, and raw input are spi whole. Surfaces keep their form:
vtables, the table being the object.
*Providers.* An implementation is a provider: a library that implements contracts and exposes its factories as
parts. Contract (data, api, spi) → provider → part → instance. "Plugin" names nothing in the engine.
*Nodes.* A behaviour stays one exclusive system per kind and tick; the game declares no access and sees no
order graph. A behaviour may be registered for a set of parts, beside by type. Inside one, a `parallel_for`
runs a pure function per node on the job system, with a context restricted to that node's fields and parts (no
spawn, destroy, raise or other nodes). Game state lives in nodes. `user_data` holds only what does not change
after registration; state outside nodes misses D047's rollback snapshot and hot reload.
*Bindings.* Each language's SDK is generated from `api/` and `data/`; a package for provider authors from
`spi/` and `data/`.
*Decisions.* D046's surfaces are api. D047's transport is spi and `replicate` api. The game surfaces of D035,
D048 and D049 are api. D029's nodes are api, its device and mixer spi.
*Considered and dropped.* Concrete API functions, and a trampoline library over the tables: compared on
Breakout, they only turned `ctx->x(ctx` into `ke_node_x(ctx`, and the arrow is idiomatic C.

**D061. Which half of a surface is the game's, checked against the games; a game and its tests build without
`spi/` (2026-12-22).** Emends D050.
*Whole in `api/`.* The assembly, the composition and the runner, since the game composes (D025);
`ke_configuration`, since what the project file sets, code sets first (rule 9). `ke_configuration_source` is
spi, and a provider reads `ke_settings`, which is data.
*Whole in `spi/`, for now.* `window` and `scene_files`: no game calls a slot of theirs. The api half of a
surface is born with the first slot a game calls (D045's title and screen mode, D034's `save`), never as an
empty contract.
*Split.*
- `ke_node_types` keeps `register_type`, `register_event`, `find_type` and `find_part`, and gains
  `add_root(type, name, fields, size)`: a node at the root, created before the first tick, refused after it.
  What takes a command queue or serves the framework (`spawn`, `raise`, `initial`, `carries`, `handles`,
  `set_text`, `name`) is spi, and so is the queue: `commands` leaves `ke_node_ctx`.
- 2D shapes: the api creates and removes a shape set by name; the world, spi, finds, retains and adds it.
  Queries come when a game asks.
- `ke_input_actions`: maps, actions and bindings are api; `evaluate` and the reads are spi, since a node reads
  actions through its context.

*Data.* The types a part's fields use go down to `data/` (body type, collision filter, sound ids), with
`ke_part`, `ke_settings`, `ke_completion` and the ECS ids and field tables. The Zig ABI packages follow the
three roots.
*C SDK.* The host becomes a compiled library, `ke_sdk`, whose `ke_sdk_host` shows only the configuration and
the assembly. The list of default parts is a second library, `ke_sdk_defaults`, so a headless program links no
window and no GPU. The node and field macros stay in headers.
*Nodes.* The behaviour by a set of parts and the restricted `parallel_for` move to the Node surface arc, their
headers designed first.
*Test.* The games and their headless tests, in C, C# and CΔ, build with no `spi/` root.

**D062. A behaviour over a set of parts, and a `parallel_for` restricted to one node (2026-12-23).** It shapes
what D050 decided (*Nodes*).
*By parts.* `ke_node_types.register_behaviour(desc)` registers `update`, `fixed_update` and handlers over every
node carrying all the parts the desc names, whatever its type. The cursor's `fields` is `NULL`, the nodes being
of several types: the body reads `ctx->part`. `ready` and `exit` stay with the type, which is what a node is born
and leaves as. State such a behaviour keeps per node is a part of the game's, which the types name in `with` and
the behaviour lists. A part never registered is refused. `ke_nodes.handles` counts these handlers, so a provider
that asks before it raises (the physics its collisions) reaches them.
*Order.* Between two behaviours of a phase none is promised, by type or by parts. What depends on one is a
single behaviour, or an event.
*Parallel.* `ke_node_ctx.parallel_for(fn, shared, min_range)`, in `update` and `fixed_update`, calls `fn` once per
node on the job system and returns once every call did. The function gets the node's fields, `shared` read only,
`dt`, and a `ke_node_each_ctx` whose one slot, `part`, answers the parts the behaviour declares (the type's own
fields and its `with`, or the parts of the desc) of that node alone; any other answers `NULL` and is logged. A
worker never asks the ECS. It is refused once the body called `next`; a body may call `next` after it, to do in
order what a function restricted to one node cannot. `min_range` is the caller's, since the cost of a node is the
behaviour's to know.

**D063. A mixer group has a name of its own, and the audio device is the fourth part with a thread
(2026-12-24).** It completes D029.
*Name.* `AudioMixerGroup` has a property `group`, the name sources reach it by; `AudioSource.mixer_group` holds
that name. It is not the node's name, which is not unique and changes when a scene is tidied, nor a
`ke_node_ref`, which leads only to a node of the same scene, while groups live in a scene of their own. Of two
groups with one name the first is taken and the other logged. A source naming none is heard through the master;
one naming a group that does not exist is heard through the master, logged once, and moves to the group when it
appears.
*Thread.* The rule on threads counts four parts: the job system, the async system, the I/O implementation and the
audio device, whose thread only asks the mixer for samples and never waits.
*Dependency.* The node types take a `ke_job_system`.

## Platform services

**D051. Platform services are small game surfaces, each a game composes alone; a provider maps the game's
names to its platform's (2026-12-15).** *Surfaces.* In `api/`, each a contract of its own, never one online
subsystem:
- `ke_identity`: the local users (one or several: couch co-op signs in more than one on consoles), each with a
  display name and a platform id; broadcast events when a user signs in, out or is switched, and when the
  platform's overlay opens or closes, so the game pauses.
- `ke_achievements`: unlock, query and report progress, per user. Progress answers `KE_RESULT_NOT_SUPPORTED`
  for an achievement the platform keeps none for (D052): on Steam only stat-backed ones have it, and a
  platform without progress answers so for every one.
- `ke_leaderboards`: submit a score under a name and query a range (global, around the user, friends), per
  user.
- `ke_entitlements`: whether the user owns a durable item (a DLC), and opening the platform's store on it. The
  engine never processes a payment; consumables need the game's own backend and are outside the engine.

*Optional contracts* (D052): statistics; presence, friends and invites, which meet D047's sessions; explicit
cloud storage, for platforms that sync only on request (EOS Player Data Storage, GOG); an authentication
ticket for a named service, which an external backend, another provider (EOS logging in through Steam) or
D047's replication validates when a player joins.
*Cloud saves.* They are the platform syncing `user://` (D034): Steam Auto-Cloud, PS Plus and Xbox Connected
Storage need no engine code. They use the optional contract above only where sync is explicit.
*Asynchrony.* Every request answers with a `ke_completion`, and the provider pumps its SDK in a system of the
frame. A completion means the platform accepted the request, not that a server recorded it; a provider that
cannot accept at that moment (offline where the platform needs a login) answers so, and the game decides
whether to retry.
*Names.* The game uses its own names (`first_win`). Each provider maps them to its platform's ids in its own
section of the project file, read through `settings_schema`'s `children`, like the action maps. A leaderboard
name may map to a leaderboard (Steam) or to a statistic a leaderboard is defined over (EOS, Xbox).
*Providers, in order:*
- `local`, which keeps everything in `user://`, for development, tests and stores without a service;
- Steamworks;
- EOS, which takes a `ke_identity` from the host to log in through another platform;
- Google Play Games and Game Center, with D045's mobile;
- the consoles' through their NDA SDKs.

A provider never ends the process: when Steam asks for a relaunch through its client, the factory answers so
and the host decides.
*Proprietary SDKs.* Steamworks and EOS cannot be redistributed. A provider over one is built only when the
developer passes the SDK they downloaded with their own account (`-Dsteamworks_sdk=<path>`), like the
consoles' ports; without the option the provider does not exist in that build, and CI builds and tests
`local`. Such a provider never depends on copyleft code, which both SDKs forbid.
*Tests.* A provider over an SDK reaches it through a table of its own that its tests substitute; the
translation between contract and SDK is unit tested, and the SDK itself is not run in CI.
*When.* No rung asks yet. `local` comes when a game of the ladder wants achievements; the others when a game
ships to a store.

## Optional capability

**D052. What only some providers can do takes one of three forms, and nothing is reached by a query at run
time (2026-12-15).** *Forms:*
- A setting, when no caller ever asks for it and it only changes how the provider works: a transport's
  encryption, relay and NAT traversal.
- An optional contract, when a caller asks for a group of calls that a whole provider may lack. It is a small
  contract of its own, its header beside the one it acts on, and the consumer (a game or a provider) takes it
  in a `KE_PART_CARDINALITY_OPTIONAL` slot and receives it or nothing. The provider offers it as a part that
  takes the contract it acts on in a slot and refuses, as a composition error, an instance that is not its
  own. In C# and other SDKs, `TryGet` and nullable injection are ergonomics over what the composition already
  resolved.
- A slot answering `KE_RESULT_NOT_SUPPORTED`, when this call, with these arguments, at this moment, cannot be
  honoured here, and the caller handles the answer on every call anyway: progress for one achievement, a
  texture format, a collision shape kind. Never for "this provider never can, whatever the arguments", which
  is an optional contract; never for several related slots failing together, which is a contract hidden in
  another; never for a slot no provider implements.

*Assembly.* A part may declare itself on demand: its instance is made only when a slot consumes it, so a
template lists optional contracts at no cost. A factory answering `KE_RESULT_NOT_SUPPORTED` (hardware without
the feature) has its instance dropped with a warning naming the part and the reason; an optional slot it would
have filled stays empty, and a one-instance slot is an error as before.
*Earlier decisions, read in these forms:*
- D028: cylinders and six-degree joints answer `NOT_SUPPORTED` by shape or joint kind; vehicles are an
  optional contract (soft bodies and cloth are D044).
- D029: reverb, compressor and EQ are an optional contract over the mixer's groups.
- D035 and D042: GPU timestamps, bindless, ray tracing, subgroups and wgpu-native's own features are optional
  contracts, whose factories answer `NOT_SUPPORTED` without the hardware; `query_extension` leaves
  `ke_gpu_device`.
- D043: particle collision is the provider taking the physics sink in an optional slot.
- D044: self-collision, tearing and a coarser simulation mesh answer `NOT_SUPPORTED` by the body's descriptor;
  two-way interaction is an optional contract where the main physics is also Jolt.
- D045: refusing a window that is not SDL's is the part recognising its own table, a composition error.
- D047: encryption, relay and NAT traversal are settings of the transport provider; predicting dynamic bodies
  is an optional contract that captures and restores the physics world.

The word "extension" names no engine mechanism; kabic's extensions (D006) are the generator's own concept.


## Export and distribution

**D053. Export is a step of the game's build: a preset is a target and a composition, the release links
statically what its composition resolves, and the product carries what cannot be made later (2026-12-15).** Emended by D060.
*Presets.* Exporting is a function of the build package, `ke_build.export(b, preset)`, called from the game's
own `build.zig`, the one native orchestrator. A preset is a value: target (system and one or more
architectures: Android's ABIs in one AAB, macOS's universal binary), composition, optimisation mode
(`ReleaseFast` by default, `ReleaseSmall` for the web), name, version, identifier, icon and package format. A
preset is a target and a composition, not a platform: a Steam build links D051's Steam provider, an itch.io
build `local`. The project file's presets section is a loader over that value (rule 9); `ke export <preset>`
calls it, and the editor (D048) calls it through its protocol.
*Release composition.* It leaves out what only development wants: the edit server (D048), the console (D049)
unless the game keeps it, debug draw (D035).
*Static linking.* Every provider builds as a static library as well as a shared one. A release links
statically by default into the game's binary (an executable, or the library the platform loads, as Android's
activity does), development stays dynamic, and the parts are found the same way either way. The export
resolves the composition with the development providers through `ke_assembly`'s own resolver, reporting every
mistake at once, then links the static form of the providers it uses, and only those. Every vcpkg dependency
enters the binary once, shared by the providers that use it. Before the first vendored copy enters, a test
proves its symbols can be localised in ELF, COFF, Mach-O and WASM.
*Product.* For each export:
- the pack of the target (D032), its entries in a deterministic order and its importers giving the same bytes
  for the same source, options and version, so stores patch by difference;
- packs that mount in layers, the last mounted winning: the base, a DLC pack D051's entitlements unlock, a
  mod;
- the debug symbols (`.pdb`, `.dSYM`, `.debug`), kept apart from the package for crash reports;
- a notices file with the licence of everything linked, the engine's included;
- a build id embedded in the binary, which D034's migrations and D047's "same binary" check read.

*Targets.* Linux, Windows, Android and the web build from Linux; Apple's targets on Apple machines, with the
Apple SDK; consoles through their platform packages. The engine proves no console: Android with Google Play is
its closest proof (a store, a signed package, the callbacks runner, platform storage, lifecycle and services),
and from it come a template of a platform package and a minimal console guide, marked untested.
*Platform packages.* What a platform keeps under NDA (SDL's console port, the SDK and its toolchain, the
platform's providers, its package format and tool, its composition templates) lives in a private platform
package, a Zig package that adds a target, its toolchain, its providers, its packaging step and its templates
to the build. It enters through a build option (`-Dplatform_switch=<path>`), like the Steamworks SDK, and
SDL's port replaces vcpkg's SDL for that target. The public engine defines the package's interface and never
sees its content; a preset only names `platform = "switch"`.
*Packages.* Zip for Windows and Linux first; installers, MSIX, AppImage, Flatpak and the Steam Runtime when a
game asks. A macOS `.app` built by the step, then signed and notarised with Apple's tools. Android's APK and
AAB through D045's project. The web with D045's browser phase. Signing credentials are the developer's, named
by the preset.
*Stores.* Thin adapters over the official upload tools (SteamPipe, itch.io's `butler`, Epic's BuildPatchTool,
the Google Play Developer API), when a game ships.
*C#.* When C# returns, the preset runs `dotnet publish` with NativeAOT and gathers the native libraries
(D016).
*Test.* CI exports Pong for Linux and runs the exported artifact, with no loose files, through the same
headless test as the Pongs.


## Accessibility

**D054. Accessibility is mostly the game's; the engine does only what a game cannot do from outside it
(2026-12-15).** *The engine:*
- a colour vision filter (none, protanopia, deuteranopia, tritanopia), a property of the render target applied
  by a final pass after the UI, so the HUD and menus are filtered too: the game sets it for a window through
  the window's game surface, beside the screen mode, and the golden harness (D026) through a texture target's
  settings, so a developer checks the simulation in CI;
- D036's bindings gain a toggle modifier, so a player turns a hold into a press: its state is kept while its
  map is blocked and cleared when the map is disabled, and it is saved with the player's overrides;
- D029's master `AudioMixerGroup` gains `mono`, mixing the output down;
- D039's `Canvas` gains `text_scale`, multiplying the theme's text sizes beneath it.

*The game:* its options menu and where it saves them (nodes and `user://`, D034), subtitles and sound
captions, high contrast as a theme, reduced motion, difficulty and assists.
*When a game asks:* a screen reader through AccessKit over the `Control` tree; an optional speech contract
(D052) over the system's text-to-speech; reading the system's accessibility preferences on each platform; a
subtitle asset tied to an `AudioClip`; a photosensitivity check over D026's golden harness.


## Destruction

**D055. Destruction: fractured at import, separated at runtime over Blast's low-level library; physics owns
the bodies (2026-12-15).** *Asset.* A `Destructible` asset (D032) is cut from a mesh at import,
deterministically from a seed in the import options: chunks in levels, the bonds between them with their area,
bonds to the world, the interior material, and a mesh and convex hulls per chunk. Blast's authoring library
runs only in the tools.
*Runtime.* `ke_destruction` (spi) takes damage and returns the islands that separated. The first provider
wraps Blast's low-level library (BSD-3, from the PhysX repository by a pinned fetch), which allocates nothing
and starts nothing.
*Node.* `Destructible3D` (api) holds the asset, damage thresholds, the debris lifetime and the debris layer.
Intact, the node is one body with every chunk's hulls: static when the asset has bonds to the world, dynamic
otherwise; an island still bonded to the world stays static. Each separated island becomes a D030 body with
its chunks' hulls and draws its chunks' meshes. Damage comes from D030's impact event, which carries the
approach speed as D028's does, when the node asks for it; and from an event addressed to the node (D046)
carrying point, radius and amount, which from a peer reaches the authority as a request (D047). Breaking
raises `Fractured`. The maximum of debris bodies per world is a setting; past it the smallest go first.
*State.* Saving keeps the broken bonds and loading rebuilds the islands; debris is not saved (D034). The
authority computes breaking and replicates separations; small debris is cosmetic.
*When a game asks:* collapse under stress, 2D polygon cutting.

## Video

**D056. Video: AV1 in WebM decoded in software on the async system, its soundtrack an ordinary streamed clip;
platform decoders are later providers (2026-12-15).** *Format.* A video asset is WebM with AV1 (`libwebm`,
`dav1d`). Import splits the soundtrack into an Opus clip (D029) and transcodes other formats with SVT-AV1, in
the tools only.
*Decoding.* `ke_video_decoder` (spi). The stream is read through `ke_io`; `dav1d` runs on `ke_async` with one
thread, a test proving it starts none of its own, ahead of playback by a number of frames that is a setting.
YUV planes upload as textures; the conversion to RGB is a render shader.
*Clock.* The soundtrack streams as a voice in a group the game chooses; D029 gains a voice's playback
position, and the video follows it. A video without sound follows the frame's time.
*Node.* `VideoPlayer` (api): the asset, `playing`, `loop` and the audio group; raises `VideoFinished`. Its
output is a named texture, used by a UI `Image` or by a material.
*Later, as providers of the same contract:* the platforms' hardware decoders, when a game needs resolutions
software cannot keep.


## Shader authoring

**D057. Shaders: a game writes a surface in Slang, its parameters come from the shader, and every pass
instances it through its own template (2026-12-16).** Emended by D060.
*Kinds.* A material implements a kind of the `ke`
module: `Surface3D` (`vertex`, then `fragment` filling a `SurfaceState`), `Sprite2D` (colour and UV before
D040's lights, for sprites and tile layers), `Decal` (a `SurfaceState` from projected UVs, writing only the
fields it sets, for `Decal3D`), `PostEffect` and `Sky`. A kind declares an associated `Varyings` type carried
from `vertex` to `fragment`. `[Unlit]` drops lighting. An optional `light(LightInput)` returns a
`LightContribution` for stylized lighting. Particles keep D043's materials; UI materials wait as D039 said.
*Passes.* A material never names a pass. Each pass that draws a kind owns a template instancing it by Slang
generics, so one material serves every composition of D042, and a new pass brings its template. Shadow,
prepass and motion vectors run the material's own `vertex`; the motion vector template runs it twice, with
this frame's globals and the last frame's. A material with its own `light` or an extended surface field draws
in the forward pass; the gbuffer template refuses it.
*Surface.* `SurfaceState` holds metallic-roughness PBR plus clear coat, sheen, subsurface, transmission,
volume and IOR, each neutral by default so a material that does not write one renders as before. They are
glTF's material extensions, which import fills (D032). `ke.blend_surface(a, b, mask)` mixes two materials.
*Parameters.* A material declares a `Params` struct whose attributes give hints: `[Color]` is authored in sRGB
and converted to linear; `[Range]`, `[Default]`; on textures `[Filter]`, `[Repeat]`, `[Normal]`, `[Linear]`,
`[DefaultTexture]`; `[Instance]` marks values carried per object. Import reflects it into a material type: a
reflection table (names, types, offsets, ranges, defaults, a layout hash), code compiled per backend, the
vertex attributes used, and the default render state. A material type is also registered by code from compiled
code and a table (rule 9).
*Projections.* Each language generates its typed struct from the reflection table: the C header by `ke_build`
before the game compiles, C# by a source generator, CΔ by its own path. `set_params` checks size and layout
hash and refuses a mismatch; by name, `set_float(mat, "speed", v)` and its siblings serve TOML, the editor
(D048) and every language.
*Materials.* A `Material` asset is a type plus values and render state (blend, cull, depth write), defaulting
from the type's attributes (`[Blend]`, `[Cull]`, `[DepthWrite]`); each distinct state is a pipeline known at
packing (D042). The PBR material is the first type, `standard`, and `ke_material_spec` is retired; extending
it is a material calling its functions. A texture parameter takes any named texture: an asset, a texture
target, a `VideoPlayer`'s output (D056). A node's `material_overrides` change values by name: `[Instance]`
values keep automatic instancing; others give the node its own copy. Binding a mesh missing an attribute the
material uses answers `ke_result` and draws the neutral stand-in. On reload values move to the new layout by
name; a removed field is dropped with a warning, a new one takes its default.
*No variants.* A boolean is a branch on a uniform; a true variant is another material type.
*Globals.* `ke` holds time, unscaled time, `dt`, resolution and camera, with last frame's values. A game's
globals are a struct in a Slang module of its own, projected like parameters and set by code at runtime.
*Screen and depth.* `[ReadsScreen]` and `[ReadsDepth]` make the composition copy once: in 3D before
transparent surfaces, in 2D before the first reader in D040's order.
*Post effects.* A camera lists `PostEffect` materials before or after tonemapping (D037); a render target
lists those after the UI, before D054's filter, which stays last.
*Stacks.* A 2D material may list effects in order, each a Slang function, composed at import; parameters take
the effect's name as prefix (`outline.color`). No shader is composed while the game runs.
*Tools.* Slang runs only in the tools, as a compiler API code also calls; DXIL needs DXC (vcpkg `directx-dxc`)
in the tools for Windows exports (D053). A compile error reports file and line in the import log and the
console (D049). Saving reloads by generation (D032). Goldens run on both backends.
*D050.* api: `Material`, parameters, overrides, globals, post effects. spi: pass templates, registering a
compiled material type.
*Rungs.* 2D platformer: `Sprite2D`, reflection and projections, reload, `ke` globals. Small 3D game:
`Surface3D` with parameters and render state, `standard` replacing `ke_material_spec`, overrides and
`[Instance]`, attribute checks. Full render (5a, 5b): pass templates, decals, extended surface fields, screen
and depth reads, post effects, the second `vertex` for motion vectors.
*When a game asks:* 2D stacks, a game's globals, light functions and fog volumes as kinds, stencil, game
compute, a visual graph in the web editor.


## Documentation

**D058. The documents are the specification: written first, normative when listed, checked against the code in
one direction (2026-12-16).** *Doctrine.* A document listed as normative in `docs/README.md` states the
design. Where it and the code disagree, the code is wrong or the document is ahead, never behind. A feature or
a refactor starts with a commit that changes the documents (for a contract, its header), then the code
follows. A divergence no decision explains is a question, never a silent change of code.
*Promotion.* A document becomes normative alone, after an audit checks each of its claims against the code; a
divergence stays only as design ahead, with a decision. First the decisions and the roadmap, then `AGENTS.md`
after its own audit, then the formats; a domain's specification is written when an arc opens the domain, and
absorbs its map from `docs/architecture/`.
*Decisions.* `docs/decisions.md` is versioned: numbered, chronological, dated. Until it reaches origin a
decision is edited in place and its commits are sanitized; on origin, a change is a new decision that emends
it, and the old one is marked emended or superseded, by number. The roadmap is versioned in `docs/roadmap.md`;
the board of work stays local.
*Precedence.* A header wins on signatures, a domain's specification over the decisions, a later decision over
the one it emends. Two normative documents that disagree otherwise are a bug of the documents.
*Written and generated.* What is written is normative: specifications, decisions, roadmap, formats, contract
headers. What is generated is descriptive: the reference from the doc comments (docir), and each provider's
settings, by a `zig build` step over its settings type (key, type, default, range and the field's doc
comment).
*Doc comments.* A doc comment goes on what someone relies on without reading the body: a caller, or a person
writing a file. A settings field is a key a person writes and carries one; other fields carry none.
*The gate.* `scripts/check_design.cs` checks the domains whose specification is normative. A specification
names its surface in a `Surface` section of tables (slots, contract setting keys, node fields, format keys) in
backticks. Code that has what the specification lacks fails, unless an open roadmap item names it as retired;
a specification that has what the code lacks is listed. Slots and contract keys are read through docir,
providers' settings through the generated reference; node fields wait for a headless dump of the field tables.
*Site.* The decisions and the roadmap are published with the rest of `docs/`.
*Review.* No milestones and no accepted states: a domain's design is reviewed when an arc opens it, against
the criteria of the documents convention.


## Name

**D059. The engine is named Karnix; `ke_` stays, read as Karnix Engine (2026-12-16).** *Code.* The include
text becomes `karnix/<domain>/...`, the header guards `KARNIX_<DOMAIN>_<NAME>_H_`, the C# namespaces and
packages `Karnix.*`; every symbol keeps its `ke_` prefix, so no slot, type or export of the ABI changes. The
paths move with D050's roots, in the same pass, since that arc touches every include already.
*Outside the code.* The repository, the site and the package identifiers take the name. Before the name is
public, it is searched in the trademark registries of Brazil, the United States and Korea, in the class of
software.
*Logo.* A hooded reaper with a scythe, drawn in one colour, delivered as SVG: the full mark, and a reduced
mark of hood and skull alone for sizes where the scythe and the thin lines vanish.

## Distribution

**D060. The engine is distributed as an installed prefix per target; no build system is privileged, and `ke`
acts on the project (2026-12-22).** Emends D048, D053 and D057.
*Prefix.* A release publishes one archive per target its CI builds: `include/`, `lib/`, `bin/`, `lib/cmake/`,
`lib/pkgconfig/` and `licenses/<package>/`, with every official provider, each third-party library once, and
the engine's tools for the host. It comes in two variants, shared for development and static for export.
Windows is built for the GNU ABI; a game compiled with MSVC uses the shared variant, and a static MSVC prefix
comes when a game asks.
*Consumers.* A C game uses CMake: a small published script, fetched by URL and hash, picks the prefix of the
target, and `find_package(Karnix)` does the rest. A CΔ game is a CΔ project: the NuGet package `Karnix`
carries the SDK's sources and names the prefixes as `PrebuiltLibrary` items. A C# game uses the NuGet package
`Karnix.Sdk`, with the desktop libraries inside, and needs no native toolchain to develop. Any other build
reads the prefix through `pkg-config`.
*`ke`.* `ke new` writes a project: its build, its project file, a `main` and a headless test, pinned to an
engine version. Every other command runs the tools of the version the project pins, so `ke` and the project
never disagree. `ke edit` replaces D048's `ke-edit`. The C header of a shader's parameters (D057) comes from a
tool of the prefix, which any build runs as a step, and not from `ke_build`.
*Export.* It is an API, and `ke export <preset>` is its loader. It resolves the release composition, writes a
release prefix with the static libraries that composition uses and the build id, runs the build command the
project file declares against that prefix, with the target's toolchain file and the preset's optimisation
mode, and packages the result as D053 says. `ke_sdk_default_parts` belongs to the prefix and lists only the
libraries the prefix holds, so the game's code is the same in both. A target whose providers do not load on
the host waits for the parts' schema.
*Platform packages.* A platform package holds a CMake toolchain file, the format SDKs already ship, the
platform's providers, its packaging step and its templates; it is no longer a Zig package. A target with no
published prefix is built from source with that file, by vcpkg and `cdc`, and holds only providers written in
C or CΔ.
*Third-party providers.* A provider is a package that depends on `spi/` and `data/`. It takes from the prefix
the third-party libraries the prefix holds, and brings only the others.
*Versions.* Everything official shares one SemVer version. A minor version only adds (D001, D002); a major one
removes a contract.
*Test.* In a clean container without the repository, `ke new` then `ke export linux` work in C and in CΔ from
the packages of the release, and the exported artifact passes its headless test. On Windows the C path runs
with `zig cc`.
