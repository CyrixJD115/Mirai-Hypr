pragma Singleton
import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs

// The sounds of the desktop: `Sounds.play("panel-open")`. The sets are made by
// assets/sounds/make.py, others lie in
// ~/.local/share/furarchy/sounds/NAME; a file of the same name in ~/.config/furarchy/sounds
// is used instead of ours.
Singleton {
    id: root
    readonly property var o: Settings.o
    readonly property var groups: ({ open: "Windows", close: "Windows", workspace: "Windows", "panel-open": "Panels", "panel-close": "Panels", "menu-open": "Menus", "menu-close": "Menus",
        press: "Buttons", on: "Buttons", off: "Buttons", hover: "Hover", start: "Login", lock: "Login", unlock: "Login", note: "Alerts", alarm: "Alerts", plug: "Alerts", unplug: "Alerts" })
    property var theirs: [] // files of the user's own
    Process { running: true; command: ["ls", Quickshell.env("HOME") + "/.config/furarchy/sounds"]; stdout: StdioCollector { onStreamFinished: root.theirs = text.split("\n") } stderr: StdioCollector {} }
    readonly property string packs: Quickshell.env("HOME") + "/.local/share/furarchy/sounds/"
    readonly property var built: ["drone", "servo", "pulse", "sweep"]
    function folder(set) { return built.includes(set) ? Quickshell.shellPath("assets/sounds/" + set) : ["", "hologram", "glass", "deep"].includes(set) ? folder("drone") : packs + set }
    readonly property bool muted: Quickshell.env("FURARCHY_QUIET") === "1"
    property var last: ({})
    property var made: ({})
    // At most one loaded effect per event. Drop the previous pack on switch
    // so late loads cannot start it, and missing-file fallbacks reset.
    Connections {
        target: root.o
        function onSoundSetChanged() {
            for (const one of Object.values(root.made)) { one.cancel(); one.destroy() }
            root.made = ({})
            root.last = ({})
        }
    }
    function gain(name) {
        const group = groups[name]
        if (typeof group !== "string" || !o.sounds || (Motion.game && o.soundsGames)) return 0
        const level = Math.max(0, Math.min(1, o.soundVolume))
        return Math.pow(level, 0.6) * Math.max(0, Math.min(1, o["soundVolume" + group]))
    }
    function play(name, preview = false) {
        if (!gain(name) || (!preview && !o["sounds" + groups[name]])) return
        const now = Date.now()
        const delay = name === "hover" ? 145 : groups[name] === "Buttons" ? 75 : 155
        if (!preview && now - (last[name] ?? 0) < delay) return
        last[name] = now
        if (muted) { console.info("sound:", name); return }
        // A quick reversal supersedes the pending attack and the old tail.
        const pair = {"panel-open": "panel-close", "panel-close": "panel-open",
            "menu-open": "menu-close", "menu-close": "menu-open", on: "off", off: "on",
            lock: "unlock", unlock: "lock", plug: "unplug", unplug: "plug"}
        made[pair[name]]?.cancel()
        if (!made[name]) made[name] = effect.createObject(root, { name })
        made[name].start(preview)
    }
    Component {
        id: effect
        SoundEffect {
            id: one
            required property string name
            property bool preview: false
            property double due: 0
            property bool spare: false
            property bool own: root.theirs.includes(name + ".wav")
            source: own ? "file://" + Quickshell.env("HOME") + "/.config/furarchy/sounds/" + name + ".wav"
                : "file://" + root.folder(spare ? "drone" : root.o.soundSet) + "/" + name + ".wav"
            volume: preview || root.o["sounds" + root.groups[name]] ? root.gain(name) : 0
            onVolumeChanged: if (volume <= 0) cancel()
            function cancel() {
                due = 0
                if (playing) stop()
            }
            function start(sample) {
                preview = sample
                if (status === SoundEffect.Ready) {
                    if (!playing || sample || root.groups[name] === "Buttons") play()
                } else due = Date.now() + (sample ? 1500 : 300)
            }
            onStatusChanged: {
                if (status === SoundEffect.Error && own) own = false
                else if (status === SoundEffect.Error && !spare) spare = true
                else if (status === SoundEffect.Ready && due) {
                    if (Date.now() < due && volume > 0) play()
                    due = 0
                }
            }
        }
    }
    Connections {
        target: Hyprland
        enabled: root.o.sounds && Ui.awake
        function onRawEvent(event) {
            if (event.name === "openwindow") root.play("open")
            else if (event.name === "closewindow") root.play("close")
            else if (event.name === "workspacev2") root.play("workspace")
        }
    }
    Connections { target: GlobalStates; function onScreenLockedChanged() { root.play(GlobalStates.screenLocked ? "lock" : "unlock") } }
    function begin() { Ambience.begin() } // makes it start listening
}
