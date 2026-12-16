#!/usr/bin/env bash
# Rebuilds sokol-shdc.mjs + sokol-shdc.wasm (sokol-shdc as WebAssembly, -Os) from a pinned sokol-tools commit with
# emscripten, then checks them against SHA256SUMS. Needs git, node, emcc (brew install emscripten; built with 6.0.5).
# Usage: tools/stvis-pack/sokol-shdc/build.sh [work_dir]   (a bump: change SOKOL_TOOLS, rebuild, update SHA256SUMS,
# rerun `UPDATE_EXPECTED=1 npm test` and repack the presets)
set -euo pipefail
SOKOL_TOOLS=5dd1001e9ed5571aa1c1ae3404073662bc71c232
here=$(cd "$(dirname "$0")" && pwd -P)
work=${1:-$(mktemp -d)}
mkdir -p "$work" && cd "$work"
if [ ! -d sokol-tools/.git ]; then
    git clone -q https://github.com/floooh/sokol-tools.git
fi
git -C sokol-tools checkout -q "$SOKOL_TOOLS"
git -C sokol-tools submodule update -q --init --recursive
node "$here/makefile.mjs" "$work/sokol-tools"
make -j"$(sysctl -n hw.ncpu 2>/dev/null || nproc)" > build.log 2>&1 || { tail -20 build.log; exit 1; }
cp sokol-shdc.mjs sokol-shdc.wasm "$here/"
cd "$here" && shasum -a 256 -c SHA256SUMS
