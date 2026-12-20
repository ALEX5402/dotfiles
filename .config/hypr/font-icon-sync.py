#!/usr/bin/env python3
"""Mirror DMS font/icon settings into GTK, Qt6ct/Qt5ct, KDE globals and fontconfig.

DMS Settings > Fonts/Icon Theme only styles the DMS shell itself (plus
GTK icon name via its deploy). This watcher propagates:
  - fontFamily (DMS settings) -> gtk-font-name (gtk3+gtk4 settings.ini),
    qt6ct/qt5ct [Fonts] general, kdeglobals [General] font,
    fontconfig sans-serif prefer alias
  - icon theme (read from gtk-3.0 settings.ini, which DMS maintains,
    e.g. breeze-dark-dms-<hash>) -> qt6ct/qt5ct icon_theme, kdeglobals [Icons]
It also re-applies the qt6ct palette fix (matugen.conf +
custom_palette=true) in case the qt6ct GUI rewrites its config.
Polls watched files every 2s; writes only on change.
Run once with --once (also done at service start).
"""
import json
import re
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
CFG = HOME / ".config"
DMS_SETTINGS = CFG / "dms/settings.json"
GTK3_INI = CFG / "gtk-3.0/settings.ini"
GTK4_INI = CFG / "gtk-4.0/settings.ini"
QT6CT_CONF = CFG / "qt6ct/qt6ct.conf"
QT5CT_CONF = CFG / "qt5ct/qt5ct.conf"
KDEGLOBALS = CFG / "kdeglobals"
FONTCONFIG = CFG / "fontconfig/fonts.conf"
ANIMATIONS_LUA = CFG / "hypr/dms/animations.lua"
WATCHED = [DMS_SETTINGS, GTK3_INI, GTK4_INI, QT6CT_CONF, QT5CT_CONF, KDEGLOBALS, ANIMATIONS_LUA]

# Re-applied whenever DMS regenerates animations.lua (its Animations
# settings page applies sliders live, overriding user.lua's slidevert
# workspace animation until the next reload). Mirrors the slidevert
# block in ~/.config/hypr/user.lua.
SLIDEVERT_LUA = (
    "for _, leaf in ipairs({'workspaces','workspacesIn','workspacesOut',"
    "'specialWorkspace','specialWorkspaceIn','specialWorkspaceOut'}) do "
    "hl.animation({ leaf = leaf, enabled = true, speed = 6, "
    "bezier = 'user_ws_vert', style = 'slidevert' }) end"
)


def read_text(path):
    try:
        return path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return ""


def write_if_changed(path, content):
    if read_text(path) == content:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")
    return True


def set_ini_key(text, section, key, value):
    """Set key=value inside [section]; insert at section start if missing."""
    lines = text.splitlines()
    cur = None
    out = []
    done = False
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if cur == section and not done:
                out.append(f"{key}={value}")
                done = True
            cur = stripped[1:-1].strip()
            out.append(line)
            continue
        if cur == section and not done and re.match(rf"^{re.escape(key)}\s*=", stripped):
            out.append(f"{key}={value}")
            done = True
            continue
        out.append(line)
    if not done:
        if cur == section:
            out.append(f"{key}={value}")
        else:
            out += ["", f"[{section}]", f"{key}={value}"]
    return "\n".join(out) + "\n"


def get_ini_key(text, section, key):
    cur = None
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            cur = stripped[1:-1].strip()
        elif cur == section:
            m = re.match(rf"^{re.escape(key)}\s*=\s*(.*)$", stripped)
            if m:
                return m.group(1).strip()
    return ""


def sync():
    try:
        settings = json.loads(DMS_SETTINGS.read_text(encoding="utf-8"))
    except Exception:
        return
    font = (settings.get("fontFamily") or "").strip()
    if not font:
        return

    gtk3_text = read_text(GTK3_INI)
    # icon theme source of truth: DMS-maintained gtk settings.ini value
    icon = get_ini_key(gtk3_text, "Settings", "gtk-icon-theme-name")
    if not icon:
        icon = settings.get("iconThemeDark") or ""
    # preserve the size currently used in GTK (default 11)
    m = re.search(r"gtk-font-name\s*=.*?\s(\d+)\s*$", gtk3_text, re.M)
    size = m.group(1) if m else "11"

    qt_font = f"{font},{size},-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0"

    # GTK 3 + 4
    for ini in (GTK3_INI, GTK4_INI):
        text = read_text(ini)
        if not text:
            continue
        text = set_ini_key(text, "Settings", "gtk-font-name", f"{font} {size}")
        if icon:
            text = set_ini_key(text, "Settings", "gtk-icon-theme-name", icon)
        write_if_changed(ini, text)

    # Qt6ct / Qt5ct fonts + icon + palette fix
    for conf in (QT6CT_CONF, QT5CT_CONF):
        text = read_text(conf)
        if not text:
            continue
        text = set_ini_key(text, "Fonts", "general", f'"{qt_font}"')
        if icon:
            text = set_ini_key(text, "Appearance", "icon_theme", icon)
        scheme_dir = conf.parent / "colors" / "matugen.conf"
        if scheme_dir.exists():
            text = set_ini_key(text, "Appearance", "color_scheme_path", str(scheme_dir))
            text = set_ini_key(text, "Appearance", "custom_palette", "true")
        write_if_changed(conf, text)

    # KDE globals (font + icons)
    text = read_text(KDEGLOBALS)
    if text:
        text = set_ini_key(text, "General", "font", qt_font)
        if icon:
            text = set_ini_key(text, "Icons", "Theme", icon)
        write_if_changed(KDEGLOBALS, text)

    # fontconfig: prefer the DMS font for generic sans-serif
    fc = (
        '<?xml version="1.0"?>\n'
        '<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">\n'
        "<!-- Generated by font-icon-sync.py from the DMS fontFamily setting. -->\n"
        "<fontconfig>\n"
        "  <alias>\n"
        "    <family>sans-serif</family>\n"
        f"    <prefer><family>{font}</family></prefer>\n"
        "  </alias>\n"
        "</fontconfig>\n"
    )
    if write_if_changed(FONTCONFIG, fc):
        subprocess.run(["fc-cache", "-f"], capture_output=True)


def watched_mtimes():
    out = {}
    for p in WATCHED:
        try:
            out[p] = p.stat().st_mtime_ns
        except OSError:
            out[p] = None
    return out


def main():
    sync()
    if "--once" in sys.argv:
        return
    last = watched_mtimes()
    while True:
        time.sleep(2)
        now = watched_mtimes()
        if now != last:
            anim_changed = now.get(ANIMATIONS_LUA) != last.get(ANIMATIONS_LUA)
            last = now
            sync()
            if anim_changed:
                # DMS regenerated/applied its animations: restore the
                # vertical workspace-switch default on top.
                subprocess.run(["hyprctl", "eval", SLIDEVERT_LUA], capture_output=True)
            last = watched_mtimes()  # our own writes also bump mtimes


if __name__ == "__main__":
    main()
