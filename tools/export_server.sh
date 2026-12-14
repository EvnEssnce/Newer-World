#!/bin/sh
# Exports the dedicated server for Linux x86_64 (the "Dedicated Server" preset:
# no textures or meshes, data/*.cfg packed inside) to build/export_server/, copies
# data/*.cfg beside it (build/export_server/data/: the server reads those first,
# so tuning is edited on the rented machine with no new export) and packs it all
# as build/export_server/NewerWorldServer.tar.gz.
# See HOSTING.md, "Rented server".
#   GODOT=/path/to/Godot_v4.7.2-stable_linux.x86_64 sh tools/export_server.sh
# (GODOT defaults to "godot" on PATH; on a Mac, the app in /Applications.)
# Needs Godot's Linux export templates once (linux_release.x86_64 in
# ~/.local/share/godot/export_templates/<version>/, or the editor's
# Editor > Manage Export Templates > Download and Install).
# Re-export after every code change: clients must run the same code.
set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd)

if [ -z "$GODOT" ]; then
    if command -v godot >/dev/null 2>&1; then
        GODOT=godot
    elif [ -x /Applications/Godot.app/Contents/MacOS/Godot ]; then
        GODOT=/Applications/Godot.app/Contents/MacOS/Godot
    else
        echo "Set GODOT to the Godot 4.7 binary." >&2
        exit 1
    fi
fi

OUT="$ROOT/build/export_server"
mkdir -p "$OUT"
rm -f "$OUT/NewerWorldServer.x86_64" "$OUT"/*.so "$OUT/NewerWorldServer.tar.gz"
rm -rf "$OUT/data"
STAMP="$ROOT/code_version.txt"
trap 'rm -f "$STAMP"' EXIT

# Registers class_name scripts (a fresh checkout or pull), like find_godot.ps1.
"$GODOT" --headless --path "$ROOT" --import >"$OUT/import.log" 2>&1 || true
# The code version (CodeVersion), packed in as code_version.txt: clients on
# other code are refused.
if ! "$GODOT" --headless --path "$ROOT" --script res://tools/write_code_version.gd \
        >"$OUT/version.log" 2>&1 || [ ! -f "$STAMP" ]; then
    tail -n 20 "$OUT/version.log"
    echo "Couldn't write the code version (logs in build/export_server)." >&2
    exit 1
fi
VERSION=$(tr -d '\r\n' <"$STAMP")
"$GODOT" --headless --path "$ROOT" --export-release "Dedicated Server" \
    "build/export_server/NewerWorldServer.x86_64" >"$OUT/export.log" 2>&1 || true
rm -f "$STAMP"
if [ ! -f "$OUT/NewerWorldServer.x86_64" ]; then
    tail -n 20 "$OUT/export.log"
    echo "Export failed (logs in build/export_server). Export templates installed?" >&2
    exit 1
fi
# The godot-sqlite .so is exported beside the binary; the server needs it.
if ! ls "$OUT"/*.so >/dev/null 2>&1; then
    echo "The godot-sqlite library wasn't exported beside the server." >&2
    exit 1
fi
# The tuning beside the binary (Tuning reads data/ next to an exported server,
# falling back to the packed copy file by file).
mkdir -p "$OUT/data"
cp "$ROOT"/data/*.cfg "$OUT/data/"
(cd "$OUT" && tar -czf NewerWorldServer.tar.gz NewerWorldServer.x86_64 ./*.so data)
echo "Exported $OUT/NewerWorldServer.x86_64 (code version $VERSION)"
echo "Copy $OUT/NewerWorldServer.tar.gz to the server (HOSTING.md, \"Rented server\")."
