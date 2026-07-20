#!/usr/bin/env bash
#
# Cargo-only reproduction of the moon Rust `scaffold_docker` E0601 bug.
# Requires ONLY cargo/rustc — no moon and no docker needed.
#
#   Usage:  ./reproduce.sh
#
# It reproduces exactly what the docker `Configs` scaffold phase does (writes an
# empty src/main.rs into the library-only crate) and shows cargo failing with
# error[E0601]. It restores the pristine repo state on exit.

set -uo pipefail
cd "$(dirname "$0")"

hr() { printf '\n========== %s ==========\n' "$1"; }

cleanup() {
  hr "cleanup: restoring pristine repo state"
  [ -f packages/my-lib/Cargo.toml.bak ] && mv -f packages/my-lib/Cargo.toml.bak packages/my-lib/Cargo.toml
  rm -f packages/my-lib/src/main.rs
  echo "packages/my-lib/src now contains: $(ls packages/my-lib/src/)"
}
trap cleanup EXIT

hr "1) cargo build --package my-lib   (library-only crate — expect SUCCESS)"
cargo build --package my-lib
echo "exit=$?"

hr "2) write an EMPTY src/main.rs   (exactly what scaffold_docker's Configs phase writes)"
: > packages/my-lib/src/main.rs
ls -la packages/my-lib/src/

hr "3) cargo build --package my-lib   (expect FAILURE: error[E0601])"
if cargo build --package my-lib; then
  echo "UNEXPECTED: build succeeded — bug did NOT reproduce"
else
  echo "exit=$?  <-- non-zero == bug reproduced (E0601: main function not found)"
fi

hr "4) workaround: uncomment 'autobins = false' in packages/my-lib/Cargo.toml (expect SUCCESS)"
sed -i.bak 's/^# autobins = false/autobins = false/' packages/my-lib/Cargo.toml
grep -n 'autobins' packages/my-lib/Cargo.toml
cargo build --package my-lib
echo "exit=$?"
