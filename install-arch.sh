#!/usr/bin/env bash
# Ordered fresh-Arch installation for these dotfiles, one step at a time.
# Run as your normal user (sudo/polkit prompts appear where needed):
#   ./install-arch.sh
# Requires: an Arch/EndeavourOS base install with either the
# endeavouros and chaotic-aur repos enabled (see README) for some
# packages (brave-origin-bin, ayugram-desktop-git, dux-shell, ...).
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO"

step() { printf '\n===== STEP %s: %s =====\n' "$1" "$2"; }
step 0 "Preflight"
command -v pacman >/dev/null || { echo "not an Arch-based system"; exit 1; }
for repo in endeavouros chaotic-aur; do
    grep -q "^\[$repo\]" /etc/pacman.conf || \
        echo "WARN: repo [$repo] not enabled in /etc/pacman.conf - some packages need it (see README)"
done

step 1 "System update"
sudo pacman -Syu

step 2 "Packages, in order (dependency.txt sections)"
for sec in $(grep '^# === ' dependency.txt | awk '{print $3}'); do
    [ "$sec" = "AUR" ] && continue
    step 2.x "Installing section $sec"
    awk -v s="$sec" '/^# === /{cur=$3} cur==s && NF && $0 !~ /^#/' dependency.txt \
        | sudo pacman -S --needed - || \
        echo "WARN: section $sec had failures (missing repo? see README) - continuing"
done

step 3 "Fonts"
fc-cache -f || true

step 4 "AUR / foreign packages"
AUR_PKGS=$(awk '/^# === AUR/{f=1;next} /^# ===/{f=0} f && NF && $0 !~ /^#/' dependency.txt)
if command -v paru >/dev/null; then
    [ -n "$AUR_PKGS" ] && paru -S --needed $AUR_PKGS || \
        echo "WARN: foreign package install had failures - continuing"
else
    echo "paru not found; install manually:"
    echo "$AUR_PKGS"
fi

step 5 "Copy configs into ~/.config"
./install.sh

step 6 "Build ScrollOverview plugin"
./scripts/build-scrolloverview.sh

step 7 "DMS plugins (from lockfile)"
dms plugins restore || echo "WARN: dms plugins restore failed (DMS installed? logged in?)"

step 8 "Services"
sudo systemctl enable greetd || true
systemctl --user enable --now font-icon-sync.service || true

step 9 "DMS greeter (graphical login screen, optional but recommended)"
if command -v dms-greeter >/dev/null; then
    dms-greeter enable --compositor hyprland -y || \
        echo "WARN: enable failed - configure manually, see README"
    dms-greeter sync -y || echo "WARN: sync failed - re-run after next login"
else
    echo "dms-greeter not installed. Either:"
    echo "  paru -S dux-greeter-bin"
    echo "or grab the release binary from github.com/duxlabs-dev/dux-greeter,"
    echo "install it to /usr/local/bin, then run: dms-greeter enable --compositor hyprland -y && dms-greeter sync -y"
fi

step 10 "Root-app theming links (sudo/pkexec apps share your Qt/GTK config)"
sudo mkdir -p /root/.config /root/.local/share
for d in qt6ct qt5ct gtk-3.0 gtk-4.0 fontconfig; do
    sudo ln -sfn "$HOME/.config/$d" "/root/.config/$d"
done
sudo ln -sfn "$HOME/.config/kdeglobals" /root/.config/kdeglobals
sudo ln -sfn "$HOME/.local/share/color-schemes" /root/.local/share/color-schemes
sudo ln -sfn "$HOME/.local/share/icons" /root/.local/share/icons

printf '\nDone. Reboot to activate everything (greeter, session, services).\n'
