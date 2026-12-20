#!/usr/bin/env bash
# Force-kill the focused window's application (SIGKILL process tree).
# Hyprland port of ~/.config/niri/kill-focused.sh: focused window pid
# comes from `hyprctl activewindow -j` instead of niri IPC.
# Note: apps sharing one pid across windows (browser, terminal tabs)
# will lose all their windows — that is what "force kill the app" means.

kill_tree() {
    local pid="$1" child
    for child in $(pgrep -P "$pid" 2>/dev/null); do
        kill_tree "$child"
    done
    kill -9 "$pid" 2>/dev/null
}

main() {
    local info pid app
    info="$(hyprctl activewindow -j 2>/dev/null)" || return 1
    pid="$(printf '%s' "$info" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("pid") or "")' 2>/dev/null)"
    app="$(printf '%s' "$info" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("class") or "window")' 2>/dev/null)"
    [[ -n "$pid" && "$pid" != "1" && "$pid" != "$$" ]] || return 1
    kill_tree "$pid"
    notify-send -a "Hyprland" "Force killed" "$app (pid $pid)" 2>/dev/null
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main
fi
