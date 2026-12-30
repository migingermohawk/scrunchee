#!/usr/bin/env bash
# Wrapper script for Scrunchee. Works for both:
#   - Portable tarball (run from extracted directory)
#   - System packages (/usr/bin/scrunchee -> /opt/scrunchee/)

# Resolve the real path of this script, following symlinks
SCRIPT_PATH="$(readlink -f "$0")"
INSTALL_DIR="$(dirname "$SCRIPT_PATH")"

# If we're in /usr/bin, the actual install is in /opt/scrunchee
if [[ "$INSTALL_DIR" == "/usr/bin" ]]; then
    INSTALL_DIR="/opt/scrunchee"
fi

if [[ "${1:-}" == "--install-desktop" || "${1:-}" == "--uninstall-desktop" ]]; then
    FLAG=""
    [[ "$1" == "--uninstall-desktop" ]] && FLAG="--uninstall"
    exec "$INSTALL_DIR/install-desktop.sh" $FLAG
fi

# For a portable user-folder install, keep the user's app-menu launcher pointed
# at this folder automatically (skip in headless/CI runs or /opt installs).
if [[ "$INSTALL_DIR" != /opt/* && "$INSTALL_DIR" != /usr/* && -z "${SCRUNCHEE_NO_DESKTOP_ENTRY:-}" && ( -n "${DISPLAY:-}" || -n "${WAYLAND_DISPLAY:-}" ) && -x "$INSTALL_DIR/install-desktop.sh" && -n "${HOME:-}" ]]; then
    DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
    DESKTOP_FILE="$DATA_HOME/applications/com.migingermohawk.scrunchee.desktop"
    if [[ ! -f "$DESKTOP_FILE" ]] || ! grep -Fq "$INSTALL_DIR/scrunchee.sh" "$DESKTOP_FILE" 2>/dev/null; then
        "$INSTALL_DIR/install-desktop.sh" >/dev/null 2>&1 || true
    fi
fi

# Prepend bundled libraries to LD_LIBRARY_PATH
if [[ -d "$INSTALL_DIR/lib" ]]; then
    export LD_LIBRARY_PATH="$INSTALL_DIR/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

# gdk-pixbuf loaders
if [[ -f "$INSTALL_DIR/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache" ]]; then
    export GDK_PIXBUF_MODULE_FILE="$INSTALL_DIR/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache"
fi

# GIO modules
if [[ -d "$INSTALL_DIR/lib/gio/modules" ]]; then
    export GIO_MODULE_DIR="$INSTALL_DIR/lib/gio/modules"
fi

# GTK IM modules
if [[ -f "$INSTALL_DIR/lib/gtk-3.0/3.0.0/immodules.cache" ]]; then
    export GTK_IM_MODULE_FILE="$INSTALL_DIR/lib/gtk-3.0/3.0.0/immodules.cache"
fi

# GTK module path (print backends, etc.)
if [[ -d "$INSTALL_DIR/lib/gtk-3.0" ]]; then
    export GTK_PATH="$INSTALL_DIR/lib/gtk-3.0"
fi

# GSettings schemas
if [[ -d "$INSTALL_DIR/share/glib-2.0/schemas" ]]; then
    export GSETTINGS_SCHEMA_DIR="$INSTALL_DIR/share/glib-2.0/schemas"
fi

exec "$INSTALL_DIR/scrunchee" "$@"
