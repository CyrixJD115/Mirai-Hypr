import QtQuick
import "."

// The card of one thing: a connection, a computer, a place, a quake…
Flickable {
    id: root
    required property var app
    required property var store
    required property var globe
    readonly property var k: app.thing || ({})
    readonly property var h: { const c = k.host; return c ? store.hosts.find(x => x.ip === c.ip) || Object.assign({ kind: "tail", apps: [], ports: [] }, store.tail.peers.find(x => x.ip === c.ip) || c) : null }
    property var pinged: null
    onKChanged: { pinged = null; contentY = 0 }
    contentHeight: all.height; clip: true; boundsBehavior: Flickable.StopAtBounds
    readonly property var facts: {
        const s = store, f = []
        if (h) {
            if (h.ip) f.push(["Address", s.addressOf(h)])
            f.push(["Where", s.spotOf(h) || "unknown"])
            if (h.by === "relay") f.push(["", "Only a relay is known: this is the relay's place."])
            if (h.org) f.push(["Belongs to", h.org + (h.asn ? "  AS" + h.asn : "")])
            if (h.apps.length) f.push(["Used by", h.apps.join(", ")])
            if (h.ports.length) f.push(["Port", h.ports.join(", ") + (h.service ? "  " + h.service : "")])
            if (h.in) f.push(["Direction", "It connected to you"])
            if (h.os) f.push(["Runs", h.os])
            if (h.online !== undefined) f.push(["Way", h.direct ? "direct" : h.relay ? "by the relay in " + h.relay : ""])
            if (h.uncounted) f.push(["Traffic", "UDP: only deep capture can count it"])
            else if (h.rx !== undefined && !h.found) { f.push(["Now", "↓ " + s.rate(h.down) + "  ↑ " + s.rate(h.up)]); f.push(["In total", "↓ " + s.size(h.rx) + "  ↑ " + s.size(h.tx)]) }
            if (h.best) f.push(["Answers in", Math.round(h.best) + " ms at best"])
            if (h.best && h.far) f.push(["Light needs", (h.far / 100).toFixed(0) + " ms there and back"])
            if (h.lie) f.push(["!", "It answers faster than light could from there. It is really much closer: a copy near you."])
            if (h.flag) f.push(["!", (h.bad ? "On a list of dangerous addresses: " : "Known as: ") + h.flag])
        } else if (k.kind === "station") f.push(["Height", Math.round(k.at[2]) + " km"], ["Speed", "about 27,600 km/h"], ["Over", Math.abs(k.at[0]).toFixed(1) + (k.at[0] < 0 ? "° S, " : "° N, ") + Math.abs(k.at[1]).toFixed(1) + (k.at[1] < 0 ? "° W" : "° E")])
        else if (k.kind === "flow") f.push(["City", k.flow.city], ["Now", s.bits(k.flow.bits)], ["Usually", s.bits(k.flow.usual)], ["Most", s.bits(k.flow.most)])
        else if (k.kind === "outage") f.push(["Since", new Date(k.outage.since * 1000).toLocaleString(Qt.locale(), "d MMM HH:mm")], ["Seen by", k.outage.by === "bgp" ? "routes that vanished" : "computers that stopped answering"], ["Source", "IODA, Georgia Tech"])
        else if (k.kind === "quake") { f.push(["Strength", k.quake.mag], ["Depth", Math.round(k.quake.deep) + " km"], ["When", new Date(k.quake.t * 1000).toLocaleString(Qt.locale(), "d MMM HH:mm")]); if (k.quake.cable) f.push(["Cable near", typeof k.quake.cable === "string" ? k.quake.cable : k.quake.cable.name || k.quake.cable[0]]) }
        else if (k.kind === "storm") { f.push(["Since", k.storm.date.slice(0, 10)]); if (k.storm.wind) f.push(["Wind", k.storm.wind + " " + k.storm.unit]) }
        else if (k.kind === "here" && app.here) {
            const p = app.here
            f.push(["Nearest city", p.city + ", " + p.country], ["People", p.people.toLocaleString(Qt.locale(), "f", 0)])
            if (p.km > 1) f.push(["Away from it", Math.round(p.km) + " km"])
            if (p.air) f.push(["Weather", Math.round(p.air.c) + " °C, " + s.sky_(p.air.code)], ["Wind", Math.round(p.air.wind) + " km/h"], ["Humidity", p.air.wet + " %"], ["Time there", new Date(Date.now() + p.air.shift * 1000).toISOString().slice(11, 16)])
            if (p.far) f.push(["From you", Math.round(p.far).toLocaleString(Qt.locale(), "f", 0) + " km, " + Math.ceil(p.far / 100) + " ms by light"])
            if (p.cable) f.push(["Sea cable", p.cable + (p.cableKm ? ", " + Math.round(p.cableKm) + " km" : "")])
        }
        return f
    }
    Column {
        id: all
        width: root.width; spacing: 7
        Item { width: parent.width; height: 30
            Words { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60; font.pixelSize: 19; font.weight: Font.Bold; text: root.h ? root.store.nameOf(root.h) : ({ place: root.k.place ? root.k.place.list.length + " in " + (root.k.place.list[0].city || "one place") : "", station: "Space station", flow: root.k.flow ? root.k.flow.name : "", outage: root.k.outage ? root.k.outage.name : "", quake: root.k.quake ? root.k.quake.place : "", storm: root.k.storm ? root.k.storm.name : "", here: root.app.here ? root.app.here.city : "Looking…", relays: "Tailscale relays" })[root.k.kind] || "" }
            Tap { anchors.right: parent.right; text: "Close"; onTapped: root.app.shut() }
        }
        Repeater {
            model: root.facts
            Item {
                required property var modelData
                width: all.width; height: v.height
                Words { text: modelData[0] === "!" ? "" : modelData[0]; color: Look.dim; font.pixelSize: 13 }
                Words { id: v; x: modelData[0] === "!" ? 0 : 96; width: parent.width - x; wrapMode: Text.Wrap; elide: Text.ElideNone; text: modelData[1]; color: modelData[0] === "!" ? Look.warm : Look.fg }
            }
        }
        Repeater { model: root.k.kind === "place" ? root.k.place.list : []; Row2 { required property var modelData; width: all.width; name: root.store.nameOf(modelData); more: (modelData.apps || []).join(", ") || modelData.org || ""; tone: Look.kind(modelData.os !== undefined ? "tail" : modelData.kind); onTapped: root.app.choose(modelData) } }
        Repeater { model: root.k.kind === "relays" ? root.app.relays || [] : []; Row2 { required property var modelData; required property int index; width: all.width; height: 34; name: (index + 1) + ".  " + modelData.name; num: modelData.ms ? modelData.ms.toFixed(1) + " ms" : "–"; tone: index === 0 ? Look.good : Look.accent; level: modelData.ms ? Math.min(1, modelData.ms / 350) : 0; onTapped: root.globe.fly(modelData.lat, modelData.lon, 2) } }
        Words { visible: root.k.kind === "relays" && !root.app.relays; text: "They are running…"; color: Look.dim }
        Row {
            visible: !!root.h && !!root.h.ip; spacing: 6
            Tap { text: root.app.tracing ? "Tracing…" : "Trace the way"; enabled: !root.app.tracing; onTapped: root.app.trace(root.h.ip) }
            Tap { visible: !!root.h && root.h.kind === "tail"; text: "Ping"; onTapped: { root.pinged = { wait: true }; root.store.ask({ ask: "ping", ip: root.h.ip }, v => root.pinged = v) } }
            Tap { visible: !root.store.secret; text: "Copy"; onTapped: Native.copy(root.h.ip) }
        }
        Words { width: parent.width; visible: !!root.pinged; wrapMode: Text.WordWrap; elide: Text.ElideNone; text: !root.pinged ? "" : root.pinged.wait ? "…" : root.pinged.error ? root.pinged.error : Math.round(root.pinged.ms) + " ms  " + root.pinged.way }
        Words { width: parent.width; visible: !!root.app.way && (root.app.way.hidden || !!root.app.way.error); wrapMode: Text.WordWrap; elide: Text.ElideNone; color: Look.warm; text: root.app.way ? root.app.way.error || "Your provider lets no router answer. The way is dark behind its door." : "" }
        Repeater {
            model: root.app.way && root.app.way.hops ? root.app.way.hops : []
            Row2 {
                required property var modelData
                width: all.width; name: modelData.n + ".  " + (modelData.ip ? root.store.secret ? "•••" : modelData.name || modelData.ip : "no answer")
                more: [modelData.city ? modelData.city + ", " + modelData.cc : modelData.private ? "your network" : "", modelData.org, modelData.cables.length ? "maybe by " + modelData.cables[0] : "", modelData.lie ? "place is wrong" : ""].filter(s => s).join("  ·  ")
                num: modelData.ip ? modelData.ms + " ms" : ""; tone: modelData.lie ? Look.warm : Look.accent; dim: !modelData.ip
                onTapped: if (modelData.lat !== null) root.globe.fly(modelData.lat, modelData.lon, 3)
            }
        }
    }
}
