#!/usr/bin/env bash
# Enable ONLY the generic CachyOS repository ([cachyos]) on an Arch-based system.
# It does not enable cachyos-v3 / cachyos-v4 and does not downgrade pacman.

set -euo pipefail

KEY=F3B607488DB35A47
KEYRING_URL=https://mirror.cachyos.org/repo/x86_64/cachyos/cachyos-keyring-20240331-1-any.pkg.tar.zst
MIRRORLIST_URL=https://mirror.cachyos.org/repo/x86_64/cachyos/cachyos-mirrorlist-27-1-any.pkg.tar.zst
PACMAN_CONF=/etc/pacman.conf

if [[ "$(id -u)" -ne 0 ]]; then
  exec sudo bash "$0" "$@"
fi

pacman-key --recv-keys "$KEY" --keyserver keyserver.ubuntu.com
pacman-key --lsign-key "$KEY"

# Only the base keyring + mirrorlist. The old pacman-6.1.0-7 package from the
# original guide is intentionally omitted (it would downgrade modern pacman).
pacman -U --needed --noconfirm "$KEYRING_URL" "$MIRRORLIST_URL"

if grep -q '^[[:space:]]*\[cachyos\]' "$PACMAN_CONF"; then
  printf '[cachyos] is already configured in %s; leaving it unchanged.\n' "$PACMAN_CONF"
else
  backup="${PACMAN_CONF}.bak-cachyos-$(date +%Y%m%d%H%M%S)"
  cp -a "$PACMAN_CONF" "$backup"
  printf 'Backup created: %s\n' "$backup"
  printf '\n[cachyos]\nInclude = /etc/pacman.d/cachyos-mirrorlist\n' >> "$PACMAN_CONF"
  printf 'Added [cachyos] to %s\n' "$PACMAN_CONF"
fi

pacman -Sy
printf 'Done. Base CachyOS repo enabled; no x86-64-v3/v4 repos configured.\n'
