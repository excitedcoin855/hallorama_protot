#!/usr/bin/env bash
set -euo pipefail

# Hallorama Protot — Standalone Executable Exporter
# Produces a clickable binary with embedded PCK + editable sidecar JSON/asset folders.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${1:-linux}"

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

copy_sidecar() {
  local out_dir="$1"
  mkdir -p "$out_dir"
  for d in state bridge cutscenes dialogues assets; do
    rm -rf "$out_dir/$d"
    cp -r "$SCRIPT_DIR/$d" "$out_dir/$d"
  done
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
  echo "=== Building $preset -> $out_file ==="
  "$BIN" --headless --path "$SCRIPT_DIR" --import >/dev/null 2>&1 || true
  "$BIN" --headless --path "$SCRIPT_DIR" --export-release "$preset" "$out_file"
  copy_sidecar "$out_dir"
  echo "DONE: $out_file (with editable state/, bridge/, cutscenes/, assets/ alongside it)"
}

case "$TARGET" in
  linux)
    export_one "Linux" "$SCRIPT_DIR/dist/linux" "$SCRIPT_DIR/dist/linux/hallorama_protot.x86_64"
    chmod +x "$SCRIPT_DIR/dist/linux/hallorama_protot.x86_64"
    ;;
  windows|win|exe)
    export_one "Windows Desktop" "$SCRIPT_DIR/dist/windows" "$SCRIPT_DIR/dist/windows/hallorama_protot.exe"
    ;;
  all)
    export_one "Linux" "$SCRIPT_DIR/dist/linux" "$SCRIPT_DIR/dist/linux/hallorama_protot.x86_64"
    chmod +x "$SCRIPT_DIR/dist/linux/hallorama_protot.x86_64"
    export_one "Windows Desktop" "$SCRIPT_DIR/dist/windows" "$SCRIPT_DIR/dist/windows/hallorama_protot.exe"
    ;;
  *)
    echo "Usage: ./export.sh [linux | windows | all]"
    exit 1
    ;;
esac
