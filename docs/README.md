# Documentation

Read in this order. The documentation is also built into a site, https://rael-g.github.io/KernelEngine/ ,
with `dotnet run scripts/verify.cs -- docs`.

## Foundations

1. [Decisions](decisions.md): every design decision with its reason, numbered and dated.
2. [Roadmap](roadmap.md): the work that is designed and not done, by arc.
3. [Conventions](conventions/index.md): the rules the code and the documents are written to; start with
   [Documentation](conventions/docs.md).

## Getting started

4. [Build](conventions/build.md#commands): building, testing and running a first example.

## The engine

5. [Architecture](architecture/index.md): one map per domain: its parts, what each receives and what it
   hands on.
6. [Formats](formats/index.md): the files the engine reads, and what it does with each key.
7. The reference, generated from the doc comments of the sources by `zig build docs`.

## Normative

These documents state the design: where one and the code disagree, the code is wrong or the document
is ahead ([conventions/docs.md](conventions/docs.md)). Every other document describes the code as it
is.

- [decisions.md](decisions.md)
- [roadmap.md](roadmap.md)
