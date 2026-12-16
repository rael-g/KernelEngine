# KernelEngine

KernelEngine is a microkernel game engine. Its contracts are C headers, ABI-stable and the whole public
API; providers written in Zig and CΔ implement them; a game is written in C, CΔ or C# against the same
contracts.

- No core beyond the contracts: every capability is a provider a game composes, or leaves out.
- C first: a feature is done when a C game uses it without friction; other languages are projections.
- Nodes over an ECS: game code reads parts and raises events, and the job system runs it.
- The documents are the specification, written before the code.
- Every behaviour is tested headless, without a human eye.

Start at [docs/README.md](docs/README.md).
