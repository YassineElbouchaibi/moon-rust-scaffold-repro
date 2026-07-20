# Repro: Rust toolchain `scaffold_docker` leaves an empty `src/main.rs` in library crates (E0601)

Minimal moon workspace that reproduces the bug where the Rust toolchain plugin's
`scaffold_docker` writes an **empty** `src/main.rs` into a **library-only** crate
during the `Configs` scaffold phase. That placeholder is never pruned when the
real sources are overlaid, so cargo's binary auto-discovery (`autobins`) picks it
up as a phantom binary target with no `fn main` and the build fails:

```
error[E0601]: `main` function not found in crate `my_lib`
  = note: consider adding a `main` function to `packages/my-lib/src/main.rs`
error: could not compile `my-lib` (bin "my-lib") due to 1 previous error
```

The referenced `src/main.rs` **does not exist in this repository** — it is created
only inside the docker scaffold. A plain host-side `cargo build` passes.

> **Verified with moon 2.4.2** (`rust_toolchain` resolved by moon 2.4.2). Running
> `moon docker scaffold my-app` writes a 0-byte
> `.moon/docker/configs/packages/my-lib/src/main.rs`; the `sources` skeleton
> contains only the real `lib.rs`. Overlaying the two (as the Dockerfile does)
> leaves the empty `main.rs` in place and the build fails with E0601.

## When the bug surfaces (important)

The empty `main.rs` only breaks a build that actually **compiles `my-lib`'s
targets** — i.e. the phantom `bin "my-lib"`. That happens for:

- `cargo build` / `cargo build --workspace` (builds every target), or
- `cargo build --package my-lib` / `moon run my-lib:build` (builds the library
  itself, including its bins), or
- `moon run my-app:build` **when the app's build task depends on the library's
  build** (as configured here — `apps/my-app` `build` has `deps: ['my-lib:build']`).

A scoped `cargo build --package my-app` on its own would **not** surface it,
because cargo builds a dependency's *library* target only, never its bins.

## Layout

```
Cargo.toml                     # [workspace] members = apps/my-app, packages/my-lib
.moon/workspace.yml            # discovers apps/* and packages/*
.moon/toolchains.yml           # enables the built-in rust toolchain
apps/my-app/                   # binary crate (has src/main.rs), depends on my-lib
  Cargo.toml, moon.yml, src/main.rs
packages/my-lib/               # library-only: src/lib.rs, NO src/main.rs, no [[bin]]
  Cargo.toml, moon.yml, src/lib.rs
Dockerfile                     # full moon docker-flow reproduction
reproduce.sh                   # cargo-only reproduction (no moon / docker needed)
```

## Path A — Cargo-only (deterministic, no moon/docker required)

Requires only `cargo`/`rustc`. Run:

```bash
./reproduce.sh
```

Or by hand:

1. `cargo build --package my-lib` → **passes** (library-only crate, no stub).
2. `: > packages/my-lib/src/main.rs` — write an empty `main.rs` (exactly what the
   plugin does in the `Configs` phase).
3. `cargo build --package my-lib` → **fails** with `error[E0601]: main function not found`.
4. Add `autobins = false` under `[package]` in `packages/my-lib/Cargo.toml`
   (a commented line is already present to uncomment) → **builds again**.

## Path B — Full docker flow (equivalent, via moon)

Requires `docker` (moon is installed inside the image). Run:

```bash
docker build -f Dockerfile -t moon-rust-scaffold-repro .
```

The build:

1. `moon docker scaffold my-app` — the `Configs` phase writes the empty
   `src/main.rs` into `.moon/docker/configs/packages/my-lib/src/`. The `skeleton`
   stage prints its 0-byte size and shows that `sources` has only the real `lib.rs`.
2. `COPY .moon/docker/configs .` then `moon docker setup`.
3. `COPY .moon/docker/sources .` — overlays real sources; the empty
   `src/main.rs` from the configs skeleton is **not** pruned.
4. `moon run my-app:build` — runs `my-lib:build` first (its dependency) and
   fails with the same E0601.

## Expected behavior

After the sources are overlaid, each crate should contain exactly the files that
exist in the repository. A library-only crate should not carry a phantom
`src/main.rs`, and the build should compile it as a pure library.

## Environment

- moon: 2.4.2
- Rust toolchain plugin: `rust_toolchain` v1.0.6 (resolved by moon 2.4.2)
- Affected crate type: Rust `layer: library`, library-only (`src/lib.rs`, no
  `src/main.rs`, no `[[bin]]`)
