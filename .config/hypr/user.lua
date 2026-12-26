-- User customisations (not managed by DMS). Required at the end of
-- hyprland.lua, after the dms/*.lua files, so these win per key.
-- DMS setup never writes this file.

-- === Scrolling layout (Niri-like columns), combined with dwindle ===
-- Default layout is set in hyprland.lua (general.layout = "scrolling").
-- column_width 0.5 and the preset widths mirror the old Niri config
-- (default-column-width proportion 0.5; presets 1/3, 1/2, 2/3, 1.0).
hl.config({
	scrolling = {
		column_width = 0.5,
		explicit_column_widths = "0.333, 0.5, 0.667, 1.0",
		fullscreen_on_one_column = true,
		follow_focus = 1,
		follow_min_visible = 0.4,
		wrap_focus = true,
		wrap_swapcol = true,
		direction = "right",
	},
	-- Let the plain focus dispatcher scroll the tape away from a
	-- layout-handled fullscreen window instead of jumping to a monitor.
	binds = {
		movefocus_cycles_fullscreen = true,
	},
})

-- KDE apps (Dolphin Open With menus) need the arch- menu prefix to
-- find /etc/xdg/menus/arch-applications.menu (archlinux-xdg-menu);
-- uwsm otherwise sets hyprland- which matches no menu file.
hl.env("XDG_MENU_PREFIX", "arch-")

-- Never warp the cursor when keyboard focus changes monitor/workspace:
-- the mouse stays exactly where the user left it (only physical mouse
-- movement moves the cursor).
hl.config({
	cursor = {
		no_warps = true,
		warp_on_change_workspace = false,
		warp_on_monitor_change = false,
		warp_on_toggle_special = false,
	},
})

-- Screen shaders (below) need the non-fp16 render path: with fp16
-- enabled Hyprland draws a color-management shader instead of the
-- custom screen_shader and the shader silently has no effect
-- (upstream Hyprland discussion #14680). Tradeoff: fp16 pipeline off
-- globally (slightly less HDR/blending precision). Verified visually
-- on both monitors. Delete this block to restore fp16 (shaders then
-- become inert again).
hl.config({
	render = {
		use_fp16 = false,
		-- Color management OFF (user preference, 2026-12-22): fullscreen
		-- HDR switching made content dim/dark even with compensation,
		-- so keep the monitor in plain SDR at all times, fullscreen
		-- included. cm_auto_hdr=0 also stops the panel flipping to HDR.
		cm_enabled = false,
		cm_auto_hdr = 0,
	},
})

-- Per-monitor workspace isolation (Niri-style): each monitor owns a
-- disjoint id range, pinned to its monitor so workspaces can never
-- stray across monitors (e.g. via the DMS overview or bar).
--   DP-1:      slots 1..9 -> ids 1..9
--   HDMI-A-1:  slots 1..9 -> ids 11..19
-- Super+1..9 (binds-user.lua) address slots within the focused
-- monitor's range only; switching one monitor never affects the other.
for i = 1, 9 do
	-- default_name = slot label shown in bars. HDMI names must stay UNIQUE
	-- across monitors (H1-H9, not 1-9): Quickshell's IPC layer tracks
	-- workspaces by name, so duplicate "1".."9" names collide and the
	-- DMS overview loses monitor 2's workspaces entirely.
	hl.workspace_rule({ workspace = tostring(i), monitor = "DP-1", default = (i == 1), default_name = tostring(i) })
	hl.workspace_rule({ workspace = tostring(i + 10), monitor = "HDMI-A-1", default = (i == 1), default_name = ("H" .. i) })
end

-- Startup guard: Hyprland's own initial workspace for the second
-- monitor can land outside the slot ranges (e.g. ws10 on HDMI-A-1).
-- Shortly after session start, snap any monitor whose active
-- workspace is out of range back to its slot 1 (DP-1 -> 1, HDMI -> 11).
hl.on("hyprland.start", function()
	hl.timer(function()
		local bases = { ["DP-1"] = 0, ["HDMI-A-1"] = 10 }
		for _, mon in ipairs(hl.get_monitors()) do
			local base = bases[mon.name]
			if base ~= nil and mon.active_workspace and mon.active_workspace.id then
				local slot = mon.active_workspace.id - base
				if slot < 1 or slot > 9 then
					mon:set_workspace(tostring(base + 1))
				end
			end
		end
	end, { timeout = 800, type = "oneshot" })
end)

-- Per-workspace layout: slot 9 stays dwindle on both monitors
-- (ids 9 and 19); everything else uses the default (scrolling).
-- Move a window there with Super+Shift+9.
-- Super+Alt+T (binds-user.lua) flips the default layout at runtime.
hl.workspace_rule({ workspace = "9", layout = "dwindle" })
hl.workspace_rule({ workspace = "19", layout = "dwindle" })

-- === ScrollOverview plugin (Niri-like overview) ===
-- Built manually against the installed Hyprland headers:
--   git clone https://github.com/yayuuu/hyprland-scroll-overview.git
--   make -C ~/.local/src/hyprland-scroll-overview
-- Rebuild it after every Hyprland upgrade, then `hyprctl reload`.
-- (hyprpm would do this automatically: sudo pacman -S hyprpm)
local scrolloverview_path = os.getenv("HOME")
	.. "/.local/src/hyprland-scroll-overview/scrolloverview.so"
pcall(hl.plugin.load, scrolloverview_path)

local scrolloverview_gesture_registered = false

local function apply_scrolloverview_config()
	hl.config({
		plugin = {
			scrolloverview = {
				gesture_distance = 300,
				scale = 0.5,
				workspace_gap = 24,
				layout = "vertical",
				wallpaper = 2,
				wallpaper_layer = "auto",
				blur = true, -- toggled by DMS HyDE FX plugin (overviewBlur); plugin rewrites this line, manual edits sync back
				cross_monitor_drag = true,
				input = {
					-- 2: vertical wheel switches workspace, horizontal wheel switches columns
					scrolling_mode = 2,
					-- ms between scroll events in the overview (default 200 feels laggy)
					scroll_event_delay = 15,
				},
				shadow = {
					enabled = true,
					range = 32,
				},
			},
		},
	})
	-- Trackpad: 3-finger swipe up toggles the overview (Niri-style).
	-- Registered once per config load: this apply function runs both
	-- during load (plugin already loaded) and on hyprland.start, and a
	-- second identical registration errors ("UP shadows new UP").
	if not scrolloverview_gesture_registered and hl.plugin.scrolloverview and hl.plugin.scrolloverview.gesture then
		hl.plugin.scrolloverview.gesture({ fingers = 3, direction = "up" })
		scrolloverview_gesture_registered = true
	end
end

-- On a fresh start the plugin may not be registered yet while this
-- file is parsed (its config keys would be "unknown"); the start
-- handler below re-applies the config once it is loaded. On reload
-- the plugin is already loaded, so apply right away.
local function scrolloverview_loaded()
	for _, p in ipairs(hl.get_loaded_plugins()) do
		if p.name == "scrolloverview" then
			return true
		end
	end
	return false
end
if scrolloverview_loaded() then
	apply_scrolloverview_config()
end
hl.on("hyprland.start", apply_scrolloverview_config)

-- Overview submap: active only while the ScrollOverview is open.
-- Defining it replaces the plugin's built-in keyboard navigation, so
-- the defaults (arrows, enter, escape, click) are re-declared here.
-- Super+Shift+wheel scrolls horizontally within the current
-- workspace (navigate left/right between windows); plain wheel keeps
-- the built-in scrolling_mode=2 behavior (vertical = workspace).
if hl.plugin.scrolloverview and hl.plugin.scrolloverview.navigate then
	hl.define_submap("scrolloverview", function()
		hl.bind("left", hl.plugin.scrolloverview.navigate("left"))
		hl.bind("right", hl.plugin.scrolloverview.navigate("right"))
		hl.bind("up", hl.plugin.scrolloverview.navigate("up"))
		hl.bind("down", hl.plugin.scrolloverview.navigate("down"))
		hl.bind("return", hl.plugin.scrolloverview.overview("select"))
		hl.bind("escape", hl.plugin.scrolloverview.overview("off"))
		hl.bind("mouse:272", function()
			hl.plugin.scrolloverview.overview("select")
			hl.plugin.scrolloverview.window("select")
			hl.plugin.scrolloverview.overview("off")
		end, { mouse = true })
		hl.bind("mouse:274", hl.plugin.scrolloverview.window("close"), { mouse = true })
		hl.bind("SUPER + SHIFT + mouse_down", hl.plugin.scrolloverview.navigate("right"))
		hl.bind("SUPER + SHIFT + mouse_up", hl.plugin.scrolloverview.navigate("left"))
		hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
	end)
end

-- Screen-share hiding (Super+P) is implemented in dms/binds-user.lua
-- via the no_screen_share dynamic prop (set_prop) — no rules file needed.

-- === HyDE screen shaders (shader.sh / shader-compile.lua) ===
-- State: ~/.config/hypr/.shader-state
--   line1 = shader name, line2 = damage_tracking to apply (or empty),
--   line3 = damage_tracking to restore when leaving a hook shader.
-- Super+Alt+S cycles shaders. Re-apply the saved shader on load.
do
	local flag = io.open(os.getenv("HOME") .. "/.config/hypr/.shaders-disabled", "r")
	if flag then flag:close() end
	local state_path = os.getenv("HOME") .. "/.config/hypr/.shader-state"
	local f = io.open(state_path, "r")
	if f and not flag then
		local name = f:read("*l")
		local dmg = f:read("*l")
		f:close()
		if name and name ~= "" and name ~= "disable" and name:match("^[%w%-]+$") then
			local compiled = os.getenv("HOME") .. "/.cache/hypr/shaders/" .. name .. ".frag"
			local cf = io.open(compiled, "r")
			if cf then
				cf:close()
				if dmg and dmg ~= "" then
					hl.config({ debug = { damage_tracking = tonumber(dmg) } })
				end
				hl.config({ decoration = { screen_shader = compiled } })
			end
		end
	end
end

-- === HyDE animation presets (animation.sh) ===
-- Presets live in ~/.config/hypr/animations/<name>.lua (ported from
-- HyDE, prod(x) -> x). Active preset name in ~/.config/hypr/.animation-state.
-- Super+Alt+A cycles presets. Applied here (after dms/animations.lua,
-- since user.lua is required last) so they win per leaf/curve.
do
	-- HyDE presets master switch (DMS HyDE FX plugin): presence of
	-- .animations-disabled leaves DMS's generated animations in control.
	local flag = io.open(os.getenv("HOME") .. "/.config/hypr/.animations-disabled", "r")
	if flag then flag:close() end
	local state_path = os.getenv("HOME") .. "/.config/hypr/.animation-state"
	local f = io.open(state_path, "r")
	if f then
		local name = f:read("*l")
		f:close()
		if name and name:match("^[%w%-]+$") and not flag then
			local p = os.getenv("HOME") .. "/.config/hypr/animations/" .. name .. ".lua"
			local pf = io.open(p, "r")
			if pf then
				pf:close()
				dofile(p)
			end
		end
	end
end

-- === Workspace-switch animations: vertical swipe (Niri-style) ===
-- Applied after the HyDE animation preset above, so slot switches
-- (numbers, Page_Up/Down, U/I, Super+wheel) slide vertically instead
-- of the preset's horizontal slide. Horizontal window navigation
-- (focus left/right between columns) keeps the preset's movement
-- animation. Own curve (not DMS's generated dms_workspace) so a DMS
-- animations regeneration can never break this reference.
hl.curve("user_ws_vert", { type = "bezier", points = { { 0.38, 1.22 }, { 0.22, 1 } } })
for _, leaf in ipairs({
	"workspaces",
	"workspacesIn",
	"workspacesOut",
	"specialWorkspace",
	"specialWorkspaceIn",
	"specialWorkspaceOut",
}) do
	hl.animation({ leaf = leaf, enabled = true, speed = 6, bezier = "user_ws_vert", style = "slidevert" })
end

-- === DMS window-rule fix (org.kde.ark) ===
-- The rule created in DMS Settings saved `float = true` inside the
-- match table as well as the effect, so it only matched windows that
-- were already floating and never floated Ark's tiled main window.
-- dms/windowrules.lua is corrected too; this override (loaded later)
-- keeps it working even if DMS regenerates that file with the bug.
hl.window_rule({
	name = "user_ark_float_dms_fix",
	match = { class = "^org\\.kde\\.ark$" },
	float = true,
	-- no max_size cap: user resizes Ark to any size they want
})

-- Serein (music player): translucent with background blur, like other
-- themed apps. Opacity < 1 makes Hyprland blur behind the window
-- (decoration.blur is enabled globally via dms/layout.lua).
hl.window_rule({
	name = "user_serein_transparent",
	match = { class = "^cz\\.viceverse\\.serein$" },
	opacity = "0.85 0.85",
})

-- === HyDE window rules (ported) ===
-- Source: HyDE Configs/.local/share/hypr/lua/window_rules.lua
-- Pattern lists compiled to anchored regexes ^(a|b|...)$ (HyDE regex_compile
-- semantics). Loaded last (user.lua), so these win conflicts with the
-- hand-written rules in hyprland.lua (e.g. pavucontrol / nm-connection-editor
-- now float instead of tile).
do
	local function compile(list)
		return "^(" .. table.concat(list, "|") .. ")$"
	end

	local floating_class = compile({
			"Bitwarden",
			"org.keepassxc.KeePassXC",
			"hyprland-share-picker",
			"blueman-manager",
			"pavucontrol-qt",
			"com\\.gabm\\.satty",
			"vlc",
			"kvantummanager",
			"qt6ct",
			"qt[56]ct",
			"nwg-(look|displays)",
			"org\\.pulseaudio\\.pavucontrol",
			"nm-(applet|connection-editor)",
			"hyprpolkitagent",
			"console-dropdown",
			".*dialog.*",
			"[Xx]dg-desktop-portal-gtk",
			"org\\.freedesktop\\.impl\\.portal\\.desktop\\.(hyprland|gtk)"
	})
	local floating_title = compile({
			"Progress Dialog — Dolphin",
			"Copying — Dolphin",
			"Choose Files",
			"Save As",
			"Confirm to replace files",
			"File Operation Progress",
			"Open",
			"Authentication Required",
			"Add Folder to Workspace",
			"File Upload.*",
			"Choose wallpaper.*",
			"Library.*",
			".*dialog.*",
			"Open File",
			"Volume Control",
			"Save As.*",
			"File Already Exists — Dolphin",
			"Properties for.*"
	})
	local pinned_title = compile({
			"[Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture(.*)"
	})
	local modal_class = compile({
			"pinentry-.*"
	})
	local modal_title = compile({
			"Choose Files",
			"Open File",
			"Save As.*",
			"File Operation Progress",
			"Authentication Required",
			"File Upload.*"
	})
	local modal_initial_title = compile({
			"Open File",
			"Save As.*"
	})

	hl.window_rule({
		name = "hyde_floating_class",
		tag = "+hyde_floating",
		match = { class = floating_class },
		float = true,
	})
	hl.window_rule({
		name = "hyde_floating_title",
		tag = "+hyde_floating",
		match = { title = floating_title },
		float = true,
	})
	hl.window_rule({
		name = "hyde_pin",
		tag = "+hyde_pin",
		match = { title = pinned_title },
		float = true,
		move = "(monitor_w*0.73) (monitor_h*0.72)",
		size = "(monitor_w*0.25) (monitor_h*0.25)",
		pin = true,
		opacity = "1.0",
	})
	hl.window_rule({
		name = "hyde_modals",
		tag = "+hyde_modals",
		match = {
			class = modal_class,
			title = modal_title,
			initial_title = modal_initial_title,
			modal = true,
		},
		float = true,
		center = true,
		pin = true,
	})
	hl.window_rule({
		name = "xwayland_video_bridge_fixes",
		match = { class = "xwaylandvideobridge" },
		no_initial_focus = true,
		no_focus = true,
		no_anim = true,
		no_blur = true,
		no_wobble = true,
		no_shadow = true,
		no_follow_mouse = true,
		max_size = { 1, 1 },
		opacity = 0.0,
		float = true,
		workspace = "special:xwayland_video_bridge silent",
	})
	hl.window_rule({
		name = "pypr_noanim",
		match = { tag = "pypr_noanim" },
		no_anim = true,
	})
	hl.window_rule({
		name = "filemanagers-fullscreen",
		match = { class = "^((org\\.kde\\.)?dolphin|pcmanfm-qt|[Nn]emo|(org\\.kde\\.)?ark|(org\\.gnome\\.)?[Nn]autilus)$" },
		opaque = true,
	})
end

-- Dolphin: translucent with background blur. Placed after the HyDE
-- block so it overrides filemanagers-fullscreen's opaque=true above.
hl.window_rule({
	name = "user_dolphin_transparent",
	match = { class = "^org\\.kde\\.dolphin$" },
	opacity = "0.85 0.85",
	opaque = false,
})

-- JetBrains IDEs (Android Studio): translucent main windows, and
-- their small/dialog windows float instead of tiling.
hl.window_rule({
	name = "user_jetbrains_transparent",
	match = { class = "^jetbrains-studio$" },
	opacity = "0.85 0.85",
	opaque = false,
})
hl.window_rule({
	name = "user_jetbrains_floating_small",
	match = {
		class = "^jetbrains-studio$",
		title = "^(Welcome to Android Studio|Open Project|Create New Project|Settings|Project Structure|License Activation|Import Settings|.*[Dd]ialog.*)$",
	},
	float = true,
	center = true,
})

-- AyuGram Desktop: translucent main windows, and its small/dialog
-- windows float instead of tiling.
hl.window_rule({
	name = "user_ayugram_transparent",
	match = { class = "^com\\.ayugram\\.desktop$" },
	opacity = "0.85 0.85",
	opaque = false,
})
hl.window_rule({
	name = "user_ayugram_floating_small",
	match = {
		class = "^com\\.ayugram\\.desktop$",
		title = "^(AyuGram Desktop|Settings|Share to.*|Export chat.*|About|.*[Dd]ialog.*)$",
	},
	float = true,
	center = true,
})

-- === Broad app support: dev tools, launchers/games, utilities ===
-- Known-app defaults so most apps open sensibly without per-app rules.
-- Main IDE/dev windows stay tiled (translucent, like JetBrains above);
-- their dialogs/splashes float. Game/emu main windows are NOT floated
-- or made translucent (fullscreen/perf), and Steam is left tiling on
-- purpose: floating class=steam would also centre its notification
-- toasts and fight their pin rule in hyprland.lua.
hl.window_rule({
	name = "user_dev_transparent",
	match = {
		class = "^((code|Code|codium|VSCodium|cursor|Cursor|dev\\.zed\\.Zed|zed|lapce"
			.. "|jetbrains-[a-zA-Z0-9]+|org\\.kde\\.kate|kate|org\\.eclipse\\..*|org\\.apache\\.netbeans|netbeans"
			.. "|org\\.jkiss\\.dbeaver\\.DBeaver|dbeaver|DBeaver|beekeeper-studio"
			.. "|postman|Postman|insomnia|Insomnia|bruno|app\\.bruno\\..*)$)",
	},
	opacity = "0.85 0.85",
	opaque = false,
})
-- All JetBrains IDEs (not just Android Studio): startup/project dialogs float.
hl.window_rule({
	name = "user_jetbrains_dialogs_float",
	match = {
		class = "^jetbrains-[a-zA-Z0-9]+$",
		title = "^(Welcome to .*|Open Project|Create New Project|Settings.*|Project Structure|License Activation|Import Settings|.*[Dd]ialog.*)$",
	},
	float = true,
	center = true,
})
-- Small single-purpose utilities/media viewers: float + centre.
-- (Plain pavucontrol is included too: HyDE above only class-floated
-- the -qt/.pulseaudio variants; this keeps it floated by class
-- regardless of its "Volume Control" title.)
hl.window_rule({
	name = "user_utilities_float",
	match = {
		class = "^((org\\.kde\\.kcalc|kcalc|qalculate-gtk|org\\.gnome\\.Characters|gnome-characters|org\\.kde\\.kcharselect|kcharselect"
			.. "|org\\.gnome\\.FontViewer|gnome-font-viewer|gpick|copyq|CopyQ|Flameshot|flameshot|satty"
			.. "|mpv|org\\.gnome\\.Celluloid|celluloid|smplayer|SMPlayer|org\\.gnome\\.Totem|totem|org\\.gnome\\.Showtime|org\\.kde\\.dragon|org\\.kde\\.haruna"
			.. "|org\\.gnome\\.Loupe|loupe|org\\.gnome\\.eog|eog|feh|sxiv|imv|ristretto|org\\.xfce\\.ristretto|xviewer|mirage|nomacs|org\\.kde\\.gwenview|gwenview"
			.. "|org\\.gnome\\.FileRoller|file-roller|xarchiver|org\\.gnome\\.DiskUsageAnalyzer|baobab|org\\.kde\\.filelight|filelight|org\\.gnome\\.DiskUtility|palimpsest|gnome-disks"
			.. "|system-config-printer|system-config-printer-gtk3|pavucontrol|seahorse|org\\.gnome\\.Seahorse"
			-- Auth helpers: the unlock prompt is useless as a tile.
			.. "|ssh-askpass|ksshaskpass|lxqt-openssh-askpass"
			.. "|org\\.localsend\\.localsend_app|localsend"
			-- Small system/dev tools installed here: fixed-size tool windows.
			.. "|cmake-gui|stacer|firewall-config|stoken-gui|stoken-gui-small|qv4l2|qvidcap|gcr-prompter)$)",
	},
	float = true,
	center = true,
})
-- Short-titled dialogs from any suite (IDEs, chat, creative, office) float.
-- Anchored/exact titles only, so e.g. a browser "Settings - Brave" tab
-- window (not a real dialog) is untouched.
hl.window_rule({
	name = "user_dialog_titles_float",
	match = {
		title = "^(About( .*)?|Preferences|Settings|Project Settings|Options|Properties( for .*)?|Export( .*)?|Import( .*)?|New (Project|Document|File|Folder|Session|Tab|Window)|Create New .*|Welcome( to .*)?|License( Activation)?|Authentication( Required)?|.*[Dd]ialog.*)$",
	},
	float = true,
	center = true,
})
-- Game launchers/managers: library windows float + centre. The games
-- they launch are unaffected (per-game classes like steam_app_* below).
hl.window_rule({
	name = "user_launchers_float",
	match = {
		class = "^((com\\.heroicgameslauncher\\.hgl|heroicgameslauncher|HeroicGamesLauncher|net\\.lutris\\.Lutris|lutris|Lutris"
			.. "|com\\.usebottles\\.bottles|Bottles|bottles|org\\.prismlauncher\\.PrismLauncher|prismlauncher|PrismLauncher"
			.. "|itch|io\\.itch\\.itch|modrinth|ModrinthApp|dev\\.modrinth\\..*)$)",
	},
	float = true,
	center = true,
})
-- Steam Proton games + gamescope: low-latency tearing flag (inert
-- until general.allow_tearing is enabled) and no blur cost behind them.
hl.window_rule({
	name = "user_games_perf",
	match = { class = "^(steam_app_.*|gamescope)$" },
	immediate = true,
	no_blur = true,
})
-- Emulators: main windows tile/fullscreen normally; skip blur cost.
hl.window_rule({
	name = "user_emulators_no_blur",
	match = {
		class = "^((retroarch|org\\.DolphinEmu\\.dolphin-emu|pcsx2|PCSX2|ryujinx|Ryujinx|yuzu|citra|azahar|ppsspp|PPSSPP|rpcs3|RPCS3|melonds|vita3k|shadps4)$)",
	},
	no_blur = true,
})

-- === Broad app support II: more float-by-default windows ===
-- Second wave: auth/security prompts, browser library windows, system
-- admin tools, Steam sub-windows, creative-app docks, extra IDEs,
-- extra launchers. Titles are exact/limited-suffix on purpose: an
-- open-ended `Foo.*` title would also catch a browser/IDE main window
-- whose tab/page title merely starts with that word.
hl.window_rule({
	name = "user_dialog_titles_float2",
	match = {
		title = "^((Simple Preferences|Print|Security Alert|Certificate|Progress Dialog( .*)?|(Downloads|History|Bookmarks)"
			.. "|Enter .*([Pp]assword|[Pp]assphrase|PIN).*|Unlock( .*)?|([Ss]ign|[Ll]og) [Ii]n( to .*)?"
			.. "|(Getting Started|Quick Start|Welcome|Splash Screen))$)",
	},
	float = true,
	center = true,
})
-- System admin/utility tools: settings panels, display/audio config,
-- partition/disk/GPU tools, auth prompts, device managers. These are
-- standalone tool windows, not workspace apps, so floating is correct.
hl.window_rule({
	name = "user_system_tools_float",
	match = {
		class = "^((gnome-control-center|org\\.gnome\\.controlcenter|systemsettings|org\\.kde\\.systemsettings|xfce4-settings-manager|cinnamon-settings|mate-control-center"
			.. "|arandr|lxrandr|helvum|qpwgraph|patchage|carla|gparted|org\\.kde\\.partitionmanager|partitionmanager"
			.. "|com\\.belmoussaoui\\.Authenticator|authenticator|protonvpn|smile|gnome-power-statistics|org\\.gnome\\.PowerStats|blueberry"
			.. "|engrampa|devhelp|zeal|git-cola|gitk|kdiff3|diffuse|winecfg|regedit|jetbrains-toolbox"
			.. "|signon-ui|gcr-viewer|gnome-keyring-prompt|polkit-kde-authentication-agent-1|lxqt-policykit"
			.. "|appimagelaunchersettings|hardinfo|hardinfo2|cpu-x|solaar|piper|lact|coolercontrol|CoolerControl"
			.. "|gnome-system-monitor|org\\.gnome\\.SystemMonitor|kooha|peek|kazam)$)",
	},
	float = true,
	center = true,
})
-- Steam sub-windows only (Friends list, sign-in, settings): floated by
-- title, so the main Steam window and its toasts are untouched.
hl.window_rule({
	name = "user_steam_subwindows_float",
	match = {
		class = "^(steam|Steam)$",
		title = "^(Friends|Friends List|Steam Friends|Sign in to Steam|Settings|Steam Settings)$",
	},
	float = true,
	center = true,
})
-- Creative-suite docks/dialogs (GIMP/Krita/Inkscape): float but do NOT
-- centre -- these are sub-windows whose positions the app manages.
hl.window_rule({
	name = "user_creative_docks_float",
	match = {
		class = "^((gimp|Gimp|org\\.gimp\\.GIMP|org\\.kde\\.krita|krita|inkscape|org\\.inkscape\\.Inkscape)$)",
		title = "^(Toolbox|Tool Options|Undo History|Brushes|Palettes|Patterns|Gradients|Layers|Channels|Paths|XML Editor|Extensions|Configure .*|Preferences)$",
	},
	float = true,
})
-- Remaining launchers: Epic/EA/GOG/Battle.net/Minecraft launcher.
hl.window_rule({
	name = "user_more_launchers_float",
	match = {
		class = "^((minecraft-launcher|EpicGamesLauncher|epicgameslauncher|com\\.epicgames\\.EpicGamesLauncher|EADesktop|GalaxyClient|gog-galaxy|Battle\\.net|Blizzard Battle\\.net)$)",
	},
	float = true,
	center = true,
})
-- More IDEs/editors: tiled mains, translucent like the dev rule above.
hl.window_rule({
	name = "user_more_dev_transparent",
	match = {
		class = "^((org\\.gnome\\.Builder|gnome-builder|org\\.kde\\.kdevelop|kdevelop|code-oss|code-insiders|positron"
			.. "|rstudio|RStudio|spyder|thonny|pulsar|qtcreator|QtCreator"
			.. "|org\\.gnome\\.gedit|gedit|org\\.gnome\\.TextEditor|gnome-text-editor|org\\.kde\\.kwrite|kwrite|mousepad|xed|pluma|notepadqq)$)",
	},
	opacity = "0.85 0.85",
	opaque = false,
})

-- Bitwarden: always floating, centred, sensibly sized. Two shapes:
-- the desktop app (Wayland app-id / XWayland class) and the browser
-- extension vault window (Brave class is brave-<extension-id>-<profile>,
-- title exactly "Bitwarden"; the HyDE list above only matched the
-- bare "Bitwarden" class, so the extension window opened tiled).
hl.window_rule({
	name = "user_bitwarden_desktop_float",
	match = { class = "^(Bitwarden|bitwarden|com\\.bitwarden\\.desktop)$" },
	float = true,
	center = true,
	max_size = { 1100, 800 },
})
hl.window_rule({
	name = "user_bitwarden_extension_float",
	match = {
		class = "^(brave-nngceckbapebfimnlniiiahkandclblb-.*|chromium-nngceckbapebfimnlniiiahkandclblb-.*)$",
		title = "^Bitwarden$",
	},
	float = true,
	center = true,
	size = { 400, 620 },
})
hl.window_rule({
	name = "user_bitwarden_browser_float",
	match = {
		class = "^(brave.*|chromium.*|firefox|waterfox.*)$",
		title = "^Bitwarden$",
	},
	float = true,
	center = true,
	size = { 400, 620 },
})

-- Emote emoji picker (Super+. bind below): Emote is a single-instance
-- GTK daemon -- first launch starts it silently, later `emote`
-- invocations create the picker window. Autostart the daemon at
-- session start so the bind always summons the picker on first press.
-- The rule floats it at the cursor (Hyprland clamps it on-screen).
hl.on("hyprland.start", function()
	hl.exec_cmd("emote")
end)
hl.window_rule({
	name = "user_emote_cursor_float",
	match = { class = "^(emote|com\\.tomjwatson\\.Emote)$" },
	float = true,
	move = "(cursor_x+12) (cursor_y+12)",
})

-- === Custom binds moved from dms/binds-user.lua (update safety) ===
-- DMS's keybind editor rewrites binds-user.lua keeping only literal
-- hl.bind/hl.unbind lines; function-based binds would be destroyed there.
-- They live here instead (loaded last, DMS never touches this file).
local cast_home = os.getenv("HOME") .. "/.config/hypr/"

local function is_scrolling()
	local ws = hl.get_active_workspace()
	return ws ~= nil and ws.tiled_layout == "scrolling"
end
-- === Swap windows (Niri: Mod+J / Mod+Shift+J / Mod+Alt+J / Mod+Alt+Shift+J) ===
-- Note: this takes Super+J away from DMS focus-down (Super+Down still focuses down).
hl.bind("SUPER + J", function()
	if is_scrolling() then
		hl.dispatch(hl.dsp.layout("swapcol r"))
	else
		hl.dispatch(hl.dsp.window.move({ direction = "r" }))
	end
end)
hl.bind("SUPER + ALT + J", function()
	if is_scrolling() then
		hl.dispatch(hl.dsp.layout("swapcol l"))
	else
		hl.dispatch(hl.dsp.window.move({ direction = "l" }))
	end
end)
-- Vertical swaps are the same in both layouts (within column / tree).
hl.bind("SUPER + SHIFT + J", hl.dsp.window.move({ direction = "d" }))
hl.bind("SUPER + ALT + SHIFT + J", hl.dsp.window.move({ direction = "u" }))

-- === Layout toggle: scrolling <-> dwindle (runtime, all unpinned workspaces) ===
-- Workspace 9 is pinned to dwindle in user.lua and is unaffected.
hl.bind("SUPER + ALT + T", function()
	local cur = hl.get_config("general.layout")
	local new_layout = (cur == "scrolling") and "dwindle" or "scrolling"
	hl.config({ general = { layout = new_layout } })
end)

-- === Sizing ===
-- Super+R: cycle preset column widths (scrolling) / togglesplit (dwindle).
hl.bind("SUPER + R", function()
	if is_scrolling() then
		hl.dispatch(hl.dsp.layout("colresize +conf"))
	else
		hl.dispatch(hl.dsp.layout("togglesplit"))
	end
end)
-- Super +/-: column width -/+10% (scrolling) / window width -/+100px (dwindle).
hl.bind("SUPER + minus", function()
	if is_scrolling() then
		hl.dispatch(hl.dsp.layout("colresize -0.1"))
	else
		hl.dispatch(hl.dsp.window.resize({ x = -100, y = 0, relative = true }))
	end
end, { repeating = true })
hl.bind("SUPER + equal", function()
	if is_scrolling() then
		hl.dispatch(hl.dsp.layout("colresize +0.1"))
	else
		hl.dispatch(hl.dsp.window.resize({ x = 100, y = 0, relative = true }))
	end
end, { repeating = true })
-- Center focused column (scrolling) / window (dwindle).
hl.bind("SUPER + CTRL + C", function()
	if is_scrolling() then
		hl.dispatch(hl.dsp.layout("center"))
	else
		hl.dispatch(hl.dsp.window.center())
	end
end)
hl.bind("SUPER + Tab", function()
	hl.plugin.scrolloverview.overview("toggle all")
end, { submap_universal = true })
hl.bind("SUPER + O", function()
	hl.plugin.scrolloverview.overview("toggle all")
end, { submap_universal = true })
-- Super+.: emoji picker (Emote) at the cursor. `emote` on the running
-- daemon (autostarted above) creates a fresh picker window, placed by
-- the user_emote_cursor_float rule; selecting an emoji copies it and
-- Emote pastes via ydotool on Wayland (not installed: copy still works,
-- auto-paste needs `sudo pacman -S ydotool` + its daemon).
hl.bind("SUPER + period", function()
	hl.exec_cmd("emote")
end)
local cast_hidden = {}
local cast_state_file = cast_home .. ".cast-hidden-state.txt"
do
	local f = io.open(cast_state_file, "r")
	if f then
		for line in f:lines() do
			if line ~= "" then cast_hidden[line] = true end
		end
		f:close()
		local live = {}
		for _, w in ipairs(hl.get_windows()) do
			live[w.address] = true
		end
		for addr in pairs(cast_hidden) do
			if not live[addr] then cast_hidden[addr] = nil end
		end
	end
end
local function save_cast_state()
	local f = io.open(cast_state_file, "w")
	if not f then return end
	for addr in pairs(cast_hidden) do
		f:write(addr .. "\n")
	end
	f:close()
end
hl.bind("SUPER + P", function()
	local win = hl.get_active_window()
	if not win then return end
	local hidden = not cast_hidden[win.address]
	if hidden then
		cast_hidden[win.address] = true
	else
		cast_hidden[win.address] = nil
	end
	hl.dispatch(hl.dsp.window.set_prop({
		window = win,
		prop = "no_screen_share",
		value = hidden and "true" or "false",
	}))
	save_cast_state()
	hl.notification.create({
		text = (hidden and "Hidden from screen share: " or "Visible in screen share: ") .. (win.class or "window"),
		timeout = 2000,
	})
end)
-- === Pin window / DPMS (Super+Shift+P reassigned) ===
-- Stock Super+Shift+P was DPMS toggle; moved to Super+Ctrl+Shift+P.
-- Super+Shift+P now toggles pin: the window stays visible on all
-- workspaces of its current monitor (only that monitor).
pcall(hl.unbind, "SUPER + SHIFT + P")
hl.bind("SUPER + CTRL + SHIFT + P", hl.dsp.dpms({ action = "toggle" }))
-- Super+F11: toggle true fullscreen for the focused window (any app).
hl.bind("SUPER + F11", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
hl.bind("SUPER + SHIFT + P", function()
	local win = hl.get_active_window()
	if not win then return end
	local was_pinned = win.pinned
	if was_pinned then
		hl.dispatch(hl.dsp.window.pin({ action = "toggle" }))
	else
		-- Only floating windows can be pinned; float first if tiled.
		if not win.floating then
			hl.dispatch(hl.dsp.window.float({ action = "enable" }))
		end
		hl.dispatch(hl.dsp.window.pin({ action = "toggle" }))
	end
	hl.notification.create({
		text = (was_pinned and "Unpinned: " or "Pinned to monitor: ") .. (win.class or "window"),
		timeout = 1500,
	})
end)
-- === Numbered workspaces: isolated per-monitor slots (Niri-style) ===
-- Hyprland workspace ids are global, so each monitor owns a disjoint
-- range and both can have their own "workspace 2" simultaneously:
--   DP-1:      slots 1..9 -> ids 1..9
--   HDMI-A-1:  slots 1..9 -> ids 11..19
-- (rules in user.lua pin those ids to their monitors).
-- Super+N switches to slot N of the FOCUSED monitor only — creating
-- it there if needed — and never touches the other monitor: no
-- focus jump, no workspace pull/swap. Super+Shift+N sends the active
-- window to slot N of the focused monitor without following it.
-- Guard: if an id somehow lives on another monitor (created outside
-- these binds), do nothing instead of crossing monitors.
-- Unknown monitors fall back to range 1..9.
local slot_base = { ["DP-1"] = 0, ["HDMI-A-1"] = 10 }

local function slot_id(n)
	local mon = hl.get_active_monitor()
	if not mon then return nil, nil end
	return (slot_base[mon.name] or 0) + n, mon
end

local function slot_on_other_monitor(id, mon)
	local ws = hl.get_workspace(tostring(id))
	return ws ~= nil and ws.monitor ~= nil and ws.monitor.name ~= mon.name
end

local function goto_slot(n)
	local id, mon = slot_id(n)
	if not id or slot_on_other_monitor(id, mon) then return end
	hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
end

local function move_to_slot(n)
	local id, mon = slot_id(n)
	if not id or slot_on_other_monitor(id, mon) then return end
	hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), follow = false }))
end

for i = 1, 9 do
	pcall(hl.unbind, "SUPER + " .. i)
	pcall(hl.unbind, "SUPER + SHIFT + " .. i)
end
for i = 1, 9 do
	local n = i
	hl.bind("SUPER + " .. n, function() goto_slot(n) end)
	hl.bind("SUPER + SHIFT + " .. n, function() move_to_slot(n) end)
end
-- === Super+wheel: act on the monitor under the cursor ===
-- Stock DMS binds used focus({workspace="e+-1"}) relative to the
-- FOCUSED monitor, so with follow_mouse=0 scrolling over monitor 1
-- switched workspaces on monitor 2. These act on the cursor monitor:
-- Super+wheel switches that monitor's slot workspace (no focus
-- change anywhere), Super+Ctrl+wheel moves the window under the
-- cursor to that monitor's next/prev slot without following it.
pcall(hl.unbind, "SUPER + mouse_down")
pcall(hl.unbind, "SUPER + mouse_up")
pcall(hl.unbind, "SUPER + CTRL + mouse_down")
pcall(hl.unbind, "SUPER + CTRL + mouse_up")

local function slot_target(mon, dir)
	if not mon or not mon.active_workspace or not mon.active_workspace.id then return nil end
	local base = slot_base[mon.name] or 0
	local slot = mon.active_workspace.id - base
	local target = slot + dir
	if target < 1 or target > 9 then return nil end
	return tostring(base + target)
end

local function scroll_cursor_monitor(dir)
	local mon = hl.get_monitor_at_cursor() or hl.get_active_monitor()
	local id = slot_target(mon, dir)
	if id and mon then mon:set_workspace(id) end
end

local function window_at_cursor(mon)
	local pos = hl.get_cursor_pos()
	if not pos or not mon then return nil end
	local found = nil
	for _, w in ipairs(hl.get_windows()) do
		if w.at and w.size and w.workspace and mon.active_workspace
			and (w.workspace.id == mon.active_workspace.id or w.pinned) then
			local ax, ay = w.at.x, w.at.y
			local sx, sy = w.size.x or w.size.w, w.size.y or w.size.h
			if ax and sx and pos.x >= ax and pos.x < ax + sx and pos.y >= ay and pos.y < ay + sy then
				found = w
			end
		end
	end
	return found
end

local function move_cursor_window_slot(dir)
	local mon = hl.get_monitor_at_cursor() or hl.get_active_monitor()
	local win = window_at_cursor(mon) or hl.get_active_window()
	if not win or not win.workspace then return end
	local wmon = win.monitor or mon
	local base = slot_base[wmon.name] or 0
	local target = (win.workspace.id - base) + dir
	if target < 1 or target > 9 then return end
	hl.dispatch(hl.dsp.window.move({ window = win, workspace = tostring(base + target), follow = false }))
end

hl.bind("SUPER + mouse_down", function() scroll_cursor_monitor(1) end)
hl.bind("SUPER + mouse_up", function() scroll_cursor_monitor(-1) end)
hl.bind("SUPER + CTRL + mouse_down", function() move_cursor_window_slot(1) end)
hl.bind("SUPER + CTRL + mouse_up", function() move_cursor_window_slot(-1) end)

-- Super+Shift+wheel: navigate windows horizontally (focus left/right
-- between columns), like Super+Left/Right arrows and Super+H/L.
-- On scrolling workspaces use the layout's own focus message: it
-- moves within the workspace (wrapping at the tape ends per
-- scrolling.wrap_focus) and never crosses to another monitor —
-- unlike the generic focus dispatcher, which hops monitors at edges.
hl.bind("SUPER + SHIFT + mouse_down", function()
	if is_scrolling() then
		hl.dispatch(hl.dsp.layout("focus r"))
	else
		hl.dispatch(hl.dsp.focus({ direction = "r" }))
	end
end)
hl.bind("SUPER + SHIFT + mouse_up", function()
	if is_scrolling() then
		hl.dispatch(hl.dsp.layout("focus l"))
	else
		hl.dispatch(hl.dsp.focus({ direction = "l" }))
	end
end)
-- Relative workspace binds (Page_Up/Down, U/I and their move variants)
-- were global (e+-1/r+-1) and could jump monitors; make them step the
-- focused monitor's slot instead, like Super+1..9 and the wheel binds.
for _, key in ipairs({
	"SUPER + Page_Down", "SUPER + Page_Up", "SUPER + U", "SUPER + I",
	"SUPER + CTRL + down", "SUPER + CTRL + up", "SUPER + CTRL + U", "SUPER + CTRL + I",
	"SUPER + SHIFT + Page_Down", "SUPER + SHIFT + Page_Up",
	"SUPER + SHIFT + U", "SUPER + SHIFT + I",
}) do
	pcall(hl.unbind, key)
end

local function focused_slot_step(dir, move_window)
	local mon = hl.get_active_monitor()
	if not mon then return end
	local base = slot_base[mon.name] or 0
	local cur_slot
	if move_window then
		local win = hl.get_active_window()
		if not win or not win.workspace then return end
		cur_slot = win.workspace.id - base
	else
		if not mon.active_workspace then return end
		cur_slot = mon.active_workspace.id - base
	end
	local target = cur_slot + dir
	if target < 1 or target > 9 then return end
	local id = tostring(base + target)
	if move_window then
		hl.dispatch(hl.dsp.window.move({ workspace = id }))
	else
		mon:set_workspace(id)
	end
end

hl.bind("SUPER + Page_Down", function() focused_slot_step(1, false) end)
hl.bind("SUPER + Page_Up", function() focused_slot_step(-1, false) end)
hl.bind("SUPER + U", function() focused_slot_step(1, false) end)
hl.bind("SUPER + I", function() focused_slot_step(-1, false) end)
hl.bind("SUPER + CTRL + Page_Down", function() focused_slot_step(1, true) end)
hl.bind("SUPER + CTRL + Page_Up", function() focused_slot_step(-1, true) end)
hl.bind("SUPER + CTRL + down", function() focused_slot_step(1, true) end)
hl.bind("SUPER + CTRL + up", function() focused_slot_step(-1, true) end)
hl.bind("SUPER + CTRL + U", function() focused_slot_step(1, true) end)
hl.bind("SUPER + CTRL + I", function() focused_slot_step(-1, true) end)
hl.bind("SUPER + SHIFT + Page_Down", function() focused_slot_step(1, true) end)
hl.bind("SUPER + SHIFT + Page_Up", function() focused_slot_step(-1, true) end)
hl.bind("SUPER + SHIFT + U", function() focused_slot_step(1, true) end)
hl.bind("SUPER + SHIFT + I", function() focused_slot_step(-1, true) end)

-- Consume/expel (scrolling layout only): merge the focused window
-- into the previous/next column, or expel it to its own column when
-- it is not alone. No-op on dwindle workspaces.
hl.bind("SUPER + ALT + comma", function()
	if is_scrolling() then hl.dispatch(hl.dsp.layout("consume_or_expel prev")) end
end)
hl.bind("SUPER + ALT + period", function()
	if is_scrolling() then hl.dispatch(hl.dsp.layout("consume_or_expel next")) end
end)

-- Alt+Shift+Tab mirrors Alt+Tab (DMS overview). (bind lives in binds-user.lua)

-- === Touchpad gestures ===
-- Registered unconditionally: Hyprland gestures are global, so these
-- start working automatically when/if a touchpad is connected.
-- (The 3-finger swipe-up ScrollOverview gesture is registered with the
-- plugin in apply_scrolloverview_config above.)
hl.gesture({ fingers = 3, direction = "horizontal", action = "unset" }) -- remove DMS global workspace swipe
hl.gesture({ fingers = 3, direction = "left", action = "scroll_move" }) -- tape follows fingers (columns)
hl.gesture({ fingers = 3, direction = "right", action = "scroll_move" })
hl.gesture({
	fingers = 4,
	direction = "up",
	action = function() focused_slot_step(1, false) end, -- next slot on focused monitor
})
hl.gesture({
	fingers = 4,
	direction = "down",
	action = function() focused_slot_step(-1, false) end, -- previous slot
})
hl.gesture({ fingers = 2, direction = "pinch", action = "cursor_zoom", zoom_level = 1, mode = "live" })
