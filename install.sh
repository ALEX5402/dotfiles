#!/usr/bin/env bash
# Install these dotfiles into $HOME/.config (backs up overwritten dirs first).
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP="$HOME/.config/dotfiles-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP" "$HOME/.config"

for src in "$REPO"/.config/*/; do
    name="$(basename "$src")"
    dest="$HOME/.config/$name"
    if [ -e "$dest" ]; then
        cp -a "$dest" "$BACKUP/$name"
        echo "backup: $dest -> $BACKUP/$name"
    fi
    mkdir -p "$dest"
    cp -a "$src"/. "$dest"/
    echo "installed: $name"
done

# Top-level files in .config (kdeglobals, mimeapps.list, *rc, user-dirs.*)
mkdir -p "$BACKUP/files"
for f in "$REPO"/.config/*; do
    [ -f "$f" ] || continue
    dest="$HOME/.config/$(basename "$f")"
    [ -e "$dest" ] && cp -a "$dest" "$BACKUP/files/"
    cp -a "$f" "$dest"
    echo "installed: .config/$(basename "$f")"
done

if [ -d "$REPO/fonts" ]; then
    mkdir -p "$HOME/.local/share/fonts"
    cp -a "$REPO/fonts"/. "$HOME/.local/share/fonts/" 2>/dev/null || true
    echo "installed: fonts"
fi

for sub in applications color-schemes themes; do
    if [ -d "$REPO/.local/share/$sub" ]; then
        mkdir -p "$HOME/.local/share/$sub"
        cp -a "$REPO/.local/share/$sub"/. "$HOME/.local/share/$sub"/ 2>/dev/null || true
        echo "installed: .local/share/$sub"
    fi
done

if [ -f "$REPO/.local/share/user-places.xbel" ]; then
    cp -a "$REPO/.local/share/user-places.xbel" "$HOME/.local/share/user-places.xbel"
    echo "installed: user-places.xbel"
fi

if [ -f "$REPO/.gtkrc-2.0" ]; then
    [ -e "$HOME/.gtkrc-2.0" ] && cp -a "$HOME/.gtkrc-2.0" "$BACKUP/gtkrc-2.0"
    cp -a "$REPO/.gtkrc-2.0" "$HOME/.gtkrc-2.0"
    echo "installed: .gtkrc-2.0"
fi

# Restore real $HOME paths (collector stored them as __HOME__ token)
for d in "$HOME"/.config/hypr "$HOME"/.config/dms "$HOME"/.config/fish \
         "$HOME"/.config/kitty "$HOME"/.config/matugen "$HOME"/.config/qt6ct \
         "$HOME"/.config/qt5ct "$HOME"/.config/tuigreet "$HOME"/.config/cava \
         "$HOME"/.config/environment.d "$HOME"/.local/share/applications \
         "$HOME"/.local/share/color-schemes "$HOME"/.local/share/themes \
         "$HOME"/.local/share/user-places.xbel "$HOME"/.gtkrc-2.0; do
    [ -e "$d" ] || continue
    grep -rlI '__HOME__' "$d" 2>/dev/null | while IFS= read -r f; do
        sed -i "s|__HOME__|$HOME|g" "$f"
    done
done

cat <<EOF
Done. Next steps:
  1. Install dependencies:  sudo pacman -S --needed - < dependencies/pacman-explicit.txt
     (foreign/AUR packages: AUR section in dependency.txt; DMS itself: see PLUGINS.md)
  2. Build ScrollOverview:  ./scripts/build-scrolloverview.sh
  3. Restore DMS plugins:   dms plugins restore
  4. DMS greeter (graphical login screen):
       paru -S dux-greeter-bin   (or install the release binary to /usr/local/bin)
       dms-greeter enable --compositor hyprland -y
       dms-greeter sync -y
  5. Restart DMS / re-login (Hyprland session).
Backups of overwritten configs are in: $BACKUP
EOF
