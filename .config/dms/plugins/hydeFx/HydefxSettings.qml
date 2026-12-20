import QtQuick
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "hydeFx"

    StyledText {
        width: parent.width
        text: "HyDE FX"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    StyledText {
        width: parent.width
        text: "Screen shaders and HyDE animation presets for Hyprland. Selections apply immediately and persist across reboots. Shader files live in ~/.config/hypr/shaders/ (drop in a .frag and it joins the Super+Alt+S cycle immediately; adding it to this dropdown means adding an option in HydefxSettings.qml), presets in ~/.config/hypr/animations/."
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    Rectangle {
        width: parent.width
        height: 1
        color: Theme.outline
        opacity: 0.3
    }

    ToggleSetting {
        settingKey: "shadersEnabled"
        label: "Enable screen shaders"
        description: "Master switch for the shaders feature. Off: turns the active shader off and blocks the dropdown below and Super+Alt+S cycling until re-enabled."
        defaultValue: true
    }

    SelectionSetting {
        settingKey: "shader"
        label: "Screen Shader"
        description: "Global screen shader (decoration.screen_shader). 'OLED Saver' is animated and disables damage tracking while active (higher GPU use). Changes via Super+Alt+S cycling or manual .shader-state edits sync back to this dropdown."
        defaultValue: "disable"
        options: [
            { label: "Off", value: "disable" },
            { label: "Blue Light Filter", value: "blue-light-filter" },
            { label: "Color Vision (simulation)", value: "color-vision" },
            { label: "Custom (combined effects)", value: "custom" },
            { label: "Grayscale", value: "grayscale" },
            { label: "Invert Colors", value: "invert-colors" },
            { label: "OLED Saver (animated)", value: "oled-saver" },
            { label: "Paper", value: "paper" },
            { label: "Vibrance", value: "vibrance" }
        ]
    }

    ToggleSetting {
        settingKey: "animationsEnabled"
        label: "Enable HyDE animation presets"
        description: "Master switch for HyDE presets. On (default): the selected preset below overrides the DMS Animations page (Style/Slowdown/Open-Movement-Workspace-Popups sliders) for the leaves it defines. Off: DMS Animations settings are fully in control and Super+Alt+A cycling is blocked."
        defaultValue: true
    }

    SelectionSetting {
        settingKey: "animation"
        label: "Animation Preset"
        description: "HyDE animation preset (windows/workspaces/fades). 'Default (DMS)' restores the DMS animation set, 'Disabled' turns all animations off. Note: workspace switching always uses your vertical slidevert default (user.lua), even with a preset active. Changes via Super+Alt+A cycling or manual .animation-state edits sync back to this dropdown."
        defaultValue: "end4"
        options: [
            { label: "Disabled (no animations)", value: "00-disable" },
            { label: "Default (DMS animations)", value: "01-default" },
            { label: "Classic", value: "classic" },
            { label: "Vertical Bounce (Diablo 1)", value: "diablo-1" },
            { label: "Popin Punch (Diablo 2)", value: "diablo-2" },
            { label: "Popin Soft (End4)", value: "end4" },
            { label: "Fast", value: "fast" },
            { label: "GNOME Spring", value: "gnome" },
            { label: "Smooth In/Out (JA)", value: "ja" },
            { label: "Lime Frenzy", value: "limefrenzy" },
            { label: "MacOS", value: "macos" },
            { label: "Smooth Slide (ME 1)", value: "me-1" },
            { label: "Elastic Slide (ME 2)", value: "me-2" },
            { label: "Minimal-2", value: "minimal-2" },
            { label: "Moving", value: "moving" },
            { label: "Optimized", value: "optimized" },
            { label: "Standard", value: "standard" },
            { label: "Vertical", value: "vertical" }
        ]
    }

    ToggleSetting {
        settingKey: "syncOnStart"
        label: "Apply selections on DMS start"
        description: "Re-apply the selections above whenever DMS starts. Turn off to let the keybind cycling (Super+Alt+S / Super+Alt+A) be the final word across restarts."
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "notificationsEnabled"
        label: "Show notifications on change"
        description: "Toast notification whenever a shader or animation preset changes (here, via keybind cycling, or on DMS start). Errors are always shown regardless."
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "overviewBlur"
        label: "Overview wallpaper blur"
        description: "Blur the ScrollOverview (Super+Tab) wallpaper background. Intensity follows Hyprland's global decoration.blur (passes/size). Applies immediately and rewrites the blur line in ~/.config/hypr/user.lua; manual edits there sync back to this toggle."
        defaultValue: false
    }

    Rectangle {
        width: parent.width
        height: 1
        color: Theme.outline
        opacity: 0.3
    }

    StyledText {
        width: parent.width
        text: "Shortcuts: Super+Alt+S / Super+Alt+Shift+S cycle shaders, Super+Alt+A cycles animation presets. Selections made there update the state files but not this page; this page is reconciled on DMS start when sync is on."
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }
}
