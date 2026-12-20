import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Modules.Plugins
import qs.Services

// Applies the shader/animation selections made in this plugin's
// settings page by delegating to the switcher scripts in
// ~/.config/hypr (the same scripts the Super+Alt+S / Super+Alt+A
// keybinds use). Those scripts own the state files
// (.shader-state / .animation-state) that Hyprland reads on load.
PluginComponent {
    id: root

    pluginId: "hydeFx"
    pluginService: PluginService

    readonly property string scriptsDir: Quickshell.env("HOME") + "/.config/hypr"

    property string shaderSel: (pluginData && pluginData.shader) ? pluginData.shader : "disable"
    property string animSel: (pluginData && pluginData.animation) ? pluginData.animation : "end4"
    property bool syncOnStart: !(pluginData && pluginData.syncOnStart === false)
    // Master switch for the shaders feature (default on). shader.sh
    // mirrors it in ~/.config/hypr/.shaders-disabled so the keybind
    // cycle respects it too.
    property bool shadersEnabled: !(pluginData && pluginData.shadersEnabled === false)
    // Master switch for HyDE animation presets (default on). Off hands
    // animation control back to the DMS Animations settings page and
    // blocks Super+Alt+A preset cycling (mirrored in
    // ~/.config/hypr/.animations-disabled by animation.sh).
    property bool animationsEnabled: !(pluginData && pluginData.animationsEnabled === false)
    // Toast notifications on shader/animation changes (default on).
    // Off mirrors into ~/.config/hypr/.notifications-disabled, which
    // the switcher scripts check so keybind cycles stay quiet too.
    // Errors are always shown regardless.
    property bool notificationsEnabled: !(pluginData && pluginData.notificationsEnabled === false)
    // ScrollOverview wallpaper blur (default off = sharp wallpaper).
    // Applied live via hyprctl eval; intensity itself is Hyprland's
    // global decoration.blur (passes/size), not per-plugin.
    property bool overviewBlur: (pluginData && pluginData.overviewBlur === true)

    function applyShader(value, quiet) {
        if (!value)
            return;
        var args = [scriptsDir + "/shader.sh"];
        if (quiet || !notificationsEnabled)
            args.push("--quiet");
        args.push(value);
        Quickshell.execDetached(args);
    }

    function applyAnimation(value, quiet) {
        if (!value)
            return;
        var args = [scriptsDir + "/animation.sh"];
        if (quiet || !notificationsEnabled)
            args.push("--quiet");
        args.push(value);
        Quickshell.execDetached(args);
    }

    onShadersEnabledChanged: {
        if (shadersEnabled) {
            Quickshell.execDetached([scriptsDir + "/shader.sh", "enable-feature"]);
            applyShader(shaderSel, false);
        } else {
            // Touches the feature flag and turns the active shader off.
            Quickshell.execDetached([scriptsDir + "/shader.sh", "disable-feature"]);
        }
    }

    onShaderSelChanged: {
        if (shadersEnabled)
            applyShader(shaderSel, false);
    }
    onAnimationsEnabledChanged: {
        if (animationsEnabled) {
            Quickshell.execDetached([scriptsDir + "/animation.sh", "enable-feature"]);
        } else {
            // Touches the feature flag and restores DMS animations.
            Quickshell.execDetached([scriptsDir + "/animation.sh", "disable-feature"]);
        }
    }

    onAnimSelChanged: {
        if (animationsEnabled)
            applyAnimation(animSel, false);
    }

    function applyOverviewBlur() {
        // Rewrites the blur line in user.lua and applies it live.
        Quickshell.execDetached([scriptsDir + "/set-overview-blur.sh", overviewBlur ? "true" : "false"]);
    }

    // Two-way sync via polling: switcher-script state files and the
    // user.lua blur line are the on-disk source for keybind/manual
    // changes; poll them and push any difference into the plugin
    // settings (handlers then re-apply, converging idempotently).
    // (FileView watchChanges did not fire reliably for external writes
    // in this Quickshell build, hence polling.)
    property Timer statePoller: Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: {
            if (!root.statePollProcess.running)
                root.statePollProcess.running = true;
        }
    }

    property Process statePollProcess: Process {
        command: ["sh", "-c",
            "echo ===shader; cat " + root.scriptsDir + "/.shader-state 2>/dev/null; "
            + "echo ===anim; cat " + root.scriptsDir + "/.animation-state 2>/dev/null; "
            + "echo ===blur; grep -m1 -E '^[[:space:]]*blur = ' " + root.scriptsDir + "/user.lua; "
            + "echo ===flags; for f in .shaders-disabled .animations-disabled .notifications-disabled; do [ -f " + root.scriptsDir + "/$f ] && echo $f; done"]
        stdout: StdioCollector {
            onStreamFinished: root.parsePollResult(text)
        }
    }

    function parsePollResult(out) {
        var sections = {};
        var cur = "";
        var lines = (out || "").split("\n");
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i];
            if (line.indexOf("===") === 0) {
                cur = line.substring(3).trim();
                sections[cur] = [];
            } else if (cur) {
                sections[cur].push(line);
            }
        }
        var shader = ((sections["shader"] || [])[0] || "").trim();
        if (shader && shader !== root.shaderSel)
            root.syncSetting("shader", shader);
        var anim = ((sections["anim"] || [])[0] || "").trim();
        if (anim && anim !== root.animSel)
            root.syncSetting("animation", anim);
        var blurLine = ((sections["blur"] || [])[0] || "");
        var bm = blurLine.match(/blur\s*=\s*(true|false)/);
        if (bm) {
            var fileBlur = (bm[1] === "true");
            if (fileBlur !== root.overviewBlur)
                root.syncSetting("overviewBlur", fileBlur);
        }
        var flags = (sections["flags"] || []).join("\n");
        var sOn = flags.indexOf(".shaders-disabled") < 0;
        if (sOn !== root.shadersEnabled)
            root.syncSetting("shadersEnabled", sOn);
        var aOn = flags.indexOf(".animations-disabled") < 0;
        if (aOn !== root.animationsEnabled)
            root.syncSetting("animationsEnabled", aOn);
        var nOn = flags.indexOf(".notifications-disabled") < 0;
        if (nOn !== root.notificationsEnabled)
            root.syncSetting("notificationsEnabled", nOn);
    }

    onOverviewBlurChanged: applyOverviewBlur()

    // Reverse sync (state/flag files -> settings) is handled by the
    // poller above; differs-guards there absorb our own applies.
    function syncSetting(key, value) {
        if (pluginService && pluginService.savePluginData)
            pluginService.savePluginData(pluginId, key, value);
    }

    onNotificationsEnabledChanged: {
        var flag = scriptsDir + "/.notifications-disabled";
        if (notificationsEnabled)
            Quickshell.execDetached(["rm", "-f", flag]);
        else
            Quickshell.execDetached(["touch", flag]);
    }

    // On DMS start, reconcile Hyprland state with the selections
    // stored here (quiet: no notifications). Keybind cycling in the
    // meantime is overridden by this on the next DMS restart unless
    // "Apply selections on DMS start" is turned off below.
    Component.onCompleted: {
        // Keep the scripts' flag file in sync with the setting itself
        // (independent of syncOnStart, which only gates applying selections).
        var nflag = scriptsDir + "/.notifications-disabled";
        if (notificationsEnabled)
            Quickshell.execDetached(["rm", "-f", nflag]);
        else
            Quickshell.execDetached(["touch", nflag]);
        if (!syncOnStart)
            return;
        applyOverviewBlur();
        if (shadersEnabled)
            applyShader(shaderSel, true);
        else
            Quickshell.execDetached([scriptsDir + "/shader.sh", "--quiet", "disable-feature"]);
        if (animationsEnabled)
            applyAnimation(animSel, true);
        else
            Quickshell.execDetached([scriptsDir + "/animation.sh", "--quiet", "disable-feature"]);
    }
}
