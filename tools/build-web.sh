#!/bin/bash
# Builds the browser version into build/web. Needs Godot 4.8 and its web export templates.
set -e
cd "$(dirname "$0")/.."
rm -rf build/web && mkdir -p build/web
godot --headless --path game --import >/dev/null 2>&1 || true
godot --headless --path game --export-release Web
mv build/web/index.pck build/web/world.wasm
cp worldgen/cover.jpg tools/web/* build/web/
rm -f build/web/index.png
ls -la build/web
