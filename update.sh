#!/usr/bin/env bash
set -euo pipefail

# Hallorama Protot — Easy One-Command Updater
# Safely updates the engine from GitHub while leaving your games/ untouched.
# Usage:
#   ./update.sh           # Pull latest, rebuild Godot cache, verify GREEN LIGHT, refresh launcher
#   ./update.sh --check   # Only check whether updates are available (no changes)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

MODE="${1:-update}"

if ! git remote get-url origin >/dev/null 2>&1; then
  echo "ERROR: No 'origin' remote configured." >&2
  exit 1
fi

CUR_VER="$(cat "$SCRIPT_DIR/VERSION" 2>/dev/null | tr -d '[:space:]' || echo "dev")"
CUR_HASH="$(git rev-parse --short HEAD)"
echo "Current version: v${CUR_VER} (${CUR_HASH})"

echo "Checking GitHub for updates..."
git fetch origin main --quiet

LOCAL_SHA="$(git rev-parse HEAD)"
REMOTE_SHA="$(git rev-parse origin/main)"

if [ "$LOCAL_SHA" = "$REMOTE_SHA" ]; then
  echo "Already up to date! (v${CUR_VER} @ ${CUR_HASH})"
  exit 0
fi

BEHIND_COUNT="$(git rev-list --count HEAD..origin/main)"
echo "Found ${BEHIND_COUNT} new commit(s):"
git log --oneline HEAD..origin/main | head -n 10

if [ "$MODE" = "--check" ]; then
  echo "Run ./update.sh to install these updates."
  exit 0
fi

# Stash tracked local edits automatically so update never fails silently
STASHED=false
if ! git diff --quiet || ! git diff --cached --quiet; then
  echo "Stashing local tracked edits before updating..."
  git stash push -u -m "hallorama-auto-stash-$(date +%s)" >/dev/null
  STASHED=true
fi

echo "Pulling latest main..."
git pull --ff-only origin main

if [ "$STASHED" = true ]; then
  echo "Restoring your local tracked edits..."
  if ! git stash pop >/dev/null 2>&1; then
    echo "NOTE: Some local edits conflicted with the update and remain safely saved in 'git stash list'."
  fi
fi

# Rebuild Godot class cache so new scripts/menus load cleanly (never blank screen)
GODOT_CMD=""
if [ -n "${GODOT_BIN:-}" ]; then
  GODOT_CMD="$GODOT_BIN"
elif command -v godot >/dev/null 2>&1; then
  GODOT_CMD="$(command -v godot)"
elif command -v godot4 >/dev/null 2>&1; then
  GODOT_CMD="$(command -v godot4)"
elif [ -x "$HOME/.local/bin/godot" ]; then
  GODOT_CMD="$HOME/.local/bin/godot"
fi

if [ -n "$GODOT_CMD" ]; then
  echo "Refreshing Godot class cache (--import)..."
  "$GODOT_CMD" --headless --path "$SCRIPT_DIR" --import >/dev/null 2>&1 || true
  mkdir -p "$SCRIPT_DIR/.godot"
  git rev-parse HEAD > "$SCRIPT_DIR/.godot/last_import_head" 2>/dev/null || true
fi

# Re-run verification gate if jq is installed
if command -v jq >/dev/null 2>&1 && [ -x "$SCRIPT_DIR/verify.sh" ] && [ -n "$GODOT_CMD" ]; then
  echo "Running health check (./verify.sh)..."
  GODOT_BIN="$GODOT_CMD" "$SCRIPT_DIR/verify.sh" | tail -n 3
fi

# Refresh desktop launcher silently if already installed
APP_FILE="${XDG_DATA_HOME:-$HOME/.local/share}/applications/hallorama-protot.desktop"
if [ -f "$APP_FILE" ] && [ -x "$SCRIPT_DIR/install-desktop.sh" ]; then
  "$SCRIPT_DIR/install-desktop.sh" >/dev/null 2>&1 || true
fi

NEW_VER="$(cat "$SCRIPT_DIR/VERSION" 2>/dev/null | tr -d '[:space:]' || echo "dev")"
NEW_HASH="$(git rev-parse --short HEAD)"
echo "UPDATED: v${CUR_VER} (${CUR_HASH}) -> v${NEW_VER} (${NEW_HASH})"
echo "Launch anytime via the 'Hallorama Protot' app icon or ./run.sh"
