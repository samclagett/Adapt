#!/bin/bash
# Builds the browser version on a clean Linux machine, such as a web host. Fetches Godot first and checks it.
set -e
cd "$(dirname "$0")/.."
V=4.8-stable; U=https://github.com/godotengine/godot/releases/download/$V; W=$(mktemp -d)
for f in Godot_v${V}_linux.x86_64.zip Godot_v${V}_export_templates.tpz; do
  curl -fsSL -o "$W/$f" "$U/$f"
  (cd "$W" && curl -fsSL "$U/SHA512-SUMS.txt" | grep "  $f\$" | sha512sum -c -)
done
T="$HOME/.local/share/godot/export_templates/${V/-/.}"; mkdir -p "$T" "$W/bin"
python3 - "$W" "$T" "$V" <<'P'
import os, sys, zipfile
w, t, v = sys.argv[1:]
z = zipfile.ZipFile(f"{w}/Godot_v{v}_export_templates.tpz")
for n in ("version.txt", "web_nothreads_release.zip", "web_nothreads_debug.zip"):
    open(f"{t}/{n}", "wb").write(z.read("templates/" + n))
open(f"{w}/bin/godot", "wb").write(zipfile.ZipFile(f"{w}/Godot_v{v}_linux.x86_64.zip").read(f"Godot_v{v}_linux.x86_64"))
os.chmod(f"{w}/bin/godot", 0o755)
P
PATH="$W/bin:$PATH" ./tools/build-web.sh
