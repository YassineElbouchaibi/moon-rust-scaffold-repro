# syntax=docker/dockerfile:1
#
# Full docker-flow reproduction of the moon Rust `scaffold_docker` E0601 bug.
#
#   Build it with:   docker build -f Dockerfile -t moon-rust-scaffold-repro .
#
# The `build` stage fails at `moon run my-app:build` with:
#   error[E0601]: `main` function not found in crate `my_lib`
# because the empty `packages/my-lib/src/main.rs` written during the `Configs`
# scaffold phase is not pruned by the `Sources` phase, and cargo's `autobins`
# then treats it as a phantom binary target with no `fn main`.

########## BASE ##########
FROM rust:1.88 AS base
WORKDIR /app
# Install the moon CLI. Pin to the version this repro targets (adjust as needed).
ENV MOON_VERSION=2.4.2
RUN curl -fsSL https://moonrepo.dev/install/moon.sh | bash -s -- "${MOON_VERSION}" \
    && cp /root/.moon/bin/moon /usr/local/bin/moon \
    && moon --version

########## SKELETON ##########
# The `Configs` scaffold phase runs here. This is where the Rust toolchain
# plugin writes the empty `src/main.rs` placeholder into every project,
# including the library-only `packages/my-lib`.
FROM base AS skeleton
COPY . .
RUN moon docker scaffold my-app
# Proof the phantom placeholder is present in the scaffolded sources (0 bytes,
# no `fn main`) — this file does NOT exist in the repository:
RUN echo "== .moon/docker/sources/packages/my-lib/src ==" \
    && ls -la .moon/docker/sources/packages/my-lib/src/ \
    && echo "== phantom main.rs byte size ==" \
    && wc -c .moon/docker/sources/packages/my-lib/src/main.rs

########## BUILD ##########
FROM base AS build
# 1) Configs skeleton, then toolchain setup.
COPY --from=skeleton /app/.moon/docker/configs .
RUN moon docker setup
# 2) Overlay the real sources. The empty my-lib/src/main.rs is NOT pruned here.
COPY --from=skeleton /app/.moon/docker/sources .
# 3) Build. Fails with error[E0601]: `main` function not found in crate `my_lib`.
RUN moon run my-app:build
