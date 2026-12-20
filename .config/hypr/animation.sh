#!/usr/bin/env bash
# HyDE animation-preset switcher (portable presets in ~/.config/hypr/animations/).
# Usage: animation.sh <name|next|prev|list|current>
# State: ~/.config/hypr/.animation-state (preset name, applied on load by user.lua)
set -u
QUIET=""
if [[ "${1:-}" == "--quiet" ]]; then QUIET=1; shift; fi
# DMS HyDE FX plugin notification toggle (flag file mirrors the setting)
[[ -f "$HOME/.config/hypr/.notifications-disabled" ]] && QUIET=1
HYPR_DIR="$HOME/.config/hypr"
STATE="$HYPR_DIR/.animation-state"
ANIM_DIR="$HYPR_DIR/animations"
FEATURE_OFF_FILE="$HYPR_DIR/.animations-disabled"   # presence = HyDE presets disabled (DMS animations in control)

list_presets() {
    local f
    for f in "$ANIM_DIR"/*.lua; do
        [[ -e "$f" ]] || continue
        basename "$f" .lua
    done | sort
}

current_name() {
    local n=""
    [[ -f "$STATE" ]] && n="$(head -n1 "$STATE")"
    printf '%s' "${n:-01-default}"
}

apply_preset() {
    local name="$1"
    if [[ ! -f "$ANIM_DIR/$name.lua" ]]; then
        notify-send -a "Animation" "Unknown preset: $name" 2>/dev/null
        echo "unknown preset: $name" >&2; return 1
    fi
    local reply
    local slidevert=""
    if [[ "$name" != "00-disable" ]]; then
        # Keep Niri-style vertical workspace switching on top of any preset
        # (mirrors the slidevert block in user.lua, which runs on reload).
        slidevert="; for _, leaf in ipairs({'workspaces','workspacesIn','workspacesOut','specialWorkspace','specialWorkspaceIn','specialWorkspaceOut'}) do hl.animation({ leaf = leaf, enabled = true, speed = 6, bezier = 'user_ws_vert', style = 'slidevert' }) end"
    fi
    reply="$(hyprctl eval "dofile(os.getenv('HOME')..'/.config/hypr/animations/$name.lua')$slidevert" 2>&1)"
    if [[ "$reply" != ok* ]]; then
        notify-send -a "Animation" "Preset '$name' failed: $reply" 2>/dev/null
        echo "apply failed: $reply" >&2; return 1
    fi
    printf '%s\n' "$name" > "$STATE"
    [[ -z "$QUIET" ]] && notify-send -a "Animation" "Animation preset: $name" 2>/dev/null
    return 0
}

cycle() {
    local dir="$1" cur; cur="$(current_name)"
    local names=() n idx=-1
    while IFS= read -r n; do names+=("$n"); done < <(list_presets)
    for i in "${!names[@]}"; do [[ "${names[$i]}" == "$cur" ]] && idx=$i; done
    local next_idx
    if [[ "$dir" == "next" ]]; then
        next_idx=$(( (idx + 1) % ${#names[@]} ))
    else
        next_idx=$(( (idx - 1 + ${#names[@]}) % ${#names[@]} ))
    fi
    apply_preset "${names[$next_idx]}"
}

feature_disabled() {
    if [[ -f "$FEATURE_OFF_FILE" ]]; then
        [[ -z "$QUIET" ]] && notify-send -a "Animation" "HyDE presets disabled (DMS HyDE FX settings)" 2>/dev/null
        return 0
    fi
    return 1
}

case "${1:-current}" in
    list) list_presets ;;
    current) current_name; echo ;;
    enable-feature)
        rm -f "$FEATURE_OFF_FILE"
        apply_preset "$(current_name)"
        ;;
    disable-feature)
        touch "$FEATURE_OFF_FILE"
        # Hand control back to DMS: re-apply its generated animation set.
        # .animation-state is left untouched so re-enabling restores the preset.
        reply="$(hyprctl eval "dofile(os.getenv('HOME')..'/.config/hypr/animations/01-default.lua'); for _, leaf in ipairs({'workspaces','workspacesIn','workspacesOut','specialWorkspace','specialWorkspaceIn','specialWorkspaceOut'}) do hl.animation({ leaf = leaf, enabled = true, speed = 6, bezier = 'user_ws_vert', style = 'slidevert' }) end" 2>&1)"
        [[ "$reply" == ok* ]] || { echo "apply DMS animations failed: $reply" >&2; exit 1; }
        [[ -z "$QUIET" ]] && notify-send -a "Animation" "HyDE presets off - DMS animations in control" 2>/dev/null
        ;;
    next) feature_disabled || cycle next ;;
    prev) feature_disabled || cycle prev ;;
    *) feature_disabled || apply_preset "$1" ;;
esac
