#!/usr/bin/env bash
# Screen-shader switcher (HyDE shaders, ported).
# Usage: shader.sh <name|next|prev|off|list|current>
# State: ~/.config/hypr/.shader-state  (line1=name, line2=damage_tracking
#        applied for this shader or empty, line3=damage to restore or empty)
# Applies via decoration.screen_shader; shaders with a HyDE
# HYPRLAND_HOOK damage_tracking line (oled-saver) get damage_tracking=0
# while active (animated shader; higher GPU use) and the previous
# value is restored afterwards.
set -u
QUIET=""
if [[ "${1:-}" == "--quiet" ]]; then QUIET=1; shift; fi
# DMS HyDE FX plugin notification toggle (flag file mirrors the setting)
[[ -f "$HOME/.config/hypr/.notifications-disabled" ]] && QUIET=1
HYPR_DIR="$HOME/.config/hypr"
STATE="$HYPR_DIR/.shader-state"
FRAG_DIR="$HYPR_DIR/shaders"
FEATURE_OFF_FILE="$HYPR_DIR/.shaders-disabled"   # presence = shaders feature disabled (DMS plugin toggle)

list_shaders() {
    printf 'disable\n'
    for f in "$FRAG_DIR"/*.frag; do
        [[ -e "$f" ]] || continue
        b="$(basename "$f" .frag)"
        [[ "$b" == "disable" ]] || printf '%s\n' "$b"
    done | sort
}

current_name() {
    local n=""
    [[ -f "$STATE" ]] && n="$(head -n1 "$STATE")"
    printf '%s' "${n:-disable}"
}

state_line() { [[ -f "$STATE" ]] && sed -n "${1}p" "$STATE" || true; }

current_damage() {
    hyprctl getoption debug:damage_tracking 2>/dev/null | awk 'NR==1{print $2}'
}

apply_eval() {
    local reply
    reply="$(hyprctl eval "$1" 2>&1)"
    [[ "$reply" == ok* ]]
}

apply_shader() {
    local name="$1"
    local prev_damage_saved prev_name
    prev_name="$(current_name)"
    prev_damage_saved="$(state_line 3)"   # damage to restore when leaving a hook shader
    local compiled="" hook=0 dmg_apply="" dmg_restore_saved=""

    if [[ "$name" != "disable" ]]; then
        if [[ ! -f "$FRAG_DIR/$name.frag" ]]; then
            notify-send -a "Shader" "Unknown shader: $name" 2>/dev/null
            echo "unknown shader: $name" >&2; return 1
        fi
        compiled="$(lua "$HYPR_DIR/shader-compile.lua" "$name")" || {
            notify-send -a "Shader" "Shader '$name' failed to compile (see journal)" 2>/dev/null
            echo "compile failed: $name" >&2; return 1
        }
        if grep -q "HYPRLAND_HOOK.*damage_tracking" "$FRAG_DIR/$name.frag"; then
            hook=1
            dmg_apply=0
            if [[ -n "$prev_damage_saved" ]]; then
                dmg_restore_saved="$prev_damage_saved"  # already on a hook shader; keep original
            else
                dmg_restore_saved="$(current_damage)"
            fi
        fi
    fi

    # Leaving a hook shader (or going to disable): restore saved damage.
    if [[ "$hook" -eq 0 && -n "$prev_damage_saved" ]]; then
        dmg_apply="$prev_damage_saved"
    fi

    if [[ -n "$dmg_apply" ]]; then
        apply_eval "hl.config({ debug = { damage_tracking = $dmg_apply } })" || {
            notify-send -a "Shader" "Failed to set damage_tracking" 2>/dev/null; return 1; }
    fi
    if ! apply_eval "hl.config({ decoration = { screen_shader = '$compiled' } })"; then
        notify-send -a "Shader" "Hyprland rejected shader: $name" 2>/dev/null
        echo "hyprland rejected shader: $name" >&2; return 1
    fi

    printf '%s\n%s\n%s\n' "$name" "$dmg_apply" "$dmg_restore_saved" > "$STATE"
    [[ -z "$QUIET" ]] && notify-send -a "Shader" "Screen shader: $name" 2>/dev/null
    return 0
}

cycle() {
    local dir="$1" cur; cur="$(current_name)"
    local names=() n idx=-1
    while IFS= read -r n; do names+=("$n"); done < <(list_shaders)
    for i in "${!names[@]}"; do [[ "${names[$i]}" == "$cur" ]] && idx=$i; done
    local next_idx
    if [[ "$dir" == "next" ]]; then
        next_idx=$(( (idx + 1) % ${#names[@]} ))
    else
        next_idx=$(( (idx - 1 + ${#names[@]}) % ${#names[@]} ))
    fi
    apply_shader "${names[$next_idx]}"
}

feature_disabled() {
    if [[ -f "$FEATURE_OFF_FILE" ]]; then
        [[ -z "$QUIET" ]] && notify-send -a "Shader" "Shaders feature is disabled (DMS HyDE FX settings)" 2>/dev/null
        return 0
    fi
    return 1
}

case "${1:-current}" in
    list) list_shaders ;;
    current) current_name; echo ;;
    enable-feature) rm -f "$FEATURE_OFF_FILE" ;;
    disable-feature)
        touch "$FEATURE_OFF_FILE"
        apply_shader disable
        ;;
    off) apply_shader disable ;;
    next) feature_disabled || cycle next ;;
    prev) feature_disabled || cycle prev ;;
    *) feature_disabled || apply_shader "$1" ;;
esac
