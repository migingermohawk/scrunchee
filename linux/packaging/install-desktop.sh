#!/usr/bin/env bash
# Registers (or removes) Scrunchee in the current user's desktop launcher and
# ~/.local/bin without needing root (BACKLOG-AB32).
#
# Usage:
#   ./install-desktop.sh              # register launcher entry for this folder
#   ./install-desktop.sh --uninstall  # remove the user-local launcher entry
set -euo pipefail

SCRIPT_PATH="$(readlink -f "$0")"
INSTALL_DIR="$(dirname "$SCRIPT_PATH")"

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN_HOME="$HOME/.local/bin"
APPS_DIR="$DATA_HOME/applications"
ICON_DIR="$DATA_HOME/icons/hicolor/512x512/apps"
DESKTOP_FILE="$APPS_DIR/com.migingermohawk.scrunchee.desktop"
ICON_FILE="$ICON_DIR/scrunchee.png"
BIN_LINK="$BIN_HOME/scrunchee"

if [[ "${1:-}" == "--uninstall" ]]; then
  rm -f "$DESKTOP_FILE" "$ICON_FILE"
  if [[ -L "$BIN_LINK" && "$(readlink -f "$BIN_LINK" 2>/dev/null || true)" == "$INSTALL_DIR/scrunchee.sh" ]]; then
    rm -f "$BIN_LINK"
  fi
  command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS_DIR" 2>/dev/null || true
  echo "Removed Scrunchee desktop launcher from $DATA_HOME"
  exit 0
fi

mkdir -p "$APPS_DIR" "$ICON_DIR" "$BIN_HOME"

if [[ -f "$INSTALL_DIR/scrunchee.png" ]]; then
  cp -f "$INSTALL_DIR/scrunchee.png" "$ICON_FILE"
fi

ESCAPED_EXEC="${INSTALL_DIR//\"/\\\"}/scrunchee.sh"
ICON_VALUE="scrunchee"
[[ -f "$ICON_FILE" ]] && ICON_VALUE="$ICON_FILE"

cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Type=Application
Name=Scrunchee
Comment=A Jellyfin client for desktop, TV and mobile
Exec="$ESCAPED_EXEC" %U
Icon=$ICON_VALUE
Terminal=false
Categories=AudioVideo;Video;Player;
Keywords=jellyfin;plex;media;streaming;video;
StartupWMClass=scrunchee
EOF
chmod 0644 "$DESKTOP_FILE"

ln -sfn "$INSTALL_DIR/scrunchee.sh" "$BIN_LINK"
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS_DIR" 2>/dev/null || true
echo "Installed Scrunchee launcher for $INSTALL_DIR (no root used)."
