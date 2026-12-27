#!/usr/bin/env bash
set -euo pipefail

# Resolve repo root even when double-clicked from a file manager or Desktop shortcut
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ -n "${GODOT_BIN:-}" ]; then
  BIN="$GODOT_BIN"
elif command -v godot >/dev/null 2>&1; then
  BIN="$(command -v godot)"
elif command -v godot4 >/dev/null 2>&1; then
  BIN="$(command -v godot4)"
elif [ -x "$HOME/.local/bin/godot" ]; then
  BIN="$HOME/.local/bin/godot"
else
  echo "ERROR: Godot 4 binary not found. Set GODOT_BIN=/path/to/godot" >&2
  if command -v notify-send >/dev/null 2>&1; then
    notify-send "Hallorama Protot" "Godot 4 binary not found. Install godot 4.x or set GODOT_BIN." || true
  fi
  exit 1
fi

VER="$("$BIN" --headless --version 2>/dev/null || "$BIN" --version 2>/dev/null || echo "unknown")"
case "$VER" in
  4.*) ;;
  *)
    echo "ERROR: Hallorama Protot requires Godot 4.x (found: $VER)" >&2
    exit 1
    ;;
esac

if [ ! -f "$SCRIPT_DIR/.godot/global_script_class_cache.cfg" ]; then
  echo "First run detected — building Godot class cache (--import)..."
  "$BIN" --headless --path "$SCRIPT_DIR" --import
fi

exec "$BIN" --path "$SCRIPT_DIR" "$@"
