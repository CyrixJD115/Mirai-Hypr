import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import qs
import qs.core
import qs.services
import qs.modules.common

// Small tools, those that were picked.
BitPart {
    id: root
    ownInput: true
    readonly property var names: ["snip", "record", "picker", "keyboard", "mic", "dark", "power"].filter(n => opt(n))
    readonly property real size: Math.round(Math.min(host.thick * 0.6, 18 * unit))
    readonly property bool muted: Pipewire.defaultAudioSource?.audio?.muted ?? false
    readonly property int power: PowerProfiles.profile
    wanted: names.length > 0
    implicitWidth: tools.implicitWidth
    implicitHeight: tools.implicitHeight
    function about(name) {
        switch (name) {
        case "snip": return ["screenshot_region", "Picture of a part of the screen"];
        case "record": return Paw.filming ? ["stop_circle", "End the film", true, true] : ["videocam", "Record a part of the screen"];
        case "picker": return ["colorize", "Pick a colour"];
        case "keyboard": return ["keyboard", "Keyboard on the screen", GlobalStates.oskOpen];
        case "mic": return [muted ? "mic_off" : "mic", muted ? "Microphone is off" : "Microphone is on", false, muted];
        case "dark": return [Appearance.m3colors.darkmode ? "light_mode" : "dark_mode", Appearance.m3colors.darkmode ? "Go light" : "Go dark"];
        case "power": return power === PowerProfile.PowerSaver ? ["energy_savings_leaf", "Saving power"] : power === PowerProfile.Performance ? ["local_fire_department", "Full power", true] : ["airwave", "Balanced power"];
        }
        return ["", ""];
    }
    function act(name) {
        switch (name) {
        case "snip": Quickshell.execDetached(["qs", "-p", Quickshell.shellPath(""), "ipc", "call", "region", "screenshot"]); break;
        case "record": if (Paw.filming) Paw.stop(); else Paw.record(null, false); break;
        case "picker": Quickshell.execDetached(["hyprpicker", "-a"]); break;
        case "keyboard": GlobalStates.oskOpen = !GlobalStates.oskOpen; break;
        case "mic": Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_SOURCE@", "toggle"]); break;
        case "dark": Quickshell.execDetached(["bash", "-c", `${Directories.wallpaperSwitchScriptPath} --mode ${Appearance.m3colors.darkmode ? "light" : "dark"} --noswitch`]); break;
        case "power": {
            const all = [PowerProfile.PowerSaver, PowerProfile.Balanced].concat(PowerProfiles.hasPerformanceProfile ? [PowerProfile.Performance] : []);
            PowerProfiles.profile = all[(all.indexOf(power) + 1) % all.length];
        }
        }
    }
    PwObjectTracker { objects: root.opt("mic") ? [Pipewire.defaultAudioSource] : [] }
    Grid {
        id: tools
        anchors.centerIn: parent
        // As many beside each other as the panel is wide.
        readonly property int across: Math.max(1, Math.floor((root.host.thick - 4) / (root.size * 1.6 + 2)))
        columns: root.vertical ? Math.min(across, root.names.length) : Math.ceil(root.names.length / across)
        spacing: 2
        Repeater {
            model: ScriptModel { values: root.names }
            BitButton {
                required property string modelData
                readonly property var it: root.about(modelData)
                host: root.host; size: root.size; tone: root.tone
                symbol: it[0]; tip: it[1]; on: it[2] ?? false; alarm: it[3] ?? false
                onAct: root.act(modelData)
            }
        }
    }
}
