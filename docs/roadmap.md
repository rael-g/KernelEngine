# Roadmap

Everything the engine is meant to become, grouped in arcs. An arc is a body of work with one intent and an
end a test can check; it is not a date and not a milestone. The arcs are not ranked: the order of work is
chosen when an arc is opened, and "Leans on" says only what has to exist first. A decision that adds work
names the arc that holds it, here, in the same commit; work no arc holds is not planned. An item that names
something as retired keeps the code that still has it from failing the design gate
([conventions/docs.md](conventions/docs.md)).

Status words: **open** (being worked), **ready** (designed, can open), **to design** (intent known, design
owed), **shelved** (kept, not planned).

---

## Headers by audience
**ready** (D050, D061).
A game sees only what a game calls; a provider sees only what providers share. The surfaces keep their form
(vtables, `ctx->x(ctx, ...)`); what changes is who reaches them.

- Three roots of `src/c/`, named by audience, the include text unchanged: `data/` (shared vocabulary), `api/`
  (surfaces a game calls), `spi/` (surfaces providers implement and consume); `api/` and `spi/` include only
  `data/`, and each build's include roots make the compiler enforce who sees what.
- Mixed surfaces split whole: `node_types` (with `add_root`, a node made in code before the first tick), 2D
  shapes by name, `input_actions`. The assembly, the runner and `ke_configuration` are `api/` whole; `window`
  and `scene_files` are `spi/` until a game calls a slot of theirs.
- The C SDK's host is a compiled library, `ke_sdk`, and the list of default parts another, `ke_sdk_defaults`.
- A provider's `_parts.h` and `_log.h` include only `data/`; `_create.h` is not bound for games.
- The assembly takes templates as a slot (`a->add_template(a, <template factory>)`).
- Optional capability in D052's forms: a part may be on demand (made only when a slot consumes it); a factory
  answering `KE_RESULT_NOT_SUPPORTED` has its instance dropped with a warning, leaving optional slots empty;
  `query_extension` leaves `ke_gpu_device`.
- Implementations are named providers: contract → provider → part → instance.
- `AGENTS.md` speaks of providers and of the three roots, reworded in its audit (D058).
- The name Karnix in the code (D059): includes `karnix/<domain>/...`, guards `KARNIX_*`, C# namespaces and
  packages `Karnix.*`, renamed after the roots move; `ke_` unchanged.
- Bindings: the SDKs from `api/` and `data/`, a provider-author package from `spi/` and `data/`.

Done when: the C and CΔ games and their headless tests build with no `spi/` root (the C# ones join when the Node
surface arc brings them back to the solution), the C# SDK binds no `_create.h`,
`check_engine_rules` checks the include directions with a ceiling of zero, and no "plugin" names an
implementation.

Leans on: nothing; it reshapes what the next arcs build on.

## Documentation as specification
**open** (D058). The documents state the design and are written before the code; a gate keeps them from
falling behind it.

- Decisions and roadmap versioned in `docs/`, published on the site, and listed as normative.
- `AGENTS.md` audited claim by claim against the code, reworded to D050's terms, and listed as normative.
- Doc comments on settings fields; a `zig build` step that writes each provider's settings (key, type,
  default, range, doc comment) as generated reference; `docs/formats/` describing the formats and pointing
  to it, then audited and listed.
- `scripts/check_design.cs`, run by `verify.cs`: the `Surface` tables of normative specifications against
  docir and the settings reference; failing on what the code has and the specification lacks unless an open
  roadmap item retires it, listing what the specification has and the code lacks.
- A domain's specification, `docs/<domain>.md`, written when an arc opens the domain, absorbing its map from
  `docs/architecture/`; node fields checked once the field tables dump headless.

Done when: every document of `docs/` is normative or generated, and the gate runs over every normative
specification.

Leans on: nothing.

## Node surface
**open** (D046). The node surface speaks of parts, names, text and references; the C SDK and the C games
are on it, the rest follows.

- Part structs without the `_component` suffix and without char arrays: text as text, names as `ke_name`,
  in `components.h`, `node_types.h` and the rest of `src/c/`; bindings and projections regenerated.
- The managed projection of node types and of their data.
- The C# and CΔ SDKs and games on the new surface.
- A behaviour by a set of parts beside by type, and a `parallel_for` with a context restricted to one node
  (D050), their headers designed first; game state in nodes and `user_data` immutable after registration.

Done when: the Pongs and Breakout in C, C# and CΔ pass their headless tests on the new surface, and no part
struct of `src/c/` has a `_component` suffix or a char array.

Leans on: CΔ in the engine (the CΔ twin).

## Diagnostics
**open** (D035). What a developer sees of a running game: shapes drawn over it, where its time goes, and a
console to act on it.

- `ke_debug_draw`: line, box, sphere, capsule, arrow and text, in the world or on the screen, with colour and
  duration, from any job into a buffer per worker; a render pass with a small embedded bitmap font; `none`
  for shipped builds.
- Each domain's own sink of primitives in its contract, bridged to `ke_debug_draw` by a small part; which
  domains draw is a setting. Physics 2D first.
- `ke_profiler`: zones, frame marks, plots and durations; the job system opens a zone per system and per job;
  GPU time through timestamp queries, handed as durations; the trace file (Chrome/Perfetto JSON through
  `ke_io`, no thread) and `none`; a Tracy implementation after.

Done when: Breakout in C shows its physics shapes when its setting asks, and its headless run writes a trace
file the test reads back.

Leans on: Render (the passes that draw).

## Commands and console
**designed** (D049). Commands the game registers in code; a console as one client among others; every part
optional.

- `ke_commands`: name, arguments and result structs described by field tables, a handler run at the safe
  point with a node context, the caller and the context; the engine's own commands (`quit`, `change_scene`,
  `disconnect`, set a field or a slot).
- Console variables as fields and slots through reflection; no second variable system.
- `ke_draw_list` and its render pass; `ke_tool_ui` over Dear ImGui through dcimgui drawing through it.
- The console: UI (`ke_tool_ui`, or the game's), history, a log destination filtered by level and library.
- Evaluators: the small command parser; Lua 5.4 sandboxed (no `io`, `os`, `debug`, `package` or bytecode
  `load`, `lua_pcall` everywhere, instruction and memory budgets as settings, one state per client).
- Command files and binds on an action's edge.

Done when: a headless test runs a command from the parser, from Lua and from a command file, each reaching the
same handler with the same validated arguments, and a Lua evaluation over budget is refused.

Leans on: Render (the pass that draws the tools' UI); Editing for remote clients.

## Editing
**designed** (D048, D018). Editing is an API; a CLI, an MCP server and a web GUI are its clients.

- `ke_edit`: trees (a scene as an ECS world with no schedule, or a running game at the safe point) and
  settings documents; operations validated, in transactions, with dry run; undo intrinsic per client;
  every change a serialisable message with subscribers.
- Addressing by path in the protocol, by entity in process; references kept as entities while open.
- Saving only the differences against the scene an instance came from (D033, D034); a canonical scene format
  and `ke-scene fmt`.
- Reflection of node types, fields, parts, events, actions and commands, documented through docir.
- `edit` behaviours that preview what code builds.
- JSON-RPC 2.0 over stdio and WebSocket, localhost only, with a launch token; `ke edit` (D060) and the MCP adapter;
  the web GUI with the browser phase of D045; play-in-editor as a connected process.

Done when: a headless test edits a scene through the protocol (set, add, reparent, override, undo), saves it,
and reads back only the differences, and the same operations applied to a running world change it at the
safe point.

Leans on: docir (reflection); Commands and console (commands in the reflection).

## Networking
**designed** (D047). A transport, and one contract per family of synchronisation, each a game composes
alone; authority per node.

- `ke_network_transport`: host, connect, disconnect, declared channels, `poll` and `next`, per-peer
  statistics; the loopback with seeded latency, jitter and loss, then ENet; WebRTC and WebSocket with the
  browser; GameNetworkingSockets with platform services. Encryption, relay and NAT traversal in D052's forms.
- `ke_replication`: authority and ownership per node, roles, `replicate(type, desc)` with quantization and
  interpolation, network ids, spawn and scene changes, deltas since the last acknowledged state, relevance,
  priority and bandwidth, input per tick, events with a network direction, `PlayerJoined` and `PlayerLeft`,
  serialization on the job system, dedicated servers as a composition.
- Prediction over replication: ticks and input echoes, history and re-simulation, the clock ahead by half the
  round trip, lag compensation with a window of shapes.
- The engine capabilities prediction needs: the scheduler re-running the fixed phase for a set of nodes and
  scaling its step; the ECS capturing and restoring component columns.
- `ke_rollback`, when a rung asks for it.

Done when: the online Pong passes its headless test, server and client as two worlds over the loopback with
latency and loss, the client's ball converging with the server's within a tolerance.

Leans on: CΔ in the engine (every implementation is CΔ); Games ladder (Pong and the fixed step).

## Platform services
**ready** (D051). Achievements, leaderboards, ownership and identity as small game surfaces, each provider
mapping the game's names to its platform's ids; cloud saves are the platform syncing `user://`.

- `ke_identity`, `ke_achievements` (progress answering `NOT_SUPPORTED` per achievement), `ke_leaderboards`,
  `ke_entitlements` in `api/`, asynchronous through `ke_completion`.
- The `local` provider over `user://`, which every test uses.
- Optional contracts when a game asks: statistics, presence and friends, explicit cloud storage, the
  authentication ticket D047's replication validates.
- Steamworks, then EOS, built only from an SDK the developer passes (`-Dsteamworks_sdk=<path>`); their SDK
  calls behind a table their tests substitute.
- Google Play Games with the Android target: the v2 native SDK where it covers (sign-in, leaderboards; it is
  in beta) and the Java API through JNI where it does not; its translation tested in CI, its live proof a run
  on Play's internal testing track, outside the done criterion. Cross-device saves there are the optional
  explicit cloud contract (Saved Games); Android's Auto Backup only restores.
- Game Center with iOS; the consoles' with their platform packages.

Done when: `local` is tested, and a game of the ladder unlocks an achievement in a headless test.

Leans on: Headers by audience (the surfaces are born in `api/`, D052's assembly changes).

## One ABI
**postponed** (2026-12-06): touching the ABI forces kabic changes; it waits until the CΔ projection is
mature. Every contract follows the same rules, so a reader learns the shape once and kabic projects it
with no special case. One pass over every contract, never some of them.

- `struct_size` as the first field of every vtable, descriptor and settings struct (decided, SDL3 style).
- Every factory takes the `ke_allocator` (D065), the ones in Zig too; one leak check covers the whole app.
- `ke_schedule_ctx` gives a system body an arena that lives until the run ends (D065); the schedule keeps one for each
  call it hands out at once. The render's extraction is its first user.
- One "no handle" sentinel for every handle.
- A callback has a form of its own in the ABI.
- A factory's `export` and its header prototype cannot diverge: a gate compares them.
- Contracts are as small as one substitutable part: `ke_render_service` and `ke_gpu_device` split.
- `ke_common`'s headers find their layer.
- A failure reaches the caller as `ke_result` where it still only reaches the log.
- A component is born with its node type's `initial` (decided).

Done when: `check_engine_rules` checks each rule above over every contract with a ceiling of zero.

## Runtime, second pass
**to design.** What the runtime arc left out on purpose.

- Two frames in flight.
- Extraction on several threads; batching systems in a schedule when measurement asks.
- Threads a wrapped library calls back from.
- The `async_enki` "wait refused" warning stops being the normal path of a pending read.
- Waiting has a form: the contract's equivalent of `await` (a time, an event, a completion), in every language.
- Measurement in isolation: behaviour scaling, enki cost, `node_stress` against a bare loop (needs an isolated
  machine).

Done when: two frames overlap in a headless test; a node waits on a time and on an event in C and C# tests.

## Implementation audit
**ready.** Every implementation read once, plugin by plugin: the log it lacks, the defects it proves, the rule
debt it carries. One commit per plugin or small group.

Done when: every plugin has been read and each finding is fixed or recorded.

## Games ladder
**open** (2026-12-10). Games climb rung by rung, each in C and CΔ, C first, until a game with beautiful
graphics. What a rung trips on becomes work in the APIs (extensions as needed), and bugs found in CΔ go to
CΔ. After the ladder, the C code is reviewed for what is ugly and adjusted, then the CΔ code.

- Rungs: Breakout, Flappy, a 2D platformer, a small 3D game, a 3D game with the full render (PBR, textures,
  normal maps, sky, transparency).
- Breakout opens with the C SDK declaring a component once through defines (struct and field table from one
  list) (D021) and `KE_NODE_EXTENDS` renamed to say composition (D010).
- Milestones. Each rung lands only the engine work its game needs; it is done when the game runs in C and CΔ
  with its headless end to end test.
  1. Breakout: physics part 1 of D028 (`StaticBody2D`, `Rigidbody2D`, `KinematicBody2D`, box and circle shape
     sets, layers and masks, `CollisionEnter2D` and `CollisionExit2D`); audio stays as it is.
  2. Flappy: the SDL3 platform layer up to desktop parity (D045); scene overrides and variants (D033); saving a subtree, the high score (D034); physics part 2 (`Trigger2D`, `TriggerEnter2D`, `TriggerExit2D`); audio part 1 of D029 (the device
     and mixer split, SDL3 and `none`, miniaudio's engine; `AudioSource`, `AudioClip` resources,
     `AudioMixerGroup`, `AudioFinished`, replacing `Sound`).
  3. 2D platformer: input over SDL3 with gamepads, triggers, consumption and rebinding (D036); cameras with following, priority and blend, shake, and node interpolation (D037); tilemaps imported from LDtk (D038); the first UI over RmlUi with text and themes (D039); draw order, parallax and 2D lights (D040); physics part 3 (`CharacterController2D`, the chain shape, one-way, raycast and overlap
     queries); audio part 2 (`AudioSource2D`, `AudioListener2D`, streamed music, low-pass and high-pass); a
     camera that follows, input contexts and gamepad; animation part 1 of D031 (property clips, sprite
     animation, `Tween`, a simple controller); whatever else the game asks.
  4. A small 3D game: audio part 3 (`AudioSource3D`, `AudioListener3D`); models loaded from files (Assets arc),
     a camera that looks at, a UI worth using; animation part 2 of D031 (skeletons, skinning, blend trees,
     attachments, root motion); physics 3D part 1 of D030 on Box3D (bodies, sphere, box,
     capsule, mesh shapes, layers, collision events, raycast); navigation (D041) if the game has agents.
  5. A 3D game with the full render: PBR with textures and normal maps, a sky named in a scene, transparency
     then the render steps 5a and 5b (D042); particles over Effekseer (D043); soft bodies over Jolt (D044); animation part 3 of D031 (IK, morph targets, spring bones).
  Joints wait for the first game that asks for them.
- Shader authoring (D057), with the rungs: the 2D platformer brings `Sprite2D`, the reflection table and its
  projections (the C header by a tool of the prefix (D060), C#, CΔ), reload on save and the `ke` globals; the small 3D game
  brings `Surface3D` with parameters and render state, `standard` replacing `ke_material_spec` (examples, the
  `.material` loader, the C# framework), `material_overrides`, `[Instance]` and vertex attribute checks.
- Accessibility the engine owes (D054), each with the rung that builds its domain: the toggle modifier with
  D036's rebinding and the `Canvas`'s `text_scale` with D039 (2D platformer); `mono` on the master
  `AudioMixerGroup` with D029 (Flappy); the colour vision filter on render targets with 5a.
- Before the CΔ twin of Breakout: the four contract structs that mix slots and data are split (D027).
- A headless test that a physics contact raises its event, once contacts exist.
- What the rungs are known to ask: physics contacts, sensors and fixture removal; input contexts, gamepad and
  rebinding; a camera that follows and looks at; node helpers and ergonomics; audio as D029 (device and
  mixer split, mixer groups as nodes, clips as named resources; the `none` device pulls by `dt`); a UI and canvas worth using; for the
  last rung, transparency, a sky named in a scene, textures, normal maps and metallic in scene files.

Done when: each game runs in C and CΔ and has its headless end to end test.

Leans on: CΔ in the engine (for the CΔ twin); Assets (for the 3D rungs).

## Assets
**designed** (D032). Sources import to a ready runtime format, one generic server loads every domain's kinds by
name, and a shipped build reads a pack.

- `ke_asset_server` (CΔ) with kinds registered by domains, names in one namespace, scene sections declaring
  assets inline (also shape sets, `[shape_set.<name>]`), a variant array type.
- Import and cache: cgltf and meshoptimizer for meshes, libktx with basisu for textures, audio and fonts; the
  fast development path; `ke_io` file watching and reload by generation.
- References held by nodes, the LRU under a memory budget, neutral stand-ins on failure; the `Model` node.
- Packing: packs behind a `ke_file_system`, written by `ke_pack_writer`, mounted in layers by `file_system_mounts`
  (D064), reached through the dependency graph.
- Scene slots load asynchronously, with `progress`, `SceneLoaded` and `unload_first` (D033).

Done when: a scene with a glTF model loads in a headless test from loose files and from a pack, and changing
the source while it runs reloads it.

Leans on: CΔ in the engine (new plugins are written in CΔ).

## Render
**designed** (D042). A core GPU contract with extensions, SDL_GPU beside WebGPU, and techniques as pass plugins
composed into quality.

- 5a: the L4 debt; blend per target; globals, samplers and material templates; culling, instancing, prepass,
  LOD, precompiled pipelines; split-sum IBL, cascaded and local shadows, bloom, analytic sky, reflection probes,
  FXAA, auto-exposure, PBR Neutral with grading, FSR1; `Environment3D` and its volumes; the SDL_GPU backend.
- 5b: motion vectors, jitter and TAA; GTAO; temporal SSR; volumetric fog; FSR2.
- GI: baked irradiance probes (Embree at import).
- Shader authoring in the full render (D057): a template per pass, decals, the extended surface fields with
  forward fallback, screen and depth reads, post effects on cameras and targets, the motion vector template
  running `vertex` twice (5b); DXC in the tools for Windows exports; goldens on both backends.
- The colour vision filter (D054): a final pass after the UI, a property of the render target; the window's
  game surface and the texture target's settings set it; a golden per filter.
- Later, behind extensions: SDF GI, ray tracing, the visibility buffer.

Done when: per item, its golden; the SDL_GPU backend passes the same goldens.

## CΔ in the engine
**open** (2026-12-06). `cdc` and `CDelta.Sdk` enter as the pinned packages of a CΔ release, fetched with their hash into a local
feed; the first plugin in CΔ
waits for `CDelta.Testing.Substitutes`, CΔ's equivalent of zsub. The engine is written in CΔ over its C first contracts (D022). There is no migration push: a
new plugin is written in CΔ, and a Zig plugin that needs refactoring moves to CΔ in that refactor.

- Pong in CΔ, without kabic, passing the same headless tests as the C Pong: the proof of consumption.
- A first plugin in CΔ: whatever plugin the work next asks for, with its unit tests on contract substitutes
  (the zsub equivalent `cdc test` needs).
- A contract header gets its CΔ annotation manifest (`<header>.ann`, CΔ's vocabulary; kabic's tags are not
  read) when CΔ code first consumes it, its first version converted once from the kabic tags. The CΔ
  projection targets CΔ only; kabic keeps generating the other languages, and the header carries both until
  kabic retires.
- The engine's projections come from CΔ (C#, CΔ itself, others), and kabic is retired.
- The host and dependency injection pattern in CΔ, the same workflow as in C# (D024).
- Hot reload of CΔ code is CΔ's own (in-process function patching by `cdc` in development builds); the engine
  only guarantees a safe point between frames, state outside game code, and layout migration through
  reflection (D021).
- The engine's build moves to CΔ projects once D313 of CΔ lands: vcpkg through `CDelta.Vcpkg`, wgpu as a
  `PrebuiltLibrary`, and slangc and `zig build` as targets that run an external tool pinned by hash.
  `build.zig` shrinks to the Zig plugins and leaves with the last of them.
- CΔ providers build with `AllocationPanics` set to `Deny`, so an allocation that could panic is a compile error
  (rule 5 of AGENTS.md).
- What the engine trips on in CΔ is raised with CΔ.
- AGENTS.md states CΔ as the engine's language and "every language is a language" for game code.

Done when: Pong runs in CΔ and C# from CΔ's projections, kabic is gone, and the engine builds a plugin
written in CΔ with its tests.

Leans on: CΔ's own kabic milestone.

## docir
**to design, with Editing** (D048 needs its reflection). docir is a semantic model of the code; documentation and reflection are its
uses (D021). Reflection is built when the editor needs it.

Done when: components of every game language register from docir's model, with no hand-written table.

Leans on: Editing.

## Destruction and video
**designed** (D055, D056). No rung asks for either; each lands with the first game that does.

- Destruction: the `Destructible` importer over Blast's authoring, `ke_destruction` over its low-level library
  by a pinned fetch, `Destructible3D`, the impact's approach speed in `ke_physics_3d`.
- Video: the WebM importer splitting the soundtrack, `ke_video_decoder` over `dav1d` on `ke_async`, the voice's
  playback position in D029, `VideoPlayer`.

Done when: a headless test breaks a `Destructible3D` and saves and loads the broken state; a headless test plays
a video in step with its soundtrack.

## Ecosystem and delivery
**to design**, except distribution (D060) and export (D053). What makes someone pick the engine on day one, and how a release
reaches them.

- Distribution for C (D060), first: the prefix published per target, shared and static, with the licenses and
  the host's tools; the CMake script and the C template; `ke new`.
- Distribution for CΔ (D060), after D313 of CΔ: the NuGet package `Karnix`, its template, and the build from
  source with a toolchain file.
- The NuGet package `Karnix.Sdk` for C#, with the desktop libraries inside, and its template.
- Testing a node without starting the engine.
- A scene schema for IDEs, hot reload, debugger display.
- The parts' schema (stage B of the factories redesign).
- The docs site published.
- The name Karnix outside the code (D059): the trademark search (Brazil, United States, Korea), then the
  repository, the site and the package identifiers; the logo as SVG, full and reduced, and the icons from it.
- CD: releases, versioning, changelog; macOS in CI.
- Export (D053, D060): every provider also built static; the export API with presets as values, `ke export` and
  the project file's presets section; the release prefix, and the game's declared build run against it; the release composition resolved at build time; the deterministic, layered pack;
  symbols kept apart, the notices file, the build id; zip packages first; store adapters when a game ships.
- Android export defaults in the template: native libraries aligned to 16 KB pages, Play's current minimum
  API level, 64-bit ABIs; the AAB signed with the keystore the preset names.
- A template of a platform package (a CMake toolchain file, providers, packaging) and a minimal console guide (portals for the NDA, SDL's console port,
  a console preset), built from what Android taught and marked untested.
- To decide: rebranding, visual scripting, Zig scripting with hot reload.

Done when: D060's test passes, in C and in CΔ.

Leans on: Games ladder (the doctrine says the ecosystem comes after the games).

## SDL3 platform layer
**designed** (D045, with D014 amended). One `platform_sdl` library in CΔ implements window, input, audio device
and file system over SDL3; a runner owns the loop where the system demands it.

- `platform_sdl`: the factories, one internal event queue per consumer, `ke_window` with lifecycle, DPI and
  screen mode; `res://` and `user://` over SDL storage; the audio device of D029.
- The runner: init, frame, quit; `runner_desktop` and `runner_sdl` (main callbacks); templates in C and the SDK.
- Lifecycle reactions: `AppSuspended`/`AppResumed` in the tree, presenting stopped, audio paused, LRU emptied.
- GLFW and the `std` file system leave at parity.
- Android for C and CΔ, its toolchain through dependency management; the browser after.
- The console profile (D053): Pong exported statically, with the SDL_GPU device of D042, the callbacks
  runner and only the pack in `res://` and saves in `user://`, run headless in CI.

Done when: both Pongs and Breakout pass their tests over SDL on desktop, and the C Pong runs on Android.

Leans on: CΔ in the engine (the plugin is CΔ).

## Retro platforms
**to design.** The engine fixes the contracts and proves each with one implementation; per-platform backends
are the community's (D015). One GPU family at a time, the classic programmable family first.

- Static build: the assembly composes parts linked into one binary (also serves wasm).
- Platform implementations over SDL2, beside the SDL3 ones, in the same contracts.
- A GPU contract per family with queryable capabilities (tiles and sprites; fixed function with T&L;
  classic programmable; modern explicit, today's); a lighter inline ECS behind `ke_ecs` where flecs is too
  heavy. The vtables stay on every platform.
- A minimal GPU backend for one chosen target of the family, and the C Pong running on it.

Done when: the C Pong runs on one target of the classic programmable family.

Leans on: CΔ in the engine (new plugins are written in CΔ); SDL3 platform layer (for the shape of a second platform implementation).
