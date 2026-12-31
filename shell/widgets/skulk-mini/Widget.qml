import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.core
import qs.parts
import qs.widgets
import "../skulk/globe"

// Skulk without all the rest: the globe, your connections, your tailnet and
// the live net. The same engine (skulkd) as the widget and the app Skulk.
Base {
    id: root
    implicitWidth: opt("size"); implicitHeight: opt("size") + (opt("words") ? 40 : 0)
    property bool missing: false
    readonly property var layers: ({ mine: opt("mine"), tail: opt("tail"), routes: opt("world"), pings: opt("world"), lights: true })
    onLayersChanged: listen()
    function listen() { if (engine.running) store.ask({ ask: "layers", set: opt("world") ? ["routes", "pings"] : [] }) }
    actions: [
        { label: "Open Skulk", glyph: "open_in_new", run: () => Quickshell.execDetached(["sh", "-c", "PATH=\"$HOME/.local/bin:$PATH\" exec skulk"]) },
        { label: root.opt("secret") ? "Show names" : "Hide names", glyph: "visibility_off", run: () => root.updateOption("secret", !root.opt("secret")) }
    ]
    Store { id: store; secret: root.opt("secret"); onSay: line => engine.write(line + "\n") }
    Process {
        id: engine
        running: root.seen && !root.missing
        stdinEnabled: true
        command: ["sh", "-c", "PATH=\"$HOME/.local/bin:$PATH\"; command -v skulkd >/dev/null || exit 127; exec skulkd feed"]
        stdout: SplitParser { onRead: line => store.text(line) }
        onStarted: root.listen()
        onExited: code => { store.alive = false; if (code === 127) root.missing = true; else if (root.seen) again.start() }
    }
    Timer { id: again; interval: 4000; onTriggered: engine.running = Qt.binding(() => root.seen && !root.missing) }
    Pulse { behind: root.still; onBeat: s => globe.step(s) }
    MiniGlobe {
        id: globe
        width: root.width; height: root.width
        store: store; moving: Motion.allowed; font: Appearance.font.family.main; show: root.layers; titles: root.opt("names"); spin: root.opt("spin") * 0.08
        acc: root.tone; sec: Theme.peri; warm: Theme.amber; bad: Theme.rose; good: Theme.mint; ink: Theme.ink; fg: Theme.fg
        wheels: !(root.host?.arranging ?? false); enabled: wheels
    }
    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        spacing: 2
        Label { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, parent.width); elide: Text.ElideRight; visible: text !== ""; textFormat: Text.PlainText; text: root.missing ? "Skulk is not installed: run apps/install.sh" : globe.told; color: Theme.fg; font.pixelSize: 12 }
        Label { anchors.horizontalCenter: parent.horizontalCenter; visible: root.opt("words") && store.alive; text: "↓ " + store.rate(store.net.down) + "   ↑ " + store.rate(store.net.up); color: root.tone; font.pixelSize: 12 }
    }
}
