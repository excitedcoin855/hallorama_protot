#!/usr/bin/env bash
set -euo pipefail

if [ -n "${GODOT_BIN:-}" ]; then
  BIN="$GODOT_BIN"
elif command -v godot >/dev/null 2>&1; then
  BIN="$(command -v godot)"
elif command -v godot4 >/dev/null 2>&1; then
  BIN="$(command -v godot4)"
elif [ -x "$HOME/.local/bin/godot" ]; then
  BIN="$HOME/.local/bin/godot"
else
  echo "ERROR: Godot 4 binary not found. Set GODOT_BIN=/path/to/godot"
  exit 1
fi

if [ ! -f ".godot/global_script_class_cache.cfg" ]; then
  echo "First run detected — building Godot class cache (--import)..."
  "$BIN" --headless --path . --import
fi

exec "$BIN" --path . "$@"
