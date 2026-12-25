# Build

`zig build`, run at the repository root, is the only native entry point. The root `build.zig` fetches toolchains, runs vcpkg, and takes every provider and
every C example into its own build graph as a path dependency (`build.zig.zon`; `Ctx.member` and
`Ctx.example` in `build.zig`). One `zig build` process compiles all of them, with one cache.

## Commands

```bash
zig build --prefix build/native --cache-dir build/zig-cache --global-cache-dir build/zig-global
zig build test --prefix build/native --cache-dir build/zig-cache --global-cache-dir build/zig-global
dotnet build
dotnet test Karnix.slnx
dotnet run scripts/verify.cs
```

The first builds every native library and tool; the second runs every provider's Zig tests; the next
two build and test the managed layer; `scripts/verify.cs` runs every stage the CI runs. The machine
needs Zig 0.16 and .NET 10.

A first example is Pong: `build/native/bin/c_pong` in C, after the native build, and
`dotnet run --project examples/csharp/games/pong` in C#.

## What the build needs from the machine

The project resolves its own dependencies. The machine provides Zig and the .NET SDK, and on Linux the
system's windowing and ALSA development headers that glfw and SDL3 are built against, whose libraries they load
from the machine at run time (`docs/conventions/ci.md`). Everything
else comes through a package manager and is kept under `build/`: the native libraries are vcpkg ports
built from source (`vcpkg.json`), the .NET packages come from NuGet (`nuget.config`), among them the
`libclang` the binding generator loads, and the Zig packages are declared in a `build.zig.zon`. The four
tools no package manager carries, vcpkg itself, `slangc`, `wgpu-native` and RenderDoc, are fetched by
`build.zig` at a pinned version, through `sh`.

So the first build on a machine, or after `build/` is deleted, downloads those packages and tools and
compiles every port, and takes far longer than any later one, which reuses `build/` and rebuilds only what
changed. A slow first build is the project resolving its own dependencies, not a fault.

## Where a dependency comes from

Dependency management is the way a dependency enters the project. It is declared to the package manager
of its language or of the project, which resolves it:

- **vcpkg** for native libraries (`vcpkg.json`).
- **NuGet** for .NET packages (`nuget.config`).
- **`build.zig.zon`** for Zig packages, for C sources that a `build.zig` compiles, and for the archives
  of the [fetched tools](#fetched-tools), declared `lazy` so only the ones the host and the target need
  are downloaded, each checked by its hash. A library a provider links is source built by the graph,
  never a binary chosen per operating system; a tool is the exception, a binary per host or target.

Two fallbacks exist, in this order, and each is an exception that has to be justified by the package
managers not carrying the thing:

1. **A fetch step in the root `build.zig`**, pinned to a version and to a SHA-256, for a file published
   outside any archive, which `build.zig.zon` cannot declare. `fetchFile` builds
   `scripts/fetch_file.zig` for the host and runs it; Zig caches the run on its arguments. The vcpkg
   binary is the one file taken this way, and the root `build.zig` is the only place that fetches: a
   dependency does not download tools on behalf of the build that uses it.
2. **A vendored copy**, under the rule for vendoring in `AGENTS.md`.

The machine is never a source. Beyond the prerequisites named above, nothing is looked for in the
environment or installed through the operating system's package manager.

When a tool is wanted and no package manager carries it, the first question is whether a library that
one of them does carry solves the same problem. A fetch step is what is left when the answer is no.

## Where output goes

Everything a build fetches or produces is under `build/`, apart from the `zig-pkg/` described below and two exceptions: the small markers `dotnet run` keeps for each script under `~/.local/share/dotnet/runfile`, which the tool does not let a repository relocate, and NuGet's HTTP cache, which only a command run through `scripts/verify.cs` keeps under `build/nuget/http-cache` (`NUGET_HTTP_CACHE_PATH`, set for every child process there; a `dotnet build` typed by hand writes to `~/.local/share/NuGet`):

| directory | holds |
|---|---|
| `build/tools/` | the tools laid out from their packages: vcpkg, `slangc`, RenderDoc |
| `build/vcpkg-installed/<triplet>/` | the ports vcpkg installed |
| `build/vcpkg-archives/`, `build/vcpkg-registries/` | vcpkg's binary archives of compiled ports and its registry checkouts; the root build gives `vcpkg install` these paths through `VCPKG_DEFAULT_BINARY_CACHE` and `X_VCPKG_REGISTRIES_CACHE` |
| `build/zig-global/` | Zig's global cache, when the root build is given `--global-cache-dir build/zig-global`, as `scripts/verify.cs` gives it; the vcpkg ports' `zig cc` is always given it |
| `build/nuget/packages/` | NuGet's global packages folder, set by `nuget.config` at the repository root |
| `build/nuget/http-cache/` | NuGet's HTTP cache, set by `scripts/verify.cs` for the commands it runs |
| `build/zig-cache/` | Zig's local cache, when the root build is given `--cache-dir build/zig-cache`, as `scripts/verify.cs`, `scripts/coverage.cs` and `scripts/check_sdk.cs` give it; the vcpkg ports' `zig cc` is always given it. The `zig-cache` stage of `scripts/verify.cs` deletes it past a size ceiling, and every `.zig-cache` under `src/` (`scripts/trim_zig_cache.cs`). A `zig build` typed without the option caches into `.zig-cache/` beside the invocation |
| `<--prefix>/lib`, `/bin`, `/gen` | provider libraries, executables, generated shader output |

`--prefix` is the install root the caller picks. The root installs every provider's library under
`lib` and every example's executable under `bin`, named after the example
so all of them converge in one tree.

A Zig package is declared by URL and hash in a `build.zig.zon`: `docir` in the root's, `zmath` in
that of each provider that imports it. Zig 0.16 unpacks every package of a build into `zig-pkg/` beside
the `build.zig` that was invoked and offers no option to move it, so the root build keeps one
`zig-pkg/` at the repository root, ignored by git. It is the one thing a build writes outside
`build/` and outside the user's home.

## Which headers the libraries were built from

After every provider is built, the root build writes `<--prefix>/abi.stamp`: one line per contract header
(`src/c/**/*.h`), SDK header (`src/sdk/c/**/*.h`) and factory header (`src/zig/**/include/**/*.h`), each a
SHA-256 of the file with its carriage returns removed (`scripts/abi_stamp.zig`). `tests/csharp/Karnix.Kernel.Tests/NativeFreshnessTests.cs`
re-hashes those headers under `build/native` and fails, naming the files, when one has changed since
the libraries were built, or when there is no stamp. A library built from an older header still loads,
and nothing else tells it apart from a current one.

## What a provider receives

A provider's `build.zig` is a description handed to `ke_build.library` (`src/zig/build/build.zig`): its
root file, the ABI packages of the contracts it consumes, the `ke_common` modules it uses, the
third-party headers it translates and its tests. The contracts reach it as the Zig packages kabic
generates, declared in the provider's own `build.zig.zon`, so a contract the provider did not declare is
not importable. Its options are only the paths of the third-party libraries it wraps
(`glfw-include`, `glfw-lib`), each required. The root passes them as the arguments of
`b.dependency`, with its own `target` and `optimize`, from its `ctx.member` call; the same
`build.zig` still runs alone from its directory, given the same options as `-D` flags.

A provider that links another provider's library takes it from `<--prefix>/lib`, so the root makes its
compile step wait for the steps listed in the `deps` argument of `Ctx.member`:
the install steps of the providers it links, and the fetch or shader steps it reads the output of.

A provider written in CΔ is a `.csproj` that `Ctx.cdeltaMember` builds with `cdc`. It lists the contract
directories it reads, takes the ports from the `KarnixPorts` variable, and links with a version script of its
own, `exports.map`. Its tests use `CDelta.Testing.Substitutes`, built from the sources of the pinned CΔ release.

## What a provider library exports

On Linux `ke_build.library` gives every library the version script `src/zig/build/exports.map`, which keeps
only the `ke_` symbols in its export table, so the third-party code a provider compiles in is not offered to a
host or to another library. As a workaround for Zig's own linker, which ignores a version script, the
library is compiled with LLVM and linked by LLD. `scripts/check_exports.cs` reads every library the root
build declares under `build/native/lib` and fails when one exports a symbol the headers under its
provider's `include/` do not declare. It reads ELF only; the Windows DLLs are not checked.

## Tests

`Ctx.member` takes a required `Tests` argument, `.has_tests` or `.no_tests`, so a
provider cannot be declared without answering the question. For a `.has_tests` provider the root hangs
the provider's own `test` step off its `test` step, and makes every test run wait for the installed
libraries, since a test may load one. The provider's test module is built
with the options its library was given, because both come from the one `b.dependency` call.

## Fetched tools

| tool | pinned at | fetched by |
|---|---|---|
| vcpkg | `2026-07-13` | the bundle as `vcpkg_bundle` in `build.zig.zon`; the binary by `fetchFile`, with a SHA-256 |
| slangc | `2026.19` | `slang_linux`, `slang_windows` in `build.zig.zon` |
| wgpu-native | `v24.0.3.1` | `wgpu_linux`, `wgpu_windows` in `build.zig.zon` |
| RenderDoc | `1.46` | `renderdoc_linux`, `renderdoc_windows` in `build.zig.zon` |

wgpu-native is used where Zig unpacked it. vcpkg, `slangc` and RenderDoc are laid out under
`build/tools/` by a `ToolTree` step (`scripts/tool_tree.zig`), because each needs what its package
cannot carry: vcpkg a writable root holding the bundle and the binary, `slangc` and `renderdoccmd` the
executable bit an archive's files lose in Zig's cache, RenderDoc a Vulkan layer manifest whose
library path points into the laid-out tree. A step leaves a tree whose stamp names its version as
it is. No step runs `sh`, `curl`, `tar`, `unzip`, `cp` or `sha256sum`.

vcpkg runs in manifest mode against `vcpkg.json` with the overlay triplets in `vcpkg-triplets/`,
installing into `build/vcpkg-installed`. The triplet of a platform is the one `vcpkg-triplets/`
holds for it, `<arch>-<os>-zig`, and vcpkg's own `<arch>-<os>` when it holds none; any other is
named with `-Dvcpkg-triplet` (and `-Dvcpkg-host-triplet` for the host). The build carries tool
packages for x86_64 Linux and Windows only; on any other host or target it stops and names the
option to pass: `-Dslangc`, `-Dwgpu-native` or `-Dvcpkg-root`.

The install step is skipped when the installed tree is current. The root build hashes `vcpkg.json`,
`vcpkg-configuration.json`, every file in `vcpkg-triplets/`, the vcpkg version and the Zig version
building it, and compares the digest with `build/vcpkg-installed/ke-ports.stamp`. A match with the
triplet's `lib/` present leaves vcpkg out of the build graph; any difference, or a missing stamp, runs
vcpkg and writes the stamp afterwards. vcpkg re-evaluates every port on each run otherwise, which on
a Windows runner costs minutes even when nothing was rebuilt.

## Documentation

`zig build docs` reads the sources as two documents and writes each under `<--prefix>/docs/`: as
one JSON file, as one Markdown file, and as a directory of pages with an `index.md` and a `toc.yml`
that a site generator takes as it is. `engine` is every C header and Zig file under `src`, each
once, at the path it has there: the contracts under `c/`, each provider under `zig/` with its factory
header and its implementation files apart. `kabic` is the kabic repository, one page per namespace
and per type. Every `build.zig` and every `third_party` directory is left out, and so are
`src/csharp` and `src/shaders` from the first. The steps come from `docir`, a dependency of the
root `build.zig.zon` whose `build.zig` the root imports.

The same program is installed as `<--prefix>/bin/docir` by the default build and by `zig build
docs`. `docir query <name> src` answers from the sources directly, with no document made first.

## Shaders

Each shader is compiled to WGSL by the fetched `slangc`, run by `Ctx.shader` in the root `build.zig`,
which installs the WGSL and its reflection into the shared shaders directory. An authored material is
compiled once per pass: `Ctx.materialShaders` reads the material and the pass's template while the
build graph is made, writes a wrapper binding the material into the pass's entry points, and
compiles it like any other shader. A C example compiles its own shader with `slangc` and takes the
WGSL in with `#embed`. The native build needs Zig alone; .NET is the managed side's.

## Windows

The root `build.zig` separates what runs on the machine doing the build (the **host**) from what is built for (the **target**). The target decides the vcpkg triplet and the wgpu-native library; the host decides which `vcpkg` and `slangc` binaries are fetched and run, and the `--host-triplet`.

| what | decided by | Windows | elsewhere |
|---|---|---|---|
| vcpkg triplet | target, unless `-Dvcpkg-triplet` | `x64-windows-zig` | `x64-linux-zig` on x86_64 Linux |
| wgpu-native | target | `wgpu_windows`, `wgpu_native.dll` | `wgpu_linux`, `libwgpu_native.so` |
| vcpkg binary | host | `vcpkg.exe` | `vcpkg` (the `glibc` asset) |
| `slangc` | host | `slang_windows`, `slangc.exe` | `slang_linux`, `slangc` |

That split is what lets a Linux host build the Windows target: `dotnet run scripts/verify.cs -- cross-windows` runs `zig build -Dtarget=x86_64-windows-gnu` into `build/cross-windows`, with the ports installed under their own root, `build/vcpkg-installed-x64-windows-zig`, because a vcpkg manifest root keeps one triplet's packages and installing another would remove the first. It compiles and links every provider, example and DLL; it does not run any of them, and it cannot reproduce what the Windows runner image brings (its `tar`, its `ccache`).

Every provider is given the root's target, and the Windows triplet builds vcpkg ports with
`zig cc` through a mingw-style toolchain file, so no Visual Studio or Windows SDK is involved. Both
toolchain files include `vcpkg-triplets/zig-common.cmake`, which names `zig` as the C and C++ compiler
with `cc` and `c++` as its leading argument and archives with `zig ar`, so there is no wrapper script
per command and none per shell; they add only the target system and, for Windows, `-target
x86_64-windows-gnu`. Static archives keep the GNU `lib*.a` naming; assimp's `zlib` and
`minizip` archives are named `libzs.a` and `libminizips[d].a` there.

A provider library is installed under Zig's own per-target name: `<name>.dll` on Windows, with no `lib`
prefix, and `lib<name>.so` elsewhere. After every provider and the wgpu-native
copy are built, the root copies every `*.dll` from `lib/` into `bin/` as well, so that an executable
in `bin/` finds its libraries beside it. On other targets nothing is copied to
`bin/`.

## Where the managed build takes the libraries from

The C# projects do not run any of this. Each one that calls a native library copies it from
`<repo>/build/native/lib` into its own output directory, using the platform's prefix and extension
(`src/csharp/NativeDependencies.targets`); on Windows that is `<name>.dll` from `lib/`, not
from `bin/`. How a project names what it needs, and what happens when the copy is stale, is in
`docs/conventions/managed-build.md`.
