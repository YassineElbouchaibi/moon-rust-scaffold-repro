# syntax=docker/dockerfile:1
#
# Full docker-flow reproduction of the moon Rust `scaffold_docker` E0601 bug.
#
#   docker build -f Dockerfile -t moon-rust-scaffold-repro .
#
# The `build` stage fails at `moon run my-app:build` with:
#   error[E0601]: `main` function not found in crate `my_lib`
# because the empty `packages/my-lib/src/main.rs` written during the `Configs`
# scaffold phase (into `.moon/docker/configs`) is not pruned when the real
# sources are overlaid, and cargo's `autobins` then treats it as a phantom
# binary target with no `fn main`.

########## BASE ##########
FROM rust:1.88 AS base
WORKDIR /app
# Install the moon CLI. Pin to the version this repro targets (adjust as needed).
ENV MOON_VERSION=2.4.2
RUN curl -fsSL https://moonrepo.dev/install/moon.sh | bash -s -- "${MOON_VERSION}" \
    && cp /root/.moon/bin/moon /usr/local/bin/moon \
    && moon --version

########## SKELETON ##########
# The `Configs` scaffold phase runs here. The Rust toolchain plugin writes an
# empty `src/lib.rs` AND `src/main.rs` into EVERY project's configs skeleton,
# including the library-only `packages/my-lib`.
FROM base AS skeleton
COPY . .
RUN moon docker scaffold my-app
# Proof: the Configs skeleton carries a 0-byte, `fn main`-less main.rs for the
# library crate — a file that does NOT exist in the repository...
RUN echo "== .moon/docker/configs/packages/my-lib/src (scaffolded stubs) ==" \
    && ls -la .moon/docker/configs/packages/my-lib/src/ \
    && echo "-- phantom main.rs byte size (0 == empty) --" \
    && wc -c .moon/docker/configs/packages/my-lib/src/main.rs \
    && echo "== .moon/docker/sources/packages/my-lib/src (real files only) ==" \
    && ls -la .moon/docker/sources/packages/my-lib/src/

########## BUILD ##########
FROM base AS build
# 1) Configs skeleton (includes the empty my-lib/src/main.rs), then setup.
COPY --from=skeleton /app/.moon/docker/configs .
RUN moon docker setup
# 2) Overlay the real sources. my-lib real lib.rs lands, but nothing overwrites
#    or prunes the empty main.rs left by the configs skeleton.
COPY --from=skeleton /app/.moon/docker/sources .
# Proof of the un-pruned phantom in the final tree:
RUN echo "== overlaid packages/my-lib/src (real lib.rs + phantom empty main.rs) ==" \
    && ls -la packages/my-lib/src/ \
    && echo "-- main.rs byte size --" && wc -c packages/my-lib/src/main.rs
# 3) Build. `my-app:build` depends on `my-lib:build`, which compiles my-lib's
#    targets (including the phantom bin) and fails with error[E0601].
RUN moon run my-app:build
