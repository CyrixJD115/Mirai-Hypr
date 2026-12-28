import QtQuick

// What the engine (skulkd) says, kept for the globe and what stands around it.
// Whoever owns this gives it each message with `take`, and sends on `say`.
QtObject {
    id: root
    signal say(string line)
    signal sparks(var list)
    signal pings(var list)
    signal happened(var event)
    property bool alive: false
    property var net: ({ hosts: [], ports: [], down: 0, up: 0, rest: [0, 0], sum: [0, 0], inside: 0, deep: false, home: null })
    property var tail: ({ running: false, peers: [] })
    property var world: ({})
    property var health: ({})
    property var sky: null
    property var cables: null
    property var quakes: []
    property var storms: []
    property var outages: []
    property var flow: []
    property var track: []
    property var events: []
    property var downs: []
    property var ups: []
    property var waiting: ({})
    property int last: 0
    property var past: null           // a moment that is looked back at, else now
    property bool secret: false       // others are watching: no names, no addresses, not where you live
    readonly property var hosts: (past || net).hosts
    readonly property var home: {
        const h = net.home
        if (!h || h.lat === null || h.lat === undefined) return null
        return secret ? { lat: Math.round(h.lat / 12) * 12, lon: Math.round(h.lon / 12) * 12, name: "Hidden", sure: true } : h
    }
    function nameOf(h) { return secret ? (h.kind === "remote" ? "Remote computer" : h.kind === "lan" ? "On your network" : h.kind === "tail" || h.os !== undefined ? "Your computer" : h.org || "Somewhere") : h.name || h.org || h.ip }
    function addressOf(h) { return secret ? "•••" : h.ip || "" }
    function spotOf(h) { return [h.city, h.region && h.cc === "US" ? h.region : "", h.cc].filter(s => s).join(", ") }

    function ask(what, then) {
        const id = "q" + ++last
        if (then) waiting[id] = then
        say(JSON.stringify(Object.assign({ ask: what.ask, id: id }, what)))
        return id
    }
    function text(line) { let v; try { v = JSON.parse(line) } catch (e) { return } take(v) }
    function take(v) {
        alive = true
        switch (v.on) {
        case "net":
            net = v
            downs = downs.concat(v.down).slice(-120)
            ups = ups.concat(v.up).slice(-120)
            break
        case "tail": tail = v; break
        case "world": world = v; break
        case "health": health = v.feeds; break
        case "sky": sky = v; break
        case "cables": cables = v; break
        case "quakes": quakes = v.list; break
        case "storms": storms = v.list; break
        case "outages": outages = v.list; break
        case "flow": flow = v.list; break
        case "station": track = v.track; break
        case "sparks": sparks(v.list); break
        case "pings": pings(v.list); break
        case "event": events = [v].concat(events).slice(0, 60); happened(v); break
        case "reply": {
            // Cities may answer twice: at once, and again with the weather.
            const f = waiting[v.id]
            if (f) f(v)
            const ids = Object.keys(waiting)
            if (ids.length > 40) delete waiting[ids[0]]
        }
        }
    }
    function rate(b) { return size(b) + "/s" }
    function size(b) {
        if (!(b >= 1)) return "0 B"
        const k = Math.min(4, Math.floor(Math.log(b) / Math.log(1000)))
        const n = b / Math.pow(1000, k)
        return (k && n < 10 ? n.toFixed(1) : Math.round(n)) + " " + ["B", "kB", "MB", "GB", "TB"][k]
    }
    function bits(b) {
        const k = Math.min(5, Math.floor(Math.log(Math.max(1, b)) / Math.log(1000)))
        return (b / Math.pow(1000, k)).toFixed(k ? 1 : 0) + " " + ["b", "kb", "Mb", "Gb", "Tb", "Pb"][k] + "/s"
    }
    function sky_(code) {
        return code === 0 ? "clear" : code < 3 ? "fair" : code === 3 ? "cloudy" : code < 50 ? "fog" : code < 60 ? "drizzle" : code < 70 ? "rain" : code < 80 ? "snow" : code < 83 ? "showers" : code < 90 ? "snow" : "thunder"
    }
}
