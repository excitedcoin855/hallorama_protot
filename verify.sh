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
  echo "ANDON STOP: Godot 4 binary not found. Set GODOT_BIN=/path/to/godot"
  exit 1
fi

ERR_PATTERN="SCRIPT ERROR|Parse Error|Shader compilation failed|Failed to load script|^ERROR:"

echo "=== [0/4] Godot Binary ==="
"$BIN" --headless --version

echo "=== [1/4] JSON Schema Validation (jq) ==="
shopt -s nullglob
JSON_COUNT=0
for f in state/*.json state/regions/*.json state/workspaces/*.json state/snapshots/*.json bridge/*.json cutscenes/*.json dialogues/*.json; do
  jq empty "$f" || { echo "ANDON STOP: Invalid JSON in $f"; exit 1; }
  JSON_COUNT=$((JSON_COUNT + 1))
done
echo "JSON OK ($JSON_COUNT files)"

echo "=== [2/4] Headless Resource Import & Script Parse ==="
"$BIN" --headless --path . --import > /tmp/godot_import.log 2>&1 || true
"$BIN" --headless --quit --path . > /tmp/godot_parse.log 2>&1 || true

if grep -nEi "$ERR_PATTERN" /tmp/godot_import.log; then
  echo "ANDON STOP: Import or shader compilation error detected."
  cat /tmp/godot_import.log
  exit 1
fi

if grep -nEi "$ERR_PATTERN" /tmp/godot_parse.log; then
  echo "ANDON STOP: Parse or shader compilation error detected."
  cat /tmp/godot_parse.log
  exit 1
fi
echo "Parse & Shaders OK"

echo "=== [3/4] 120-Frame Headless Runtime Smoke Test ==="
if [ -f "scenes/main.tscn" ]; then
  "$BIN" --headless --path . --quit-after 120 res://scenes/main.tscn > /tmp/godot_run.log 2>&1 || true
  if grep -nEi "$ERR_PATTERN" /tmp/godot_run.log; then
    echo "ANDON STOP: Runtime error during scene boot."
    cat /tmp/godot_run.log
    exit 1
  fi
fi
echo "Scene Boot OK"

echo "=== [4/4] Automated Integration Smoke Suite ==="
if [ -f "tests/smoke_runner.tscn" ]; then
  set +e
  timeout 30 "$BIN" --headless --path . res://tests/smoke_runner.tscn > /tmp/godot_smoke.log 2>&1
  SMOKE_RC=$?
  set -e
  cat /tmp/godot_smoke.log
  if [ "$SMOKE_RC" -ne 0 ] || grep -nEi "$ERR_PATTERN|SMOKE_FAIL" /tmp/godot_smoke.log; then
    echo "ANDON STOP: Integration smoke tests failed (rc=$SMOKE_RC)."
    exit 1
  fi
else
  echo "No tests/smoke_runner.tscn yet (skipping)"
fi

echo "GREEN LIGHT: All checks passed."
