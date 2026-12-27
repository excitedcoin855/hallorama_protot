#!/usr/bin/env bash
set -euo pipefail

# Hallorama Protot — One-Click Desktop & Application Menu Installer (Linux / CachyOS)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
DESKTOP_FILE="$APP_DIR/hallorama-protot.desktop"
UPDATE_FILE="$APP_DIR/hallorama-protot-update.desktop"
DESKTOP_SHORTCUT="$HOME/Desktop/hallorama-protot.desktop"
ICON_PATH="$SCRIPT_DIR/assets/icon.svg"
RUN_PATH="$SCRIPT_DIR/run.sh"

MODE="${1:-install}"

case "$MODE" in
  --uninstall|uninstall)
    rm -f "$DESKTOP_FILE" "$UPDATE_FILE" "$DESKTOP_SHORTCUT"
    if command -v update-desktop-database >/dev/null 2>&1; then
      update-desktop-database "$APP_DIR" >/dev/null 2>&1 || true
    fi
    echo "Removed Hallorama Protot desktop launcher(s)."
    exit 0
    ;;
  --desktop|install|"")
    ;;
  *)
    echo "Usage: ./install-desktop.sh [--desktop | --uninstall]"
    exit 1
    ;;
esac

chmod +x "$RUN_PATH"
if [ -f "$SCRIPT_DIR/update.sh" ]; then
  chmod +x "$SCRIPT_DIR/update.sh"
fi
mkdir -p "$APP_DIR"

cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=Hallorama Protot
Comment=Command-driven 3D sandbox meta-engine (Godot 4)
Exec="$RUN_PATH"
Path=$SCRIPT_DIR
Icon=$ICON_PATH
Terminal=false
Categories=Game;Development;
StartupWMClass=Hallorama Protot
EOF
chmod +x "$DESKTOP_FILE"
echo "Installed application menu launcher: $DESKTOP_FILE"

cat > "$UPDATE_FILE" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=Update Hallorama Protot
Comment=Pull latest updates, refresh Godot cache, and verify Hallorama Protot
Exec="$SCRIPT_DIR/update.sh"
Path=$SCRIPT_DIR
Icon=$ICON_PATH
Terminal=true
Categories=Development;
EOF
chmod +x "$UPDATE_FILE"
echo "Installed updater launcher: $UPDATE_FILE"

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$APP_DIR" >/dev/null 2>&1 || true
fi

if [ "$MODE" = "--desktop" ] && [ -d "$HOME/Desktop" ]; then
  cp "$DESKTOP_FILE" "$DESKTOP_SHORTCUT"
  chmod +x "$DESKTOP_SHORTCUT"
  if command -v gio >/dev/null 2>&1; then
    gio set "$DESKTOP_SHORTCUT" metadata::trusted true >/dev/null 2>&1 || true
  fi
  echo "Created clickable Desktop shortcut: $DESKTOP_SHORTCUT"
fi

echo "You can now click 'Hallorama Protot' or 'Update Hallorama Protot' from your app launcher."
