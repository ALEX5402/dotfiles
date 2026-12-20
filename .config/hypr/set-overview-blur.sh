#!/usr/bin/env bash
# Set ScrollOverview blur in user.lua + apply live. Used by the DMS
# HyDE FX plugin (overviewBlur toggle). Usage: set-overview-blur.sh true|false
set -uo pipefail
val="${1:-false}"
case "$val" in true|false) ;; *) echo "usage: $0 true|false" >&2; exit 1 ;; esac
file="$HOME/.config/hypr/user.lua"
# Only the plugin config line (indented `blur = ...`); no_blur is untouched.
sed -i -E "s/^([[:space:]]*)blur = (true|false),/\1blur = $val,/" "$file"
hyprctl eval "hl.config({ plugin = { scrolloverview = { blur = $val } } })" >/dev/null 2>&1 || true
