#!/usr/bin/env bash
set -euo pipefail

PREFIX="${PREFIX:-$HOME/.local}"
BINDIR="$PREFIX/bin"
SYSTEMD_USER_DIR="${SYSTEMD_USER_DIR:-$HOME/.config/systemd/user}"
DATA_DIR="${FUSEFS_DATA:-$HOME/.local/share/fusefs}"
MOUNT_DIR="${FUSEFS_MOUNT:-$HOME/FuseFS}"
XDG_DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
DESKTOP_DIR="${FUSEFS_DESKTOP_DIR:-$HOME/Desktop}"

EXPORT_DIR=""
USE_DPKG=0

while [ $# -gt 0 ]; do
    case "$1" in
        --export)
            EXPORT_DIR="${2:-}"
            shift 2
            ;;
        --deb)
            USE_DPKG=1
            shift
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 1
            ;;
    esac
done

# 1. Stop and disable systemd user service
if [ "${FUSEFS_SKIP_SYSTEMCTL:-0}" != "1" ] && command -v systemctl >/dev/null 2>&1; then
    if systemctl --user show-environment >/dev/null 2>&1; then
        systemctl --user disable --now fusefsd.service 2>/dev/null || true
    fi
fi

# 2. Unmount FUSE mount cleanly
FUSERMOUNT_BIN="$(command -v fusermount3 || echo /usr/bin/fusermount3)"
if mountpoint -q "$MOUNT_DIR" 2>/dev/null || ! stat "$MOUNT_DIR" >/dev/null 2>&1; then
    "$FUSERMOUNT_BIN" -u "$MOUNT_DIR" 2>/dev/null || "$FUSERMOUNT_BIN" -u -z "$MOUNT_DIR" 2>/dev/null || true
fi

# 2b. Restore any symlinked Protected User Folders (standard or custom) back to normal directories
MOUNT_CLEAN="${MOUNT_DIR%/}"
if [ -d "$HOME" ]; then
    while IFS= read -r -d '' link_path; do
        target_path="$(readlink "$link_path" || true)"
        target_clean="${target_path%/}"
        case "$target_clean" in
            "$MOUNT_CLEAN"/*)
                rel_sub="${target_clean#"$MOUNT_CLEAN"/}"
                backing_sub="$DATA_DIR/files/$rel_sub"
                rm -f "$link_path"
                mkdir -p "$link_path"
                if [ -d "$backing_sub" ]; then
                    cp -a "$backing_sub/." "$link_path/" 2>/dev/null || true
                fi
                echo "Restored protected folder: $link_path"
                ;;
        esac
    done < <(find "$HOME" -maxdepth 3 \
        \( -path "$HOME/.local" -o -path "$HOME/.cache" -o -path "$HOME/.config" -o -path "$MOUNT_CLEAN" \) -prune -o \
        -type l -print0 2>/dev/null)
fi

# 3. Restore previous default file manager if saved in meta.db
DB_PATH="$DATA_DIR/meta.db"
if [ -f "$DB_PATH" ] && command -v python3 >/dev/null 2>&1; then
    read -r PREV_XDG PREV_XFCE <<<"$(python3 - <<PY
import sqlite3
conn = sqlite3.connect("$DB_PATH")
cur = conn.cursor()
def get(k):
    row = cur.execute("SELECT value FROM settings WHERE key=?", (k,)).fetchone()
    return row[0] if row else ""
print(get("prev_inode_directory_handler"), get("prev_xfce_file_manager"))
conn.close()
PY
)"
    if [ -n "${PREV_XDG:-}" ] && command -v xdg-mime >/dev/null 2>&1; then
        xdg-mime default "$PREV_XDG" inode/directory 2>/dev/null || true
    fi
    HELPERS_RC="$XDG_CONFIG_DIR/xfce4/helpers.rc"
    if [ -f "$HELPERS_RC" ]; then
        if [ -n "${PREV_XFCE:-}" ]; then
            sed -i "s|^FileManager=fusefs-explorer$|FileManager=$PREV_XFCE|" "$HELPERS_RC" 2>/dev/null || true
        else
            sed -i "/^FileManager=fusefs-explorer$/d" "$HELPERS_RC" 2>/dev/null || true
        fi
    fi
fi

# 4. Optional export of protected files to a normal folder
if [ -n "$EXPORT_DIR" ] && [ -d "$DATA_DIR/files" ]; then
    mkdir -p "$EXPORT_DIR"
    cp -a "$DATA_DIR/files/." "$EXPORT_DIR/"
    echo "Exported files to: $EXPORT_DIR"
fi

# 5. Remove installed program files and desktop shortcuts (keep DATA_DIR and MOUNT_DIR intact)
IS_DEB_INSTALLED=0
if [ "${FUSEFS_SKIP_SYSTEMCTL:-0}" != "1" ] && command -v dpkg-query >/dev/null 2>&1; then
    if dpkg-query -W -f='${Status}' fusefs 2>/dev/null | grep -q "install ok installed"; then
        IS_DEB_INSTALLED=1
    fi
fi

if [ "$USE_DPKG" -eq 1 ] || [ "$IS_DEB_INSTALLED" -eq 1 ]; then
    sudo dpkg -r fusefs
else
    rm -f "$BINDIR/fusefsd" "$BINDIR/fusefsctl" "$BINDIR/fusefs-explorer" "$BINDIR/fusevault"
fi

rm -f "$SYSTEMD_USER_DIR/fusefsd.service"
rm -f "$XDG_DATA_DIR/applications/fusefs-explorer.desktop"
rm -f "$XDG_DATA_DIR/xfce4/helpers/fusefs-explorer.desktop"
rm -f "$XDG_DATA_DIR/icons/hicolor/scalable/apps/fusevault.svg"
rm -f "$XDG_DATA_DIR/icons/hicolor/128x128/apps/fusevault.png"
rm -f "$DESKTOP_DIR/FuseFS Explorer.desktop" "$DESKTOP_DIR/FuseVault.desktop"
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$XDG_DATA_DIR/applications" 2>/dev/null || true
fi

if [ "${FUSEFS_SKIP_SYSTEMCTL:-0}" != "1" ] && command -v systemctl >/dev/null 2>&1; then
    if systemctl --user show-environment >/dev/null 2>&1; then
        systemctl --user daemon-reload 2>/dev/null || true
    fi
fi

echo "FuseFS uninstalled. Your data directory was preserved at: $DATA_DIR"
