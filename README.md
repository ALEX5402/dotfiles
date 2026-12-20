# dotfiles

Arch Linux setup: **Hyprland** (Lua config, Niri-style scrolling layout with a
dwindle fallback) + **DankMaterialShell (DMS)**, wallpaper-driven theming
(matugen), HyDE screen shaders/animation presets, fish + kitty.

https://github.com/user-attachments/assets/e843097c-9a39-4fbe-b9ca-1cec57ed6191

## Install

Needs an Arch/EndeavourOS base with the `endeavouros` and `chaotic-aur`
repos enabled. On a fresh install, everything runs in order:

```bash
./install-arch.sh
```

That does: system update → packages from `dependency.txt` (numbered
sections, then the AUR section via paru) → configs via `./install.sh`
(backs up anything it overwrites) → ScrollOverview plugin →
`dms plugins restore` → enables `greetd` + `font-icon-sync`,
sets up the DMS greeter → reboot.

Already on a configured Arch? Just run `./install.sh` to copy `.config/`
(and fonts / `.local/share` apps) into `$HOME`.

**Requirements:** Hyprland 0.57+, DankMaterialShell 2.x, fish, kitty.

## What's inside

| Path | What |
|---|---|
| `.config/hypr/` | Hyprland Lua config, DMS modules, your overrides (`user.lua`, `dms/binds-user.lua`), animation presets, shaders |
| `.config/dms/` | DMS settings + plugin lockfile, local **hydeFx** plugin |
| `.config/fish/`, `kitty/`, `matugen/`, `cava/`, `qt6ct/`, `qt5ct/`, `gtk-3.0/`, `gtk-4.0/`, … | shell, terminal, and theming/app configs |
| `.local/share/applications/` | custom `.desktop` launchers |
| `dependency.txt` | every package, in install order (generated) |
| `install-arch.sh` / `install.sh` | fresh-install flow / config copy |
| `collect_dotfiles.py` | copies live `$HOME` configs back into this repo |

Generated theme files (`dank-colors.css`, `dms/colors.lua`, …) are committed
so first boot looks right; they regenerate on wallpaper change. Runtime
state and secrets are not in this repo (see [Updating](#updating)).

## Highlights

- Per-monitor workspaces — DP-1: 1–9, HDMI-A-1: 11–19, switching never jumps monitors
- Scrolling layout by default, dwindle on slot 9 (`Super+Alt+T` toggles)
- ScrollOverview (`Super+Tab`) and DMS overview (`Alt+Tab`)
- Screen shaders (`Super+Alt+S`) and HyDE animation presets (`Super+Alt+A`), also in DMS Settings
- `Super+P` hides a window from screen share, `Super+Shift+P` pins it

## Keybinds

Custom binds live in `.config/hypr/dms/binds-user.lua` (simple ones) and at
the end of `.config/hypr/user.lua` (function-based ones). DMS stock binds
(media keys, `Super+Alt+L` lock, `Super+V` clipboard, `Super+D` dash,
`Super+X` powermenu, `Super+,` settings, …) apply unless overridden below.

### Launchers

| Key | Action |
|---|---|
| `Super+T` / `Super+Return` | kitty |
| `Super+B` / `Super+E` | Brave / Dolphin |
| `Super+A` | DMS Spotlight launcher |
| `Super+Ctrl+A` | DMS Control Center |
| `Super+Space` | unbound by design (search is on `Super+A`) |

### Windows

| Key | Action |
|---|---|
| `Super+Q` / `Super+Shift+Q` | close / force-kill focused app |
| `Super+F` / `Super+W` / `Super+F11` | float / maximize / fullscreen |
| `Super+P` / `Super+Shift+P` | hide from screen share / pin to monitor |
| `Super+J` / `Super+Alt+J` | swap window right / left |
| `Super+Shift+J` / `Super+Alt+Shift+J` | move window down / up |
| `Super+R` | cycle column width (scrolling) / togglesplit (dwindle) |
| `Super+-` / `Super+=` | column width ∓10% (scrolling) / window width (dwindle) |
| `Super+Ctrl+C` | center column/window |
| `Super+Alt+T` | toggle scrolling ↔ dwindle layout |
| `Super+Alt+,` / `Super+Alt+.` | consume / expel window (scrolling only) |
| `Super+drag` / `Super+right-drag` | move / resize window |

Focus: `Super+arrows`, `Super+H/K/L`. Move window: `Super+Shift+arrows/H/L/K`.

### Workspaces & monitors

Slots are isolated per monitor — DP-1 shows 1–9, HDMI-A-1 shows 11–19 as
1–9 in the bar.

| Key | Action |
|---|---|
| `Super+1…9` | go to slot N on the focused monitor |
| `Super+Shift+1…9` | send window to slot N (no follow) |
| `Super+U/I`, `Super+Page_Up/Down` | next/prev slot on focused monitor |
| `Super+wheel` | switch slot on the monitor under the cursor |
| `Super+S` | toggle scratchpad |
| `Super+Alt+Left/Right` | focus monitor left/right |
| `Super+Alt+Shift+Left/Right` | move window to that monitor |

Move-to-next/prev-slot (with follow): add `Shift` to `U/I` or `Page_Up/Down`
(`Super+Shift+U/I`, `Super+Ctrl+Page_Up/Down`, …). `Super+Shift+S` sends a
window to the scratchpad without following it.

### Overviews & gestures

| Key / gesture | Action |
|---|---|
| `Super+Tab` / `Super+O` | ScrollOverview plugin |
| `Alt+Tab` / `Super+Shift+Tab` | DMS overview |
| 3-finger swipe up | ScrollOverview |
| 3-finger swipe left/right | follow fingers between columns |
| 4-finger swipe up/down | next/prev slot |
| 2-finger pinch | live cursor zoom |

Inside ScrollOverview: arrows navigate, `Return` select, `Esc` close,
`Super+Shift+wheel` moves horizontally between windows.

### Screenshots, OCR & system

| Key | Action |
|---|---|
| `Print` | OCR region → clipboard |
| `Ctrl+Print` / `Ctrl+Shift+Print` | OCR full monitor / region → clipboard |
| `Shift+Print` | region screenshot → Satty editor |
| `Super+Ctrl+Shift+S` | OCR latest saved screenshot |
| `Super+Esc` | toggle DMS bar |
| `Super+Ctrl+Shift+P` | blank/unblank monitors (DPMS) |
| `Super+Shift+=` / `Super+Shift+-` | zoom in/out (`Super+Ctrl+Z` resets) |
| `Super+Alt+S` / `Super+Alt+A` | next shader / next animation preset |
| `Super+Shift+/` | keybind cheatsheet |

Screenshots are single-instance: while Satty or a selection is open,
further captures just notify "already running".

## Root-run apps theming

Root processes use `/root` as home, so symlink the theme configs once:

```bash
sudo mkdir -p /root/.config /root/.local/share
for d in qt6ct qt5ct gtk-3.0 gtk-4.0 fontconfig; do
  sudo ln -sfn "$HOME/.config/$d" "/root/.config/$d"
done
sudo ln -sfn "$HOME/.config/kdeglobals" /root/.config/kdeglobals
sudo ln -sfn "$HOME/.local/share/color-schemes" /root/.local/share/color-schemes
```

Qt apps run as root also need the theme env var (sudo strips it):
`sudo env QT_QPA_PLATFORMTHEME=qt6ct <app>`. The `font-icon-sync`
service keeps the linked files in sync.

## Troubleshooting

**Dolphin "Open With" is blank** — usually a stale/empty KSycoca database
(no `kded6` on Hyprland to maintain it), often poisoned by a menu file in
`~/.config/menus/` referencing missing `.directory` files. Keep only a
working menu file there (this repo ships `applications.menu`), then:

```bash
rm -f ~/.cache/ksycoca6_*
kbuildsycoca6 --noincremental
```

Restart Dolphin afterwards, and re-run step 2 if it comes back (typically
after Qt/KF6 updates).

## Updating

```bash
python3 collect_dotfiles.py          # copy live configs back into the repo
python3 scripts/categorize-deps.py   # regenerate dependency.txt
```

The collector excludes caches, logs, machine state, and sensitive files,
redacts secret-looking values in copied text files, and replaces `$HOME`
paths with a `__HOME__` token that `install.sh` expands. Review the diff
before pushing.
