# Documentation

The documentation is built into a site, https://rael-g.github.io/KernelEngine/ , with
`dotnet run scripts/verify.cs -- docs`. Each section has an index of its pages:

- [Decisions](decisions.md): every design decision with its reason, numbered and dated.
- [Roadmap](roadmap.md): the work that is designed and not done, by arc.

- [Architecture](architecture/index.md): one map per domain: its parts, what each receives and what
  it hands on.
- [Conventions](conventions/index.md): the rules the code and the documents are written to.
- [Formats](formats/index.md): the files the engine reads, and what it does with each key.

The reference pages are generated from the doc comments of the sources by `zig build docs`.

## Normative

These documents state the design: where one and the code disagree, the code is wrong or the document
is ahead ([conventions/docs.md](conventions/docs.md)). Every other document describes the code as it
is.

- [decisions.md](decisions.md)
- [roadmap.md](roadmap.md)
