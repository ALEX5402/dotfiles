-- Your keybinds. dms setup never overwrites this file.
-- Loaded after binds.lua: binding a stock key here replaces it, hl.unbind("SUPER + X") frees it.
-- Saving in the DMS keybind editor rewrites this file and keeps only hl.bind/hl.unbind lines.
--
-- Ported from ~/.config/niri/custom-binds.kdl (HyDE-inspired set).
-- Layout-aware binds check the active workspace's layout: column
-- operations (swapcol/colresize/center) on scrolling workspaces,
-- the dwindle equivalents (window move/resize/togglesplit) elsewhere.

local home = os.getenv("HOME") .. "/.config/hypr/"


-- Explicitly free every stock DMS bind that is overridden below, so
-- the replacement cannot be shadowed by the stock registration.
hl.unbind("SUPER + W")
hl.unbind("SUPER + F")
hl.unbind("SUPER + J")
hl.unbind("SUPER + SHIFT + J")
hl.unbind("SUPER + R")
hl.unbind("SUPER + minus")
hl.unbind("SUPER + equal")
hl.unbind("SUPER + SHIFT + equal")
hl.unbind("SUPER + SHIFT + minus")
hl.unbind("SUPER + Tab")
hl.unbind("SUPER + O")
hl.unbind("SUPER + P")
hl.unbind("Print")
hl.unbind("CTRL + Print")
hl.unbind("SUPER + SHIFT + S")
hl.unbind("SUPER + A")
hl.unbind("SUPER + space")


-- === Apps (were unbound in Hyprland) ===
hl.bind("SUPER + B", hl.dsp.exec_cmd("brave-origin")) -- browser (xdg-mime default)
hl.bind("SUPER + E", hl.dsp.exec_cmd("dolphin")) -- file explorer

-- === Window: maximize / float (swapped vs DMS stock, as in Niri) ===
-- Stock was Super+F maximize, Super+W group, Super+Shift+T float.
hl.bind("SUPER + W", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
hl.bind("SUPER + F", hl.dsp.window.float({ action = "toggle" }))

-- === Overview ===
-- ScrollOverview plugin (user.lua) takes Super+Tab / Super+O.
-- DMS overview moved to Super+Shift+Tab, also on Alt+Tab.
hl.bind("SUPER + SHIFT + Tab", hl.dsp.exec_cmd("dms ipc call hypr toggleOverview"))
hl.bind("ALT + Tab", hl.dsp.exec_cmd("dms ipc call hypr toggleOverview"))

-- === Screen-share hide / display profile ===
-- Super+P toggles the focused window's no_screen_share dynamic prop:
-- in screencopy-based shares/captures (OBS/portal/grim) the window
-- (and its popups) is drawn as a black rectangle; locally it stays
-- fully visible. Applied instantly via set_prop — no config reload.
-- Hidden-window addresses persist in ~/.config/hypr/.cast-hidden-state.txt
-- across reloads (dead addresses are pruned on load).
-- Stock Super+P (cycle display profile) rehomed to Super+Ctrl+P.
hl.bind("SUPER + CTRL + P", hl.dsp.exec_cmd("dms ipc call outputs cycleProfile"))

-- === Screenshots + OCR (screenshot-tools.sh; grim/slurp/satty/tesseract) ===
-- Print/Ctrl+Print were DMS screenshot binds.
-- Super+Shift+S = region screenshot with markup (Super+S toggles the
-- special/"secret" workspace; Ctrl+Shift+S sends the window there).
-- Note: Hyprland cannot distinguish left vs right Ctrl (both set the
-- CTRL modmask), so Ctrl+Shift+S fires from either Ctrl key and is
-- intercepted before the focused app sees it.
hl.bind("Print", hl.dsp.exec_cmd(home .. "screenshot-tools.sh ocr region"))
hl.bind("CTRL + Print", hl.dsp.exec_cmd(home .. "screenshot-tools.sh ocr full"))
hl.bind("CTRL + SHIFT + Print", hl.dsp.exec_cmd(home .. "screenshot-tools.sh ocr region"))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd(home .. "screenshot-tools.sh markup"))
hl.bind("SUPER + SHIFT + S", hl.dsp.exec_cmd(home .. "screenshot-tools.sh markup region"))
hl.bind("CTRL + SHIFT + S", hl.dsp.window.move({ workspace = "special", follow = false }))
hl.bind("SUPER + CTRL + SHIFT + S", hl.dsp.exec_cmd(home .. "screenshot-tools.sh ocr-file"))
hl.bind("XF86Launch1", hl.dsp.exec_cmd(home .. "screenshot-tools.sh ocr region"))
hl.bind("CTRL + XF86Launch1", hl.dsp.exec_cmd(home .. "screenshot-tools.sh ocr full"))
-- Alt+Print (DMS window screenshot) intentionally kept.

-- === Force kill / bar / launcher ===
hl.bind("SUPER + SHIFT + Q", hl.dsp.exec_cmd(home .. "kill-focused.sh"))
hl.bind("CTRL + Escape", hl.dsp.exec_cmd(home .. "toggle-bar.sh"))
-- Super+A = app search (spotlight); control center rehomed to Super+Ctrl+A.
hl.bind("SUPER + A", hl.dsp.exec_cmd("dms ipc call spotlight toggle"))
hl.bind("SUPER + CTRL + A", hl.dsp.exec_cmd("dms ipc call control-center toggle"))
-- Super+Space intentionally unbound (as in Niri); search lives on Super+A.
hl.bind("SUPER + space", hl.dsp.no_op())
hl.bind("SUPER + grave", hl.dsp.exec_cmd("dms ipc call color-picker toggle"))

-- === Zoom (native cursor.zoom_factor magnifier; replaces niri-zoom) ===
-- Super+Shift+Equal/Minus were DMS window-height resize; height is
-- automatic in the scrolling layout, so they are free for zoom.
hl.bind("SUPER + SHIFT + equal", hl.dsp.exec_cmd(home .. "zoom-hypr.sh in"))
hl.bind("SUPER + SHIFT + minus", hl.dsp.exec_cmd(home .. "zoom-hypr.sh out"))
hl.bind("SUPER + CTRL + Z", hl.dsp.exec_cmd(home .. "zoom-hypr.sh reset"))

-- === HyDE shaders & animation presets ===
-- Super+Alt+S / Super+Alt+Shift+S: cycle screen shader next/prev
-- (shader.sh; state in ~/.config/hypr/.shader-state, re-applied on load).
hl.bind("SUPER + ALT + S", hl.dsp.exec_cmd(home .. "shader.sh next"))
hl.bind("SUPER + ALT + SHIFT + S", hl.dsp.exec_cmd(home .. "shader.sh prev"))
-- Super+Alt+A: cycle HyDE animation preset (animation.sh; presets in
-- ~/.config/hypr/animations/, active name in ~/.config/hypr/.animation-state).
hl.bind("SUPER + ALT + A", hl.dsp.exec_cmd(home .. "animation.sh next"))

-- === Convenience: monitor keys, relative slots, consume/expel ===
-- Focus/move monitor on Super+Alt+arrows (stock Super+Ctrl+arrows and
-- the 4-key Super+Ctrl+Shift+arrows still work as aliases).
hl.bind("SUPER + ALT + left", hl.dsp.focus({ monitor = "l" }))
hl.bind("SUPER + ALT + right", hl.dsp.focus({ monitor = "r" }))
hl.bind("SUPER + ALT + SHIFT + left", hl.dsp.window.move({ monitor = "l" }))
hl.bind("SUPER + ALT + SHIFT + right", hl.dsp.window.move({ monitor = "r" }))

hl.bind("ALT + SHIFT + Tab", hl.dsp.exec_cmd("dms ipc call hypr toggleOverview"))
