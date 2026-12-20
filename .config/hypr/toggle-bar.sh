#!/usr/bin/env bash
# Toggle the DMS bar (Ctrl+Escape).
# In Island mode DMS refuses all bar hide verbs (BAR_IS_ISLAND), so
# explain via notification instead of silently doing nothing.
set -uo pipefail
island=$(python3 -c "
import json, pathlib
try:
    d = json.loads(pathlib.Path.home().joinpath('.config/dms/settings.json').read_text())
    bars = d.get('barConfigs') or []
    print('true' if bars and bars[0].get('island') else 'false')
except Exception:
    print('false')
" 2>/dev/null)
if [[ "$island" == "true" ]]; then
    notify-send -a "DMS Bar" "Island mode is enabled" \
        "The DMS bar is in Island mode and cannot be hidden. Turn off Island in DMS Settings → Bar to use hide/show (Ctrl+Esc)."
    exit 0
fi
exec dms ipc call bar toggle id default
