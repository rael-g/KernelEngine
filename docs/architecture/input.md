# Input

This is a map: the parts between the OS and a node, what each receives and what it hands on. How a
part works inside is on the generated page of its file. Contracts are under `src/c/spi/input/` and
`src/c/spi/window/`, providers under `src/zig/input/` and `src/zig/window/`.

## The parts

| part | contract | provider | receives | hands on |
|---|---|---|---|---|
| window | `ke_window` | glfw | OS events, a borrowed `ke_input` | calls on the four sinks of `ke_input` |
| input | `ke_input` | default | the sink calls | live queries, a `ke_input_snapshot`, a queue of events |
| managed input | `IInput` | `Input` in `Karnix.Input` | the native `ke_input` | live queries, and one `InputSnapshot` through `GetSnapshot` |
| action maps | `ke_input_actions`, `ke_input_action_states` | framework | maps and actions added through the first, from code or from the `input` section of a configuration; one snapshot per frame | action values, polled through the second |
| node field | `ke_action_ref` | framework | an action name, written by a scene or by code | the action's value through `axis` and `pressed` of `ke_node_ctx` |
| system | the "input.actions" system of the module `ke_input_actions_evaluation_create` returns | framework | the `ke_input_action_states` and the `ke_input` it was given, then the schedule and set the system joins | the actions evaluated for the tick |

**The window feeds the sinks.** `ke_window_glfw_create` takes a borrowed, nullable `ke_input`.
While the window polls, each key, button, cursor and scroll event becomes a call to `on_key`,
`on_mouse_button`, `on_mouse_move` or `on_mouse_scroll`. With no input every event is dropped.
The SDK makes the input before the window and passes it to the window's constructor.

**An edge belongs to a frame.** `pressed` and `released` are set by the sink call that causes them
and cleared by the next `update` of `ke_input`; the queries and `get_snapshot` only read. Held
state (`down`, the cursor position) survives `update`. The queue of events is cleared by `update`
and by `drain_events`.

**A snapshot is a copy.** `get_snapshot` fills a `ke_input_snapshot` that holds no pointer back to
the input, so it can be read on any thread while the live object keeps changing. The live input
takes no lock: sinks, `update` and `get_snapshot` must not overlap.

## One tick

The host calls `PollEvents` on the window, then `Tick` on the scheduler. The window module registers
no system, so the sink calls of a poll never interleave with a tick. Inside the tick, the system
"input.actions" runs in the pre-update set: it calls `update` on the `ke_input`,
takes a snapshot with `get_snapshot` and evaluates the maps against it. Systems of later schedules read actions, never keys, so every read in the rest
of the tick sees the values of one evaluation.

**Actions are derived, not read from the edges.** The action layer reads only the `keys_down` and
`mouse_buttons_down` bitsets of the snapshot and derives its own edges by comparing one `evaluate`
with the previous one. Code polls action values; no event is delivered.

**Maps decide who hears a key.** `evaluate` walks the enabled maps from the highest priority down,
and a key or mouse button bound in one is masked out of the snapshot the maps after it read. A
disabled map's actions are inactive and mask nothing.

**A configuration is a list of calls.** `ke_input_actions_create` walks the sections under
`input.map` of the configuration it is given and adds each map, action and binding through the same
slots a program calls; with no configuration the maps are whatever the program adds.

## What the parts agree on without a contract

- The key and button codes are passed unchanged from the GLFW callbacks to `ke_input`; no table
  translates them.
- `KE_INPUT_MAX_KEYS` (512) and `KE_INPUT_MAX_MOUSE_BUTTONS` (32) bound the codes both sides send;
  a code outside them is ignored. The capacity of the event queue is private to the provider.
- The system name "input.actions" is a literal of `src/zig/framework/src/input_actions.zig`.
- The window is created with the settings `KE_WINDOW_SETTING_TITLE`, `KE_WINDOW_SETTING_WIDTH`,
  `KE_WINDOW_SETTING_HEIGHT` and `KE_WINDOW_SETTING_SCREEN_MODE`; the default composition hands it the "window" section of the project file.
