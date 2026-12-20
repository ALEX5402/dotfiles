#!/usr/bin/env bash
# Screen zoom via Hyprland's native magnifier (cursor.zoom_factor).
# Replaces the niri-zoom daemon used under Niri (zoomctl-wrap.sh):
# Hyprland has no per-region zoom daemon, zoom_factor magnifies around
# the cursor globally. Steps of 0.25x, clamped to [1.0, 6.0].
# Usage: zoom-hypr.sh <in|out|reset>
set -u
cmd="${1:-in}"

cur="$(hyprctl getoption cursor:zoom_factor 2>/dev/null | awk 'NR==1 {print $2}')"
[[ "$cur" =~ ^[0-9.]+$ ]] || cur="1.0"

case "$cmd" in
    in)  new="$(awk -v c="$cur" 'BEGIN{v=c+0.25; if(v>6)v=6; printf "%.2f", v}')" ;;
    out) new="$(awk -v c="$cur" 'BEGIN{v=c-0.25; if(v<1)v=1; printf "%.2f", v}')" ;;
    reset) new="1.0" ;;
    *) echo "usage: $0 <in|out|reset>" >&2; exit 1 ;;
esac

hyprctl eval "hl.config({ cursor = { zoom_factor = $new } })" >/dev/null 2>&1
