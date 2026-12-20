#!/usr/bin/env bash
# Screenshot with markup (Satty) or text extraction (Tesseract OCR).
# Ported from ~/.config/niri/screenshot-tools.sh for Hyprland.
# grim+slurp are wlr-screencopy based and work unchanged on Hyprland;
# only the "full" scope changed: capture the focused output only
# (plain `grim` on Hyprland stitches every monitor together).
#
# Usage: screenshot-tools.sh <markup|ocr|ocr-file> [region|full]
# Deps: grim slurp satty wl-clipboard tesseract tesseract-data-eng

set -u

# Close fd 200 for every child (200>&-): wl-copy daemonizes to serve
# the clipboard and would otherwise inherit the lock forever.
exec 200>"${XDG_RUNTIME_DIR:-/tmp}/screenshot-tools.lock"
if ! flock -n 200; then
    notify-send -a "Screenshot" "Screenshot already running" "Close the current Satty editor or selection first" 200>&- 2>/dev/null
    exit 0
fi
mode="${1:-markup}"
scope="${2:-region}"
save_dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
mkdir -p "$save_dir"
stamp="$(date '+%Y-%m-%d_%H-%M-%S')"
save_file="$save_dir/Screenshot_$stamp.png"
tmp="$(mktemp --suffix=.png)"
trap 'rm -f "$tmp"' EXIT

missing=()
for cmd in grim slurp tesseract; do
    command -v "$cmd" >/dev/null || missing+=("$cmd")
done
case "$mode" in
    markup) command -v satty >/dev/null || missing+=("satty") ;;
    ocr|ocr-file) command -v wl-copy >/dev/null || missing+=("wl-copy") ;;
    *) echo "unknown mode: $mode" >&2; exit 1 ;;
esac
if ((${#missing[@]})); then
    notify-send -a "Screenshot" "Missing: ${missing[*]}" \
        "Install with: sudo pacman -S grim slurp satty wl-clipboard" 2>/dev/null
    echo "screenshot-tools: missing dependencies: ${missing[*]}" >&2
    exit 1
fi

focused_output() {
    hyprctl monitors -j 2>/dev/null | python3 -c '
import json, sys
for m in json.load(sys.stdin):
    if m.get("focused"):
        print(m["name"]); break
'
}

if [[ "$mode" == "ocr-file" ]]; then
    latest="$(ls -t "$save_dir"/*.png 2>/dev/null | head -1)"
    [[ -n "$latest" ]] || { notify-send -a "OCR" "No saved screenshot found" \
        "in $save_dir" 2>/dev/null; exit 1; }
    text="$(tesseract "$latest" stdout --psm 6 200>&- 2>/dev/null)"
    if [[ -n "${text//[[:space:]]/}" ]]; then
        printf '%s' "$text" | wl-copy 200>&-
        notify-send -a "OCR" "Text copied to clipboard" \
            "$(printf '%s' "$text" | head -c 300)"
    else
        notify-send -a "OCR" "No text recognized" "in $latest" 2>/dev/null
    fi
    exit 0
fi

if [[ "$scope" == "full" ]]; then
    out="$(focused_output)"
    if [[ -n "$out" ]]; then grim -o "$out" "$tmp" 200>&- || exit 1
    else grim "$tmp" 200>&- || exit 1; fi
else
    geom="$(slurp 200>&-)" || exit 0 # user cancelled selection
    grim -g "$geom" "$tmp" 200>&- || exit 1
fi

case "$mode" in
    markup)
        GSK_RENDERER="${GSK_RENDERER:-gl}" satty \
            -o "$save_file" -f "$tmp" --copy-command wl-copy 200>&-
        ;;
    ocr)
        text="$(tesseract "$tmp" stdout --psm 6 200>&- 2>/dev/null)"
        if [[ -n "${text//[[:space:]]/}" ]]; then
            printf '%s' "$text" | wl-copy 200>&-
            notify-send -a "OCR" "Text copied to clipboard" \
                "$(printf '%s' "$text" | head -c 300)"
        else
            notify-send -a "OCR" "No text recognized" 2>/dev/null
        fi
        ;;
esac
