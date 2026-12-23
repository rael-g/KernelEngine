# Layers

This is a map of the four layers and of the files that cross them. How the boundary behaves is in
[abi.md](abi.md).

## The layers

| layer | where | holds |
|---|---|---|
| 1, contracts | `src/c/{data,api,spi}/<domain>/kernel_engine/<domain>/*.h` | vtable shapes, descriptor structs, components, enums; headers only |
| 2, plugins | `src/zig/<domain>/<plugin>/` | every implementation, one shared library each |
| 3, bindings | `src/csharp/<domain>/*/Native/Generated/` | P/Invoke surface generated from layers 1 and 2 |
| 4, managed | `src/csharp/<domain>/KernelEngine.*/` | wrappers, the C# node SDK, game code |

The C SDK is not a layer. Its headers are `src/sdk/c/`: helpers over the contracts a C game includes, and the
declarations of two libraries. `ke_sdk` (`src/zig/sdk/host/`) opens a project, giving its configuration and
assembly, and runs it; `ke_sdk_defaults` (`src/zig/sdk/defaults/`) adds the parts of the default desktop engine, so a
program that links only the first links no window and no GPU.

A file's layer is decided by where it sits. The domains are `ls src/c/*`; the plugins are the
`ctx.member("` calls of the root `build.zig`, and a plugin not declared there is not built.

**A plugin is a directory with its own `build.zig`.** It compiles to one dynamic library
installed under `lib/`. Its public surface is a factory header under `include/`, defined by an
`export fn`; everything behind it is reachable only through the vtable the factory returns.

**The root build configures every plugin.** The root `build.zig` makes each plugin a dependency;
a plugin reaches the contracts it consumes through the ABI packages its own `build.zig.zon`
declares, so a domain it did not ask for is not importable. All libraries are installed under the
one `--prefix` given to the root build.

**Layer 3 is generated from the headers.** ClangSharp produces the raw struct and function
surface; kabic (the kabic repository) produces the idiomatic projection from the doc tags of the
same headers, driven by `scripts/api_domains.json`. Neither output is edited by hand.

**Layer 4 reaches native code through layer 3.** The managed projects copy the plugin libraries
from `build/native/lib` (`NativeDependencies.targets`); game code starts from the SDK: a
`KernelEngineHost` opens an assembly, adds the parts of the libraries the host links, the project file's
`[composition]` table and what the game composes (the SDK's templates, `src/zig/assembly/templates/`, and its own
instances), and creates every instance when it starts.

## Source the plugins share

Behavior two plugins both need is a module of the `ke_common` package (`src/zig/common/`), which a
plugin names in the `common` list of its build description and imports by that name.

| file | module | gives |
|---|---|---|
| `src/zig/common/heap.zig` | `heap` | `gpa`, the allocator of every plugin, with `leaks` and `expectNoLeaks` |

## What decides which directory a file goes in

- What a caller may require of a whole class of implementations goes in `src/c/`: in `api/` when a game, in any
  language, would call it; in `spi/` when only implementations do; in `data/` when it is vocabulary both use.
- `data/` includes only `data/`; `api/` and `spi/` include `data/` and never each other. A library's `_parts.h`
  and `_log.h` include only `data/`. `scripts/check_engine_rules.cs` checks both, and a game builds without the
  `spi/` directories.
- An implementation, or the factory header that creates it, goes in `src/zig/<domain>/<plugin>/`.
- A contract header never lives under `src/zig/`, and a factory header never under `src/c/`.
- Anything generated goes in `Generated/` and is not edited.

## What the parts agree on without a contract

- The third-party option names, between the root `build.zig` and each plugin's `build.zig`.
- The `ke-lib-dir` option, the directory that holds a built library a plugin links.
- The name of a plugin library, between its `build.zig` and the `bindings` entry of
  `scripts/api_domains.json` that names the library to load.
