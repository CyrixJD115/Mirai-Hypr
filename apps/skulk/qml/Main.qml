import QtQuick
import QtQuick.Window
import "."
import "qrc:/globe"

Window {
    id: root
    readonly property var asked: String(options.size || "").split("x")
    width: +asked[0] || 1360; height: +asked[1] || 840; minimumWidth: 900; minimumHeight: 560
    visible: true; title: "Skulk"; color: Look.ink
    property string tab: "links"
    property var thing: null          // what the card at the right is about
    property var here: null
    property var way: null
    property bool tracing: false
    property string gone: ""
    property bool panels: true
    property var lastSpot: null
    property bool setup: false
    property var ask: null            // the settings of the engine
    property var line: []             // the last hour
    property var past: []
    property bool onlyRemote: false
    property var known: []
    property var relays: null
    property var layers: ({ mine: true, tail: true, routes: true, pings: true, cables: true, quakes: true, storms: true, outages: true, flow: true, station: true, clouds: true, rain: true, aurora: true, lights: true })
    readonly property var layerNames: [["mine", "Mine"], ["tail", "Tailnet"], ["routes", "Routes"], ["pings", "Pings"], ["cables", "Cables"], ["flow", "Exchanges"], ["outages", "Outages"], ["clouds", "Clouds"], ["rain", "Rain"], ["storms", "Storms"], ["quakes", "Quakes"], ["aurora", "Aurora"], ["station", "ISS"], ["lights", "Lights"]]

    function listen() {
        const l = root.layers, set = ["routes", "pings", "cables", "quakes", "storms", "outages", "flow", "station"].filter(k => l[k])
        if (l.clouds || l.rain || l.aurora) set.push("sky")
        store.ask({ ask: "layers", set: set })
    }
    function toggle(k) { layers = Object.assign({}, layers, { [k]: !layers[k] }); listen(); keep.restart() }
    function choose(h) {
        thing = { kind: "host", host: h }; way = null; here = null; setup = false
        globe.spot = null; globe.chosen = h.ip || h.name
        if (h.lat !== null && h.lat !== undefined) globe.fly(h.lat, h.lon, Math.max(globe.goal, 1.7))
    }
    function trace(ip) { tracing = true; way = null; store.ask({ ask: "trace", ip: ip }, v => { tracing = false; way = v }) }
    function look(lat, lon) { setup = false; thing = { kind: "here" }; here = null; way = null; globe.chosen = ""; globe.spot = lastSpot = [lat, lon]; store.ask({ ask: "here", lat: lat, lon: lon }, v => here = v) }
    function shut() { thing = null; setup = false; way = null; here = null; globe.chosen = ""; globe.spot = null }
    function readPast() { store.ask({ ask: "history", text: search.text, remote: onlyRemote }, v => past = v.list) }
    function set_(key, value) { store.ask({ ask: "set", key: key, value: value }, v => { if (!v.error) ask = v.all }) }
    onTabChanged: { if (tab === "past") { readPast(); store.ask({ ask: "known" }, v => known = v.list) } }
    onOnlyRemoteChanged: readPast()

    Store {
        id: store
        onSay: line => Native.say(line)
    }
    Connections {
        target: Native
        function onLine(text) {
            const v = JSON.parse(text)
            if (v.on === "look") Look.o = v
            else if (v.on === "gone") root.gone = v.why
            else if (v.on === "hello") {
                root.gone = ""; root.listen()
                store.ask({ ask: "settings" }, s => {
                    root.ask = Object.assign({ always: s.always }, s.all)
                    const w = s.all.view || {}
                    if (w.layers) { root.layers = Object.assign({}, root.layers, w.layers); root.listen() }
                    if (["light", "earth", ""].includes(w.map)) globe.map = w.map
                })
                store.ask({ ask: "events" }, e => store.events = e.list.slice().reverse().slice(0, 60))
                if (options.find) { search.text = options.find; search.accepted() }
            } else store.take(v)
        }
    }
    Component.onCompleted: Native.begin()
    Timer { id: keep; interval: 1200; onTriggered: root.set_("view", { layers: root.layers, map: globe.map }) }
    Timer { interval: 5000; repeat: true; running: store.alive; triggeredOnStart: true; onTriggered: { store.ask({ ask: "timeline" }, v => root.line = v.list); if (root.tab === "past" && root.visible) root.readPast() } }
    FrameAnimation {
        running: Look.moves && root.visible && root.visibility !== Window.Minimized
        property real rest: 0
        onTriggered: { rest += frameTime; if (rest + 0.002 >= 1 / Look.o.fps) { globe.step(rest); rest = 0 } }
    }
    Globe {
        id: globe
        property bool found: false
        anchors.fill: parent
        store: store; moving: Look.moves; glow: Look.o.glow; show: root.layers; font: Look.body
        acc: Look.accent; sec: Look.second; warm: Look.warm; bad: Look.danger; good: Look.good; ink: Look.ink; fg: Look.fg
        trace: root.way && !root.way.error ? root.way : null
        edge: 0.80
        focus: true
        onPicked: t => { if (!t) return; root.setup = false; root.here = null; root.way = null; spot = null; if (t.kind === "place" && t.place.list.length === 1) root.choose(t.place.list[0]); else { root.thing = t; chosen = t.kind === "place" ? t.place.list[0].ip || t.place.list[0].name : "" } }
        onLooked: (lat, lon) => root.look(lat, lon)
        // At first it turns to where you are.
        Connections { target: store; function onNetChanged() { if (!globe.found && store.home) { globe.found = true; globe.fly(store.home.lat * 0.75, store.home.lon, 1) } } }
        Keys.onPressed: e => {
            const s = 60 / radius
            if (e.key === Qt.Key_Left) lon0 -= s; else if (e.key === Qt.Key_Right) lon0 += s; else if (e.key === Qt.Key_Up) lat0 = Math.min(1.5, lat0 + s); else if (e.key === Qt.Key_Down) lat0 = Math.max(-1.5, lat0 - s)
            else if (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal) zoomBy(1.4); else if (e.key === Qt.Key_Minus) zoomBy(1 / 1.4)
            else if (e.key === Qt.Key_Home && store.home) fly(store.home.lat, store.home.lon, 1); else if (e.key === Qt.Key_Escape) root.shut()
            else if (e.key === Qt.Key_Slash) search.forceActiveFocus(); else if (e.key === Qt.Key_H) root.panels = !root.panels; else if (e.key === Qt.Key_S) store.secret = !store.secret
            else return
            idle = 0; e.accepted = true
        }
    }

    Rectangle { width: parent.width; height: 110; gradient: Gradient { GradientStop { position: 0; color: Qt.alpha(Look.ink, 0.88) } GradientStop { position: 0.5; color: Qt.alpha(Look.ink, 0.6) } GradientStop { position: 1; color: Qt.alpha(Look.ink, 0) } } }
    // --- top ------------------------------------------------------------------------
    Row {
        id: top
        x: 24; y: 18; height: 34; spacing: 18
        Words { title: true; text: "Skulk"; font.pixelSize: 22; font.weight: Font.Bold; font.letterSpacing: 5; anchors.verticalCenter: parent.verticalCenter }
        Words { anchors.verticalCenter: parent.verticalCenter; text: "↓ " + store.rate((store.past || store.net).down); font.pixelSize: 18; color: Look.accent; width: 100 }
        Words { anchors.verticalCenter: parent.verticalCenter; text: "↑ " + store.rate((store.past || store.net).up); font.pixelSize: 18; color: Look.warm; width: 100 }
        Words { anchors.verticalCenter: parent.verticalCenter; visible: root.width > 1150; text: "since start  ↓ " + store.size(store.net.sum[0]) + "  ↑ " + store.size(store.net.sum[1]); color: Look.dim }
    }
    Row {
        anchors { right: parent.right; rightMargin: 24 } y: 22; spacing: 8
        Rectangle {
            width: 230; height: 26; radius: 3; color: Qt.alpha(Look.accent, 0.06); border { width: 1; color: Qt.alpha(Look.accent, search.activeFocus ? 0.8 : 0.25) }
            TextInput {
                id: search
                anchors { fill: parent; leftMargin: 9; rightMargin: 9 } verticalAlignment: TextInput.AlignVCenter; clip: true
                color: Look.fg; font { family: Look.body; pixelSize: 14 } selectByMouse: true; selectionColor: Look.second
                Accessible.name: "Search a city, a site or an address"
                onTextChanged: { if (root.tab === "past") root.readPast(); found.list = [] }
                onAccepted: if (text.trim()) store.ask({ ask: "find", text: text }, v => { found.list = v.list; if (v.list.length) found.go(v.list[0]) })
                Keys.onEscapePressed: { text = ""; globe.forceActiveFocus() }
                Words { anchors.verticalCenter: parent.verticalCenter; visible: !search.text; text: "City, site or address"; color: Look.dim }
            }
        }
        Tap { text: "Hide names"; on: store.secret; tone: Look.warm; onTapped: { store.secret = !store.secret; root.shut() } }
        Tap { text: globe.map === "light" ? "Map: hologram" : globe.map === "earth" ? "Map: from space" : "Map: off"; onTapped: { globe.map = globe.map === "light" ? "earth" : globe.map === "earth" ? "" : "light"; keep.restart() } }
        Tap { text: "Setup"; on: root.setup; onTapped: { const s = !root.setup; root.shut(); root.setup = s } }
    }
    Panel {
        id: found
        property var list: []
        function go(f) { if (f.kind === "address") root.choose(Object.assign({ kind: "web", apps: [], ports: [], down: 0, up: 0, rx: 0, tx: 0, found: true }, f)); else { root.look(f.lat, f.lon); globe.fly(f.lat, f.lon, 14) } }
        visible: list.length > 1; anchors.right: parent.right; anchors.rightMargin: 24; y: 56; width: 330; height: Math.min(6, list.length) * 43 + 28; z: 5
        List { anchors.fill: parent; model: found.list; delegate: Row2 { required property var modelData; name: modelData.name; more: modelData.kind === "city" ? modelData.cc + ", " + modelData.people.toLocaleString(Qt.locale(), "f", 0) + " people" : (modelData.org || "") + ", " + modelData.city; onTapped: { found.go(modelData); found.list = [] } } }
    }

    // --- left: what this computer does -------------------------------------------------
    Panel {
        id: left
        visible: root.panels; x: 24; y: 66; width: 350; height: parent.height - 66 - 128
        Row {
            id: tabs; spacing: 6
            Repeater { model: [["links", "Links"], ["ports", "Ports"], ["tail", "Tailnet"], ["past", "Past"]]; Tap { required property var modelData; text: modelData[1]; width: 75; on: root.tab === modelData[0]; onTapped: root.tab = modelData[0] } }
        }
        Item {
            id: body
            anchors { fill: parent; topMargin: 36 }
            List {
                anchors { fill: parent; bottomMargin: 38 } visible: root.tab === "links"; empty: store.alive ? "Nothing is connected." : "Starting the engine…"
                model: store.hosts.filter(h => h.live !== false || h.rx + h.tx > 0)
                delegate: Row2 {
                    required property var modelData
                    readonly property var h: modelData
                    name: store.nameOf(h); more: [h.apps.join(", "), store.spotOf(h) || (h.kind === "lan" ? "your network" : ""), h.service].filter(s => s).join("  ·  ")
                    num: h.uncounted ? "UDP" : h.down + h.up > 0 ? "↓" + store.size(h.down) + " ↑" + store.size(h.up) : ""; num2: h.rtt ? Math.round(h.rtt) + " ms" : ""
                    tone: h.bad ? Look.danger : Look.kind(h.kind); dim: h.live === false; on: globe.chosen === h.ip; level: Math.min(1, Math.log(1 + h.down + h.up) / 16)
                    onTapped: root.choose(h)
                }
            }
            Words {
                visible: root.tab === "links"; anchors.bottom: parent.bottom; width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 12; color: Look.dim; elide: Text.ElideNone
                text: "Not in the list, because it is not TCP: ↓ " + store.rate(store.net.rest[0]) + " ↑ " + store.rate(store.net.rest[1]) + (store.net.deep ? "" : ". Deep capture tells whose it is.")
            }
            List {
                anchors { fill: parent; bottomMargin: 38 } visible: root.tab === "ports"; empty: "No port is open."
                model: store.net.ports
                delegate: Row2 {
                    required property var modelData
                    readonly property var p: modelData
                    name: p.port + " " + p.proto + (p.service ? "  " + p.service : ""); more: p.app || (p.system ? "a system service" : "another user's program")
                    num: ({ self: "only this computer", tailnet: "your tailnet", network: "your network", all: "every network" })[p.reach] || p.reach
                    tone: num === "every network" || num === "your network" ? Look.warm : num === "your tailnet" ? Look.good : Look.dim
                }
            }
            Words { visible: root.tab === "ports"; anchors.bottom: parent.bottom; width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 12; color: Look.dim; elide: Text.ElideNone; text: "Programs that wait for others to connect, and who can reach them. A firewall may still be in between." }
            List {
                anchors { fill: parent; bottomMargin: 38 } visible: root.tab === "tail"; empty: store.tail.running ? "No other computer is in your tailnet." : "Tailscale is not running."
                model: store.secret ? [] : store.tail.peers
                delegate: Row2 {
                    required property var modelData
                    readonly property var p: modelData
                    name: p.name; more: [p.os, store.spotOf(p), p.org].filter(s => s).join("  ·  ")
                    num: p.down + p.up > 0 ? "↓" + store.size(p.down) + " ↑" + store.size(p.up) : p.online ? "online" : "away"; num2: p.direct ? "direct" : p.online && p.active ? "by " + p.relay : p.relay || ""
                    tone: p.online ? Look.good : Look.dim; dim: !p.online; on: globe.chosen === p.ip
                    onTapped: root.choose(Object.assign({ kind: "tail", apps: [], ports: [] }, p))
                }
            }
            Tap { visible: root.tab === "tail"; anchors { bottom: parent.bottom; left: parent.left; right: parent.right } text: "Race the relays"; onTapped: { root.shut(); root.relays = null; root.thing = { kind: "relays" }; store.ask({ ask: "relays" }, v => root.relays = v.list) } }
            List {
                anchors { fill: parent; bottomMargin: 38 } visible: root.tab === "past"; empty: "Nothing yet."
                model: (root.onlyRemote ? root.known.filter(k => !root.past.some(p => p.ip === k.ip)).map(k => Object.assign({ ssh: true, apps: [], org: "in your SSH settings", rx: 0, tx: 0, remote: "out" }, k)) : []).concat(root.past)
                delegate: Row2 {
                    required property var modelData
                    readonly property var p: modelData
                    name: store.nameOf(p); more: [store.spotOf(p), p.apps.join(", ") || p.org].filter(s => s).join("  ·  ")
                    num: p.ssh ? "" : store.size(p.rx + p.tx); num2: p.ssh ? "" : new Date(p.last * 1000).toLocaleString(Qt.locale(), "d MMM HH:mm") + (p.visits > 1 ? "  ×" + p.visits : "")
                    tone: p.remote ? Look.warm : Look.accent; onTapped: root.choose(Object.assign({ kind: p.remote ? "remote" : "web", ports: [], down: 0, up: 0, found: true }, p))
                }
            }
            Row {
                visible: root.tab === "past"; anchors.bottom: parent.bottom; spacing: 6
                Tap { text: "Remoted into"; on: root.onlyRemote; tone: Look.warm; onTapped: root.onlyRemote = !root.onlyRemote }
                Tap { property bool sure: false; text: sure ? "Really forget it all?" : "Forget"; tone: Look.danger; onTapped: { if (sure) store.ask({ ask: "forget" }, () => root.readPast()); sure = !sure } }
            }
        }
    }

    // --- right: the world, or what was chosen ---------------------------------------------
    Panel {
        visible: root.panels; anchors { right: parent.right; rightMargin: 24 } y: 66; width: 310; height: parent.height - 66 - 128
        World { anchors.fill: parent; visible: !root.thing && !root.setup; store: store; onGo: (lat, lon) => { globe.fly(lat, lon, 2.4); globe.spot = [lat, lon] } }
        Details { anchors.fill: parent; visible: !!root.thing; app: root; store: store; globe: globe }
        Setup { anchors.fill: parent; visible: root.setup; app: root; store: store }
    }

    // --- below: the last hour, and what the globe shows ------------------------------------
    Panel {
        visible: root.panels; pad: 10; x: 24; anchors { bottom: parent.bottom; bottomMargin: 18 } width: parent.width - 48; height: 92
        tone: store.past ? Look.warm : Look.accent
        Graph {
            id: hour
            width: parent.width - back.width - 12; height: 40; downs: root.line.map(p => p[1]); ups: root.line.map(p => p[2])
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                function go(x) { const l = root.line; if (l.length < 2) return; const f = Math.max(0, Math.min(1, x / width)); hour.at = f; store.ask({ ask: "rewind", t: l[Math.round(f * (l.length - 1))][0] }, v => store.past = v) }
                onPressed: e => go(e.x)
                onPositionChanged: e => go(e.x)
            }
            Words { visible: root.line.length < 2; anchors.centerIn: parent; text: "Your last hour appears here. Click it to go back in time."; color: Look.dim }
        }
        Tap { id: back; anchors.right: parent.right; y: 7; width: 150; on: !!store.past; tone: store.past ? Look.warm : Look.accent; text: store.past ? new Date(store.past.t * 1000).toLocaleTimeString(Qt.locale(), "HH:mm:ss") + "  back to now" : "Live"; onTapped: { store.past = null; hour.at = -1 } }
        Row {
            anchors.bottom: parent.bottom; spacing: 5
            Repeater { model: root.layerNames; Tap { required property var modelData; text: modelData[1]; implicitHeight: 23; width: Math.min(implicitWidth, (root.width - 68) / 14 - 5); on: root.layers[modelData[0]]; onTapped: root.toggle(modelData[0]) } }
        }
    }
    Words { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 122 } visible: root.gone !== ""; text: root.gone + " Trying again…"; color: Look.danger; font.pixelSize: 16 }
}
