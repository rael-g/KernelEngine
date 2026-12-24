# Continuous integration

One workflow, `.github/workflows/ci.yml`, with four jobs: `build-and-test` and `visual`, which run on a push to any
branch and on every pull request, and `publish-docs` and `main-history`, which run on a push to `main` only. A newer run for the same workflow and ref cancels the older one,
and a job is stopped after 45 minutes.

## Where it runs

A matrix of `ubuntu-latest` and `windows-latest`. Two targets are what keeps "backend-agnostic" and
"no platform favoritism" honest: the build carries a triplet for each, and only running both shows
that both still pass. `fail-fast` is off, so one platform's failure does not stop the other, and
which of them broke is most of the diagnosis. Every step uses `bash` on both, so each command is
written once and a path or binary name never differs by runner. The Windows leg builds the
`x64-windows-zig` triplet for the `x86_64-windows-gnu` target that
`docs/conventions/build.md` describes.

## What it runs, in order

| step | command | platforms |
|---|---|---|
| checkout | `actions/checkout@v4` with `lfs: true`, so LFS-tracked fixtures are files and not pointers, and `submodules: true`, which brings kabic into `external/kabic` | both |
| windowing headers | `apt-get install` of the X11, Wayland, OpenGL and ALSA development packages and `pkg-config`; vcpkg builds glfw3 and SDL3 from source and needs them, which Windows takes from the SDK the runner has | Linux |
| Zig | `mlugg/setup-zig@v2`, version `0.16.0` | both |
| .NET | `actions/setup-dotnet@v4`, `10.0.x` | both |
| vcpkg cache | restores `build/tools` and `build/vcpkg-installed`, keyed on `vcpkg.json`, `vcpkg-configuration.json` and `vcpkg-triplets/**` | both |
| clang headers cache | `build/cache`, keyed on `external/kabic/src/Kabic.Bindings/ClangResourceDir.cs` | Linux |
| Zig cache | restores `build/zig-global` from the latest run of the same OS, and saves it after the build, even when the build failed | both |
| NuGet cache | `~/.nuget/packages`, keyed on every `.csproj`, with the OS prefix as fallback | both |
| native build | `dotnet run scripts/verify.cs -- build` | both |
| save vcpkg | saves the vcpkg cache after the build, even when the build failed, unless the restore was a hit | both |
| vcpkg build logs | on failure, the tail of every vcpkg build log | both |
| native tests | `dotnet run scripts/verify.cs -- test-native` | both |
| managed tests | `dotnet run scripts/verify.cs -- test-managed` | both |
| smoke test | `dotnet run scripts/verify.cs -- smoke` | both |
| SDK | `dotnet run scripts/verify.cs -- sdk`, the C Pong built with CMake against the install | Linux only |
| gates | `dotnet run scripts/verify.cs -- gates` | Linux only |
| documentation site | `dotnet run scripts/verify.cs -- docs` | Linux only |

All four caches are for speed and never for correctness: a miss costs the vcpkg ports' build time or
the download, and is repopulated by the build itself. The clang headers are fetched by
`kabic check bindings` into `build/cache` on its first run, and that cache is Linux-only because the gates
are. A vcpkg cache that is restored but whose ports are rebuilt anyway means a package's ABI hash
changed; the triplets pass `PATH` through as untracked for that reason, so a runner-specific `PATH`
does not enter the hash.

`scripts/verify.cs` is the one entry point the local run shares with this workflow: `zig-cache` runs `scripts/trim_zig_cache.cs`, which deletes `build/zig-cache` when it is larger than a ceiling, since Zig never evicts from it, and every `.zig-cache` under `src/`, which an editor writes (`--zig-cache-ceiling-gib=<size>` replaces the script's default), `build` is `zig build --prefix build/native` followed by `dotnet build Karnix.slnx`, `test-native` the same with `test`, which also runs `c_pong_headless`, the C Pong assembled from the providers' parts and played headless by a script, failing unless a goal is scored, and `c_engine_headless`, three scripted runs without a window (input actions, physics, scenes) that fail when a frame-window assertion does not hold, `test-managed` is `dotnet test Karnix.slnx`, `smoke` runs `tests/stress/node_stress`, which needs no display and fails when its nodes lose a borrow or a signal, `exports` runs `scripts/check_exports.cs`, `sdk` runs `scripts/check_sdk.cs`, `gates` runs the `kabic check` commands, every `scripts/check_*.cs` it finds and `dotnet format --verify-no-changes`, which holds the C# to `.editorconfig`, generated files included, `zig-fmt` runs `zig fmt --check` over the Zig sources outside the generated `abi/` directories, `docs` generates the reference pages and builds the site with DocFX into `build/docs-site`, failing on
a warning such as a link to a section that does not exist, `coverage` runs only when named: `scripts/coverage.cs` measures the C#, the Zig and our C (the C SDK and the inline code under `src/c`, run by the C integration executables under kcov) and prints one report, with no floor, and `visual` is described below. With no stage it runs those eleven in that order and prints each step's time. `--keep-going` does not stop at the first failing step. Each stage runs alone when it is the only one named.

Three more stages exist for the Windows target and are run only when named: `cross-windows` builds it, `test-windows` runs its Zig tests under Wine, and `test-managed-windows` builds each project of the solution under `tests/csharp/` and `tests/integration/` against the Windows libraries and runs its assembly under Wine with the Windows .NET SDK. `scripts/ci_local.cs -- --windows` runs the three inside the image `scripts/ci/Dockerfile.wine` describes, which is where Wine and that SDK come from.

`scripts/ci_local.cs` first asks the remote of each submodule for the commit `HEAD` pins, and fails when the remote does not serve it, since the hosted checkout would fail the same way: a submodule is pushed before the engine. `--working-tree`, which checks work not committed yet, skips that question.

`scripts/ci_local.cs` builds a fresh clone with no Zig cache, so every step of the engine's own build runs cold. The one thing it keeps between runs is the Docker volume `ke-ci-vcpkg-archives`, mounted at `build/vcpkg-archives`: vcpkg restores a compiled port from it only when the port's ABI hash matches, which covers its version, the triplet, the compiler and the flags. `--cache` also keeps `build/tools` and the installed ports.

`dotnet test Karnix.slnx` builds every project the solution lists, so each C# example is
compiled, and runs the test projects it lists: `Configuration` and `Kernel` under `tests/csharp/`, and `Integration` under
`tests/integration/`, which composes real providers. kabic's own tests live in its repository.
It runs with no `LD_LIBRARY_PATH` set; no step in the workflow sets one.

The eleven gates are the `kabic check` commands `drift`, `bindings`, `api-coverage`, `reconstruction` and `zig`,
and the engine's scripts `check_abi_layout`, `check_component_fields`, `check_docs`, `check_engine_rules`,
`check_exports` and `check_sdk`. `check_docs` checks that a map or a guide names only what the sources declare, that no document
cites a line, and that every document is in the index. `check_engine_rules` checks the rules of `AGENTS.md` that can be read off the tracked files, each
against a ceiling that can only go down. The scripts are found by `verify.cs` rather than
listed in the workflow, so a gate added under `scripts/` runs without the workflow being edited.
What each one fails on is stated by the check itself, in the kabic repository, `src/Kabic.Cli/` and in the
scripts. They are Linux-only: they compare generated text against headers and
read no compiler or linker output, so the answer cannot differ by runner.

## What `visual` checks

The job builds the image `scripts/ci/Dockerfile` describes, a base pinned by digest with packages from
one apt snapshot, and runs `verify.cs -- build visual` inside it. `scripts/visual.cs` runs each capture
example with the image's lavapipe software Vulkan driver, and compares the PNG it writes, texel by texel
and with no tolerance, against the one of the same name under `tests/visual/golden/linux-lavapipe/`. The pinned driver
is what makes an exact comparison hold: another driver rounds differently. The image names its apt
snapshot in `KE_CI_IMAGE_SNAPSHOT`, and the script exits 2 unless that is the snapshot the `Dockerfile` pins
and lavapipe is installed. An image built from an older `Dockerfile` is rebuilt with
`scripts/ci_local.cs -- --rebuild-image`. A failure uploads `build/visual` as an artifact, with the images that were drawn.
`scripts/ci_local.cs -- --update-golden` records the goldens from the same image.

## What `capture` checks

`capture` is a stage of `verify.cs` that runs only when named, and no job runs it. `scripts/capture.cs`
starts `c_demo_16 --renderdoc` through the `renderdoccmd` the native build fetched into `build/tools/`,
on the same lavapipe driver, with the Vulkan layer manifest the build wrote beside it. The example then
draws into a render target that has RenderDoc capture its last frame. The script converts the capture
to XML with `renderdoccmd convert`, collects the debug labels the frame's passes were recorded under,
sorts them, and compares the list against `tests/visual/golden/linux-lavapipe/c_demo_16.passes`. The list is sorted
because passes record on several workers at once, so their order in the capture file varies between
runs. The capture stays in `build/capture/linux-lavapipe/`, where RenderDoc opens it; `--update` records
the list.

## Where the documentation site goes

The Linux job builds the site with the `docs` stage on every push, so a document that no longer
builds fails the run on the branch that broke it. On a push to `main` the same job uploads
`build/docs-site`, and the `publish-docs` job deploys it to GitHub Pages. The repository's Pages
source has to be set to GitHub Actions for the deployment to be accepted.

## What `main-history` checks

Every commit on `main` has a Conventional Commit subject (`docs/conventions/git.md`), so the changelog is
read from the subjects. For the commits a push adds to the first-parent line, the job fails when a subject
is not `feat`, `fix`, `refactor`, `docs`, `test` or `chore` followed by a summary. It runs after the push, so it reports a violation
and does not prevent one.

## What it leaves out

- **Running the examples.** No example is started; `visual` runs only the capture fixtures under
  `tests/visual/`, so a defect that only shows when an example starts is not caught here.
- **Coverage.** No job calls it; `verify.cs -- coverage` runs `scripts/coverage.cs`, which prints the C#, Zig and our C tables and never fails on a number.
- **Artifacts.** The libraries it builds are discarded with the runner; the only upload is the images of
  a failed `visual`.
- **Zig generation.** Nothing calls `kabic write zig`; `kabic check zig` compares the Zig packages against the
  headers, and kabic's own tests exercise the Zig backend on synthetic shapes.
