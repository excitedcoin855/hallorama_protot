#!/usr/bin/env bash
set -euo pipefail

# Hallorama Protot — Standalone Executable Exporter (Root or Individual Game)
# Usage: ./export.sh [linux | windows | all] [game_slug]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${1:-linux}"
GAME_SLUG="${2:-}"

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
  exit 1
fi

VER_RAW="$("$BIN" --headless --version 2>/dev/null || echo "")"
VER_SHORT="$(echo "$VER_RAW" | grep -oE '^[0-9]+\.[0-9]+(\.[0-9]+)?' || true)"
TEMPLATE_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/${VER_SHORT}.stable"

DATA_SRC="$SCRIPT_DIR"
OUT_PREFIX="hallorama_protot"
if [ -n "$GAME_SLUG" ]; then
  DATA_SRC="$SCRIPT_DIR/games/$GAME_SLUG"
  OUT_PREFIX="$GAME_SLUG"
  if [ ! -d "$DATA_SRC" ]; then
    echo "ERROR: Game folder not found: $DATA_SRC" >&2
    exit 1
  fi
fi

copy_sidecar() {
  local out_dir="$1"
  mkdir -p "$out_dir"
  for d in state bridge cutscenes dialogues assets; do
    rm -rf "$out_dir/$d"
    if [ -d "$DATA_SRC/$d" ]; then
      cp -r "$DATA_SRC/$d" "$out_dir/$d"
    fi
  done
  if [ -n "$GAME_SLUG" ]; then
    # Exported single-game binary reads state/assets directly beside the executable
    mkdir -p "$out_dir/state"
    echo '{"active_game":""}' > "$out_dir/state/active_game.json"
  fi
}

export_one() {
  local preset="$1"
  local out_dir="$2"
  local out_file="$3"

  if [ ! -d "$TEMPLATE_DIR" ]; then
    echo "ERROR: Godot export templates not found at:" >&2
    echo "  $TEMPLATE_DIR" >&2
    echo "" >&2
    echo "To install them once:" >&2
    echo "  Open Godot -> Editor -> Manage Export Templates -> Download and Install" >&2
    echo "OR run the GitHub Actions workflow 'Build Executables (.exe & Linux)' on GitHub!" >&2
    exit 1
  fi

  mkdir -p "$out_dir"
  echo "=== Building $preset (${OUT_PREFIX}) -> $out_file ==="
  "$BIN" --headless --path "$SCRIPT_DIR" --import >/dev/null 2>&1 || true
  "$BIN" --headless --path "$SCRIPT_DIR" --export-release "$preset" "$out_file"
  copy_sidecar "$out_dir"
  echo "DONE: $out_file (with editable sidecar folders from $DATA_SRC)"
}

case "$TARGET" in
  linux)
    export_one "Linux" "$SCRIPT_DIR/dist/${OUT_PREFIX}-linux" "$SCRIPT_DIR/dist/${OUT_PREFIX}-linux/${OUT_PREFIX}.x86_64"
    chmod +x "$SCRIPT_DIR/dist/${OUT_PREFIX}-linux/${OUT_PREFIX}.x86_64"
    ;;
  windows|win|exe)
    export_one "Windows Desktop" "$SCRIPT_DIR/dist/${OUT_PREFIX}-windows" "$SCRIPT_DIR/dist/${OUT_PREFIX}-windows/${OUT_PREFIX}.exe"
    ;;
  all)
    export_one "Linux" "$SCRIPT_DIR/dist/${OUT_PREFIX}-linux" "$SCRIPT_DIR/dist/${OUT_PREFIX}-linux/${OUT_PREFIX}.x86_64"
    chmod +x "$SCRIPT_DIR/dist/${OUT_PREFIX}-linux/${OUT_PREFIX}.x86_64"
    export_one "Windows Desktop" "$SCRIPT_DIR/dist/${OUT_PREFIX}-windows" "$SCRIPT_DIR/dist/${OUT_PREFIX}-windows/${OUT_PREFIX}.exe"
    ;;
  *)
    echo "Usage: ./export.sh [linux | windows | all] [optional_game_slug]"
    exit 1
    ;;
esac
