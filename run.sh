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

CACHE_FILE="$SCRIPT_DIR/.godot/global_script_class_cache.cfg"
HEAD_STAMP="$SCRIPT_DIR/.godot/last_import_head"
CUR_HEAD=""
if command -v git >/dev/null 2>&1 && [ -d "$SCRIPT_DIR/.git" ]; then
  CUR_HEAD="$(git -C "$SCRIPT_DIR" rev-parse HEAD 2>/dev/null || true)"
fi

NEEDS_IMPORT=false
if [ ! -f "$CACHE_FILE" ]; then
  NEEDS_IMPORT=true
elif [ -n "$CUR_HEAD" ] && [ "$(cat "$HEAD_STAMP" 2>/dev/null || true)" != "$CUR_HEAD" ]; then
  NEEDS_IMPORT=true
elif [ -n "$(find "$SCRIPT_DIR/core" "$SCRIPT_DIR/systems" "$SCRIPT_DIR/ui" "$SCRIPT_DIR/project.godot" -type f \( -name '*.gd' -o -name '*.gdshader' -o -name 'project.godot' \) -newer "$CACHE_FILE" -print -quit 2>/dev/null || true)" ]; then
  NEEDS_IMPORT=true
fi

if [ "$NEEDS_IMPORT" = true ]; then
  echo "Refreshing Godot class cache (--import) so all scripts load cleanly..."
  "$BIN" --headless --path "$SCRIPT_DIR" --import
  if [ -n "$CUR_HEAD" ]; then
    mkdir -p "$SCRIPT_DIR/.godot"
    echo "$CUR_HEAD" > "$HEAD_STAMP"
  fi
fi

# Convenience flag: ./run.sh --gl forces OpenGL3 compatibility driver for older/hybrid GPUs
EXTRA_ARGS=()
for arg in "$@"; do
  if [ "$arg" = "--gl" ]; then
    EXTRA_ARGS+=("--rendering-driver" "opengl3")
  else
    EXTRA_ARGS+=("$arg")
  fi
done

exec "$BIN" --path "$SCRIPT_DIR" "${EXTRA_ARGS[@]}"
