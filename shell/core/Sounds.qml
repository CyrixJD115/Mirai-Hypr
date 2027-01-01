pragma Singleton
import QtQuick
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
    property var made: ({}) // what sounds now, by its name
    Connections {
        target: root.o
        function onSoundSetChanged() {
            for (const one of Object.values(root.made)) one.cancel()
            root.last = ({})
        }
    }
    // It comes with PipeWire.
    property bool able: true
    Process { running: !root.muted; command: ["sh", "-c", "command -v pw-play"]; stdout: StdioCollector {} onExited: code => root.able = code === 0 }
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
        const before = made[name]
        if (before && !preview && groups[name] !== "Buttons") return
        before?.cancel()
        if (able) made[name] = voice.createObject(root, { name, preview })
    }
    // A program for each sound, and not Qt's SoundEffect: in Qt 6.12.1 one that ends may be let go by
    // another thread, and then the shell hangs for good (QTBUG-152329). There is no sound in the tests,
    // so they never showed it.
    Component {
        id: voice
        Process {
            id: one
            required property string name
            property bool preview: false
            property bool over: false
            // One of the user's own, the set's, or ours: the first that there is.
            property var files: [...(root.theirs.includes(name + ".wav") ? [Quickshell.env("HOME") + "/.config/furarchy/sounds"] : []), root.folder(root.o.soundSet), root.folder("drone")].map(f => f + "/" + name + ".wav")
            property int at: 0
            readonly property real volume: preview || root.o["sounds" + root.groups[name]] ? root.gain(name) : 0
            onVolumeChanged: if (volume <= 0) cancel()
            running: true
            command: ["pw-play", "--latency", "40ms", "-P", "{ application.name = quickshell, media.role = event }", "--volume", volume.toFixed(3), files[at]]
            function forget() { if (root.made[name] === one) delete root.made[name] }
            function cancel() { over = true; forget(); running = false }
            onExited: code => {
                if (!over && code !== 0 && at + 1 < files.length) { at++; running = true; return }
                forget()
                one.destroy()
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
