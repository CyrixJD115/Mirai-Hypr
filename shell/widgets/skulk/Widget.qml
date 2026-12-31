import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.core
import qs.parts
import qs.widgets
import "globe"

// The globe of the app Skulk (apps/skulk). The engine, skulkd, runs while
// somebody looks: this only listens to it.
Base {
    id: root
    implicitWidth: opt("size"); implicitHeight: opt("tall")
    property bool missing: false
    property string told: ""
    readonly property var layers: ({ mine: opt("mine"), tail: opt("tail"), routes: opt("world"), pings: opt("world"), outages: opt("world"), flow: opt("world"), cables: opt("cables"), clouds: opt("sky"), rain: opt("sky"), aurora: opt("sky"), quakes: opt("earth"), storms: opt("earth"), station: opt("earth"), lights: true })
    onLayersChanged: listen()
    function listen() {
        if (!engine.running) return
        const l = layers, set = ["routes", "pings", "cables", "quakes", "storms", "outages", "flow", "station"].filter(k => l[k])
        if (l.clouds) set.push("sky")
        store.ask({ ask: "layers", set: set })
    }
    actions: [
        { label: "Open Skulk", glyph: "open_in_new", run: () => Quickshell.execDetached(["sh", "-c", "PATH=\"$HOME/.local/bin:$PATH\" exec skulk"]) },
        { label: "Fly home", glyph: "home", enabled: !!store.home, run: () => { globe.chosen = ""; globe.spot = null; root.told = ""; if (store.home) globe.fly(store.home.lat, store.home.lon, 1) } },
        { label: root.opt("secret") ? "Show names" : "Hide names", glyph: "visibility_off", run: () => root.updateOption("secret", !root.opt("secret")) }
    ]
    Store {
        id: store
        secret: root.opt("secret")
        onSay: line => engine.write(line + "\n")
        onHappened: e => { if (e.level >= 2 && !secret) { root.told = e.text; forget.restart() } }
    }
    Timer { id: forget; interval: 15000; onTriggered: root.told = "" }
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
    Pulse { id: pulse; behind: root.still; onBeat: s => globe.step(s) }
    Globe {
        id: globe
        anchors.fill: parent; clip: true
        store: store; small: true; moving: Motion.allowed; font: Appearance.font.family.main; show: root.layers
        acc: root.tone; sec: Theme.peri; warm: Theme.amber; bad: Theme.rose; good: Theme.mint; ink: Theme.ink; fg: Theme.fg; glow: Settings.o.holoGlow
        labels: root.opt("labels"); map: root.opt("map") === "none" ? "" : root.opt("map"); spin: root.opt("spin") * 0.08
        // While the desktop is arranged, the wheel resizes and the pointer moves the widget.
        wheels: root.opt("zoom") && !(root.host?.arranging ?? false)
        enabled: !(root.host?.arranging ?? false)
        edge: 0.86
        property bool found: false
        Connections { target: store; function onNetChanged() { if (!globe.found && store.home) { globe.found = true; globe.fly(store.home.lat * 0.75, store.home.lon, 1) } } }
        onPicked: t => {
            forget.stop(); if (!t) return
            spot = null; chosen = ""
            if (t.kind === "place") {
                const h = t.place.list[0], more = t.place.list.length - 1
                chosen = h.ip || h.name
                root.told = [store.nameOf(h) + (more ? " and " + more + " more" : ""), store.spotOf(h), h.rtt ? Math.round(h.rtt) + " ms" : "", h.down + h.up > 0 ? "↓ " + store.rate(t.place.down) + " ↑ " + store.rate(t.place.up) : ""].filter(s => s).join("  ·  ")
            } else root.told = t.kind === "station" ? "Space station, " + Math.round(t.at[2]) + " km up" : t.kind === "flow" ? t.flow.name + ", " + t.flow.city + "  ·  " + store.bits(t.flow.bits) : t.kind === "outage" ? "Outage in " + t.outage.name : t.kind === "storm" ? t.storm.name : "Magnitude " + t.quake.mag + ", " + t.quake.place
        }
        onLooked: (lat, lon) => {
            forget.stop(); chosen = ""; spot = [lat, lon]; root.told = "…"
            store.ask({ ask: "here", lat: lat, lon: lon }, v => { if (spot && spot[0] === lat) root.told = [v.city + ", " + v.country, v.air ? Math.round(v.air.c) + "° " + store.sky_(v.air.code) : "", v.air ? new Date(Date.now() + v.air.shift * 1000).toISOString().slice(11, 16) : ""].filter(s => s).join("  ·  ") })
        }
    }
    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: globe.zoom > 1.12 ? 34 : 14 }
        spacing: 2
        Label { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, parent.width - 20); elide: Text.ElideRight; visible: text !== ""; textFormat: Text.PlainText; text: root.missing ? "Skulk is not installed: run apps/install.sh" : root.told; color: Theme.fg; font.pixelSize: 12 }
        Label { anchors.horizontalCenter: parent.horizontalCenter; visible: root.opt("words") && store.alive; text: "↓ " + store.rate(store.net.down) + "   ↑ " + store.rate(store.net.up) + "   " + store.hosts.filter(h => h.live).length + " links"; color: root.tone; font.pixelSize: 12 }
    }
}
