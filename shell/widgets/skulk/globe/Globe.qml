import QtQuick
import "pack.js" as Pack
import "countries.js" as Countries

// The live earth. It draws what a Store holds; `step` moves it on, so that
// whoever shows it decides how often. Drag to turn, wheel to zoom to a point.
Item {
    id: root
    required property Store store
    property color acc: "#4fe3ff"
    property color sec: "#8f7bff"
    property color warm: "#ffb454"
    property color bad: "#ff4d6d"
    property color good: "#5dffb0"
    property color ink: "#05070f"
    property color fg: "#e8f0ff"
    property string font: "sans-serif"
    property bool small: false        // fewer things, a smaller map
    property bool moving: true        // `step` is being called
    property bool wheels: true        // the wheel zooms
    property bool labels: true
    property int titles: 0            // so many of our places have their name beside them
    property string map: "light"      // or "earth", a photograph, or "" for none
    property real glow: 1
    property real spin: 0.02          // radians in a second, when left alone
    property real edge: 0.84          // of the space, at zoom 1
    property var show: ({ mine: true, tail: true, routes: true, pings: true, cables: true, quakes: true, storms: true, outages: true, flow: true, station: true, clouds: true, rain: true, aurora: true, lights: true })
    property var trace: null          // hops to draw
    property string chosen: ""        // an address, or the name of a peer
    property var spot: null           // [lat, lon] that is looked at
    signal picked(var thing)          // {kind, ...} or null
    signal looked(real lat, real lon)

    property real t: 0
    property real lon0: 0             // radians
    property real lat0: 0.35
    property real zoom: 1
    property real goal: 1
    property var aim: null            // where it flies to
    property var hold: null           // zooming to a point: [x, y, lat, lon]
    property real vx: 0
    property real vy: 0
    property real idle: 99
    property real open: moving ? 0 : 1
    property real nearest: 0          // how far one may zoom in; 0: to the streets
    readonly property real most: nearest || 7e6 / (Math.min(width, height) / 2 * edge)
    readonly property real radius: Math.max(1, Math.min(width, height) / 2 * edge * zoom)
    readonly property real covered: map === "" ? 0 : Math.max(0, Math.min(1, (zoom - 2.2) / 0.8))
    readonly property vector2d area: Qt.vector2d(width, height)
    property vector2d sun: Qt.vector2d(0, 0)
    readonly property real rad: Math.PI / 180

    layer.enabled: small && zoom > 1.12
    layer.effect: ShaderEffect {
        property real close: Math.max(0, Math.min(1, (root.zoom - 1.12) / 0.25))
        property vector2d size: root.area
        property color acc: root.acc
        vertexShader: Qt.resolvedUrl("ball.vert.qsb")
        fragmentShader: Qt.resolvedUrl("lens.frag.qsb")
    }

    // --- the geometry, as in the shaders --------------------------------------
    function project(lat, lon) {
        const la = lat * rad, dl = lon * rad - lon0, c = Math.cos(la), h = Math.sin(dl / 2), R = radius * open
        return { x: width / 2 + c * Math.sin(dl) * R, y: height / 2 - (Math.sin(la - lat0) + c * Math.sin(lat0) * 2 * h * h) * R, z: Math.sin(lat0) * Math.sin(la) + Math.cos(lat0) * c * Math.cos(dl) }
    }
    function unproject(x, y) {
        const px = (x - width / 2) / radius, py = (height / 2 - y) / radius, r = px * px + py * py
        if (r >= 1) return null
        const z = Math.sqrt(1 - r), cl = Math.cos(lat0), sl = Math.sin(lat0)
        let lon = (lon0 + Math.atan2(px, z * cl - py * sl)) / rad
        lon = ((lon + 180) % 360 + 360) % 360 - 180
        return [Math.asin(Math.max(-1, Math.min(1, py * cl + z * sl))) / rad, lon]
    }
    function near(a) { return a - 2 * Math.PI * Math.round((a - lon0) / 2 / Math.PI) } // the short way round
    function fly(lat, lon, to) {
        aim = [near(lon * rad), Math.max(-1.45, Math.min(1.45, lat * rad))]
        goal = Math.max(0.7, Math.min(most, to || Math.max(zoom, 1.6))); hold = null; vx = vy = 0; idle = 0
        if (!moving) settle()
    }
    function settle() {
        zoom = goal
        if (aim) { lon0 = aim[0]; lat0 = aim[1]; aim = null }
        keep(); hold = null; tiles.look()
    }
    function keep() {
        if (!hold) return
        const at = unproject(hold[0], hold[1])
        if (!at) return
        lon0 += near((hold[3] - at[1]) * rad + lon0) - lon0
        lat0 = Math.max(-1.5, Math.min(1.5, lat0 + (hold[2] - at[0]) * rad))
    }
    function zoomBy(k, x, y) {
        const at = x === undefined ? null : unproject(x, y)
        aim = null; hold = at ? [x, y, at[0], at[1]] : null; idle = 0
        goal = Math.max(0.7, Math.min(most, goal * k))
        if (!moving) settle()
    }
    function step(dt) {
        dt = Math.min(dt, 0.1); t += dt; idle += dt
        if (open < 1) open = Math.min(1, open + dt * Math.max(0.35, (1 - open) * 3))
        const ease = 1 - Math.exp(-dt * (aim ? 3.2 : 11))
        if (Math.abs(goal / zoom - 1) > 0.0005) { zoom *= Math.pow(goal / zoom, ease); keep() } else if (zoom !== goal) { zoom = goal; hold = null }
        if (aim) {
            lon0 += (aim[0] - lon0) * ease; lat0 += (aim[1] - lat0) * ease
            if (Math.hypot(aim[0] - lon0, aim[1] - lat0) * radius < 0.3 && zoom === goal) aim = null
        } else if (!mouse.pressed) {
            const slow = Math.exp(-dt * 3.5); vx *= slow; vy *= slow
            if (Math.abs(vx) + Math.abs(vy) > 1e-7) { lon0 += vx * dt; lat0 = Math.max(-1.5, Math.min(1.5, lat0 + vy * dt)) }
            if (spin && idle > 12 && zoom < 1.5 && !chosen && !spot) lon0 += spin * dt * Math.min(1, (idle - 12) / 3)
        }
    }
    function sunNow() {
        const d = Date.now() / 86400000 - 10957.5, g = (357.529 + 0.98560028 * d) * rad, q = 280.459 + 0.98564736 * d
        const l = (q + 1.915 * Math.sin(g) + 0.02 * Math.sin(2 * g)) * rad, e = 23.439 * rad
        const lon = Math.atan2(Math.cos(e) * Math.sin(l), Math.cos(l)) - (280.46062 + 360.98564737 * d) * rad
        sun = Qt.vector2d(Math.atan2(Math.sin(lon), Math.cos(lon)), Math.asin(Math.sin(e) * Math.sin(l)))
    }
    Timer { interval: 60000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.sunNow() }

    // --- what is where -----------------------------------------------------------
    // Everything of ours, by place: many addresses live in one city.
    readonly property var places: {
        const by = {}, put = (lat, lon, kind, o) => {
            if (lat === null || lat === undefined) return
            const k = lat.toFixed(1) + "," + lon.toFixed(1), p = by[k] = by[k] || { lat: lat, lon: lon, kind: kind, list: [], down: 0, up: 0, live: false, bad: false }
            p.list.push(o); p.down += o.down || 0; p.up += o.up || 0
            p.live = p.live || (kind === 3 ? !!o.online : o.live !== false); p.bad = p.bad || !!o.bad
            if (kind === 2 || (kind === 3 && p.kind === 0)) p.kind = kind
        }
        // The widgets leave out what the engine itself is connected to; the app shows all.
        if (show.mine) for (const h of store.hosts) if (h.kind !== "tail" && h.kind !== "lan" && !(small && h.apps.length && h.apps.every(a => a === "skulkd"))) put(h.lat, h.lon, h.kind === "remote" ? 2 : 0, h)
        if (show.tail && !store.secret) for (const p of store.tail.peers || []) put(p.lat, p.lon, 3, p)
        return Object.values(by).sort((a, b) => b.live - a.live || b.down + b.up - a.down - a.up).slice(0, 90)
    }
    readonly property var stationAt: {
        const now = store.world && Date.now() / 1000, k = store.track
        if (!show.station || !k.length) return null
        for (let i = 1; i < k.length; ++i) if (k[i][0] > now) {
            const a = k[i - 1], b = k[i], f = Math.max(0, (now - a[0]) / (b[0] - a[0])), dl = ((b[2] - a[2] + 540) % 360) - 180
            return [a[1] + (b[1] - a[1]) * f, a[2] + dl * f, b[3]]
        }
        return null
    }
    function isChosen(p) { return chosen !== "" && p.list.some(o => (o.ip || o.name) === chosen || o.name === chosen) }
    function drawArcs() {
        const rows = Array.from({ length: 8 }, () => []), home = store.home
        const put = (a, b, kind, strong, down, up, sel) => {
            if (rows[0].length >= arcs.most) return
            const own = (rows[0].length * 97) % 255
            rows[0].push(Pack.lon(a[1])); rows[1].push(Pack.lat(a[0])); rows[2].push(Pack.lon(b[1])); rows[3].push(Pack.lat(b[0]))
            rows[4].push([kind, Math.max(1, Pack.byte(strong)), sel ? 255 : 0]); rows[5].push([Pack.byte(down), Pack.byte(up), own]); rows[6].push([0, 0, 0]); rows[7].push([0, 0, 0])
        }
        if (trace) {
            const way = (home ? [[home.lat, home.lon]] : []).concat(trace.hops.filter(h => h.lat !== null && !h.lie).map(h => [h.lat, h.lon]))
            for (let i = 1; i < way.length; ++i) put(way[i - 1], way[i], 7, 1, 0, 0.5, true)
        }
        if (home) for (const p of places) put([home.lat, home.lon], [p.lat, p.lon], p.bad ? 4 : p.kind, p.live ? 0.8 : 0.12, Pack.level(p.down), Pack.level(p.up), isChosen(p))
        arcs.pack = Pack.picture(arcs.most, 8, rows)
    }
    function drawDots() {
        const rows = Array.from({ length: 5 }, () => [])
        const put = (lat, lon, tone, half, strong, form) => {
            if (rows[0].length >= dots.most || lat === null || lat === undefined) return
            rows[0].push(Pack.lon(lon)); rows[1].push(Pack.lat(lat)); rows[2].push([tone, half, Pack.byte(strong)]); rows[3].push([0, 0, 0]); rows[4].push([0, form, 0])
        }
        if (show.quakes) for (const q of store.quakes) put(q.lat, q.lon, 5, 4 + q.mag * 3, Date.now() / 1000 - q.t < 7200 ? 1 : 0.45, Date.now() / 1000 - q.t < 7200 ? 3 : 0)
        if (show.storms) for (const s of store.storms) put(s.lat, s.lon, s.kind === "storm" ? 6 : 5, 13, 0.85, s.kind === "storm" ? 3 : 1)
        if (show.outages) for (const o of store.outages) put(o.lat, o.lon, 4, 20, 0.9, 3)
        if (show.flow) for (const f of store.flow) put(f.lat, f.lon, 1, 10, 0.9, 4)
        for (const p of places) put(p.lat, p.lon, p.bad ? 4 : p.kind, p.live ? 11 : 8, p.live ? 1 : 0.4, p.kind === 3 ? 1 : 0)
        if (trace) for (const h of trace.hops) if (!h.lie) put(h.lat, h.lon, 7, 9, 1, 1)
        if (stationAt) put(stationAt[0], stationAt[1], 7, 14, 1, 1)
        if (store.home) put(store.home.lat, store.home.lon, 2, 15, 1, 6)
        for (const p of places) if (isChosen(p)) put(p.lat, p.lon, 7, 24, 1, 5)
        if (spot) put(spot[0], spot[1], 7, 22, 1, 5)
        dots.pack = Pack.picture(dots.most, 5, rows)
    }
    function drawTint() {
        const row = [], sum = {}
        let top = 1
        for (const h of store.hosts) if (h.cc) { sum[h.cc] = (sum[h.cc] || 0) + h.rx + h.tx; top = Math.max(top, sum[h.cc]) }
        const out = new Set(show.outages ? store.outages.map(o => o.cc) : [])
        Countries.codes.forEach((cc, i) => row[i + 1] = [out.has(cc) ? 255 : 0, sum[cc] && show.mine ? Pack.byte(0.25 + 0.75 * Math.log(1 + sum[cc]) / Math.log(1 + top)) : 0, 0])
        row[0] = [0, 0, 0]
        ball.pack = Pack.picture(256, 1, [row])
    }
    function redraw() { drawArcs(); drawDots(); drawTint() }
    onPlacesChanged: Qt.callLater(redraw)
    onTraceChanged: Qt.callLater(redraw)
    onChosenChanged: Qt.callLater(redraw)
    onSpotChanged: Qt.callLater(redraw)
    onShowChanged: Qt.callLater(redraw)
    Component.onCompleted: redraw()

    // Short lives: route changes and pings. Each keeps its slot until another needs it.
    component Ring: QtObject {
        property int size: 200
        property int height: 5
        property int next: 0
        property var rows: Array.from({ length: height }, () => new Array(size).fill(null))
        function put(cells) { cells.forEach((c, y) => rows[y][next] = c); next = (next + 1) % size }
    }
    Ring { id: sparkRing; size: root.small ? 90 : 220 }
    Ring { id: pingRing; size: root.small ? 24 : 70; height: 8 }
    Connections {
        target: root.store
        function onSparks(list) {
            if (!root.show.routes || !root.moving) return
            for (const s of list.slice(0, root.small ? 6 : 16)) sparkRing.put([Pack.lon(s[1]), Pack.lat(s[0]), [s[2] ? 4 : 1, Math.min(34, 9 + Math.sqrt(s[3]) * 2.5), 200], Pack.three((root.t + Math.random() * 0.5) * 100), [18, 2, 0]])
            sparks.pack = Pack.picture(sparkRing.size, 5, sparkRing.rows)
        }
        function onPings(list) {
            if (!root.show.pings || !root.moving) return
            for (const p of list.slice(0, root.small ? 3 : 9)) pingRing.put([Pack.lon(p[1]), Pack.lat(p[0]), Pack.lon(p[3]), Pack.lat(p[2]), [6, 130, 0], [0, 0, 0], Pack.three((root.t + Math.random()) * 100), [Math.max(1, Math.min(255, Math.round(p[4] * 20 / 100))), 0, 0]])
            pings.pack = Pack.picture(pingRing.size, 8, pingRing.rows)
        }
    }

    // --- drawing -------------------------------------------------------------------
    component Data: Image { visible: false; smooth: false; cache: false; retainWhileLoading: true }
    component Figure: ShaderEffect {
        anchors.fill: parent
        cullMode: ShaderEffect.NoCulling
        property real lon0: Math.atan2(Math.sin(root.lon0), Math.cos(root.lon0))
        property real lat0: root.lat0
        property real radius: root.radius
        property real open: root.open
        property real t: root.t
        property real zoom: root.zoom
        property vector2d size: root.area
        property color acc: root.acc
        property color sec: root.sec
        property color c0: root.acc
        property color c1: root.sec
        property color c2: root.warm
        property color c3: root.good
        property color c4: root.bad
        property color c5: Qt.tint(root.warm, Qt.alpha(root.bad, 0.4))
        property color c6: Qt.tint(root.acc, Qt.alpha(root.sec, 0.5))
        property color c7: root.fg
    }
    Figure {
        id: ball
        property string pack: ""
        property real night: root.show.lights ? 1 : 0
        property real clouds: root.show.clouds && root.store.sky ? 1 : 0
        property real rain: root.show.rain && root.store.sky ? 1 : 0
        property real aurora: root.show.aurora && root.store.sky ? 1 : 0
        property real dots: root.small && root.width < 220 ? 0.6 : 1
        property real covered: root.covered
        property vector2d sun: root.sun
        property color warm: root.warm
        property color bad: root.bad
        property color ink: root.ink
        property var base: Image { visible: false; source: Qt.resolvedUrl(root.small ? "base-small.png" : "base.png") }
        property var sky: Image { visible: false; cache: false; retainWhileLoading: true; source: root.store.sky ? "file://" + root.store.sky.file : Qt.resolvedUrl("none.png") }
        property var tint: Data { source: ball.pack }
        vertexShader: Qt.resolvedUrl("ball.vert.qsb")
        fragmentShader: Qt.resolvedUrl("ball.frag.qsb")
    }
    // The map, in pieces, when one is close enough to read it.
    Item {
        id: tiles
        anchors.fill: parent
        visible: root.covered > 0
        opacity: root.covered
        property var have: ({})   // key -> file
        property var asked: ({})
        readonly property int level: Math.max(2, Math.min(root.map === "earth" ? 8 : 17, Math.round(Math.log(2 * Math.PI * root.radius / (root.map === "earth" ? 256 : 480)) / Math.LN2)))
        function row(lat, n) { const s = Math.sin(Math.max(-85.05, Math.min(85.05, lat)) * root.rad); return (0.5 - Math.log((1 + s) / (1 - s)) / 4 / Math.PI) * n }
        function lat(y, n) { return Math.atan(Math.sinh(Math.PI * (1 - 2 * y / n))) }
        function look() {
            if (root.covered <= 0 || root.map === "") { list.clear(); return }
            const n = Math.pow(2, level), mid = (root.lon0 / 2 / Math.PI + 0.5) * n
            let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9
            for (let i = 0; i <= 8; ++i) for (let j = 0; j <= 6; ++j) {
                const at = root.unproject(root.width * i / 8, root.height * j / 6)
                if (!at) continue
                let x = (at[1] / 360 + 0.5) * n; x += Math.round((mid - x) / n) * n
                const y = row(at[0], n)
                x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y)
            }
            if (x0 > x1) return
            const want = []
            for (let y = Math.max(0, Math.floor(y0)); y <= Math.min(n - 1, Math.floor(y1)); ++y)
                for (let x = Math.floor(x0); x <= Math.floor(x1); ++x) want.push([x, y, Math.hypot(x + 0.5 - mid, y + 0.5 - (y0 + y1) / 2)])
            want.sort((a, b) => a[2] - b[2])
            const keys = want.slice(0, 48).map(w => [root.map + "/" + level + "/" + w[0] + "/" + w[1], w[0], w[1]]), set = new Set(keys.map(k => k[0]))
            // Coarser ones first: they come at once and lie under the fine ones.
            const rough = {}
            if (level > 5) for (const [_, x, y] of keys) { const rx = x >> 3, ry = y >> 3; rough[rx + "/" + ry] = [root.map + "/" + (level - 3) + "/" + rx + "/" + ry, rx, ry, level - 3] }
            for (const k of Object.values(rough)) { keys.unshift(k); set.add(k[0]) }
            const there = new Set()
            let ready = 0
            for (let i = 0; i < list.count; ++i) { there.add(list.get(i).key); if (set.has(list.get(i).key) && list.get(i).file !== "") ready++; if (list.get(i).file === "" && Date.now() - list.get(i).when > 9000) { there.delete(list.get(i).key); list.remove(i--) } }
            // Older pieces stay under the new ones until those have come.
            if (ready >= keys.length) for (let i = list.count - 1; i >= 0; --i) if (!set.has(list.get(i).key)) list.remove(i)
            while (list.count > 110) list.remove(0)
            for (const [key, x, y, coarse] of keys) {
                if (there.has(key)) continue
                const z = coarse ?? level, n = Math.pow(2, z)
                list.append({ key: key, tx: x, ty: y, n: n, file: "", names: "[]", when: Date.now() })
                const map = root.map
                root.store.ask({ ask: "tile", style: map, z: z, x: (x % n + n) % n, y: y }, v => {
                    for (let i = 0; i < list.count; ++i) if (list.get(i).key === key) { list.setProperty(i, "names", JSON.stringify(v.names || [])); list.setProperty(i, "file", v.file ? "file://" + v.file : "") }
                    later.start()
                })
            }
        }
        Timer { interval: 3000; repeat: true; running: tiles.visible && !root.aim; onTriggered: tiles.look() }
        Timer { id: later; interval: 250; onTriggered: { tiles.look(); tiles.read() } }
        Timer { interval: 180; repeat: true; running: tiles.visible; property string was: ""; onTriggered: { if (root.aim && Math.abs(Math.log(root.goal / root.zoom)) + Math.hypot(root.aim[0] - root.lon0, root.aim[1] - root.lat0) * root.radius / root.width > 0.25) return; const now = [root.lon0.toFixed(7), root.lat0.toFixed(7), root.zoom.toFixed(2), root.map, root.width, root.height].join(); if (now !== was) { was = now; tiles.look(); later.restart() } } }
        ListModel { id: list }
        Repeater {
            model: list
            Figure {
                id: tile
                required property string file
                required property int tx
                required property int ty
                required property real n
                readonly property real west: (tx / n - 0.5) * 2 * Math.PI - root.lon0
                property real natural: root.map === "earth" ? 1 : 0
                property vector2d across: { const w = west - 2 * Math.PI * Math.round((west + Math.PI / n) / 2 / Math.PI); return Qt.vector2d(w, w + 2 * Math.PI / n) }
                property vector3d down: Qt.vector3d(tiles.lat(ty, n) - root.lat0, tiles.lat(ty + 0.5, n) - root.lat0, tiles.lat(ty + 1, n) - root.lat0)
                property color ink: root.ink
                property color warm: root.warm
                property real glow: root.glow
                property var map: Image { id: piece; visible: false; source: tile.file; mipmap: true }
                visible: piece.status === Image.Ready
                z: Math.log(n)
                mesh: GridMesh { resolution: tile.n < 64 ? Qt.size(24, 24) : Qt.size(6, 6) }
                vertexShader: Qt.resolvedUrl("tile.vert.qsb")
                fragmentShader: Qt.resolvedUrl("tile.frag.qsb")
            }
        }
        onLevelChanged: names = []
        property var names: []
        // Of all the names of these pieces, those that leave each other room.
        function read() {
            // The cities with their weather come first.
            const kept = root.cities.map(c => { const at = root.project(c.lat, c.lon), long = (c.name.length + 12) * 6; return [at.x + long / 2, at.y, long, null] })
            for (let i = 0; i < list.count; ++i) {
                const p = list.get(i)
                if (p.n !== Math.pow(2, level) || p.file === "" || !root.labels) continue
                for (const m of JSON.parse(p.names)) {
                    const at = root.project(m.lat, m.lon), long = m.name.length * (m.kind === "road" ? 6 : 7.5) + 14
                    if (at.z > 0.2 && !kept.some(k => Math.abs(k[0] - at.x) < (k[2] + long) / 2 && Math.abs(k[1] - at.y) < (m.turn ? 26 : 20))) kept.push([at.x, at.y, long, m])
                }
            }
            const now = kept.map(k => k[3]).filter(m => m).slice(0, root.small ? 14 : 60)
            if (JSON.stringify(now) !== JSON.stringify(names)) names = now
        }
    }
    component Lines: Repeater {
        id: lines
        property int total: 0
        property string file: ""
        property color high: root.acc
        property color low: root.sec
        property real strong: 1
        property real thick: 0.55
        readonly property int piece: 32000
        model: file === "" ? 0 : Math.ceil(total / piece)
        Figure {
            id: part
            required property int index
            property real first: Math.max(0, index * lines.piece - 1)
            property real count: Math.min(lines.piece, lines.total - first)
            property real wide: lines.thick
            property real behind: 0.10
            property var points: Data { source: lines.file; cache: true }
            opacity: lines.strong
            visible: opacity > 0.01
            acc: lines.high; sec: lines.low
            mesh: GridMesh { resolution: Qt.size(Math.max(1, part.count - 1), 1) }
            vertexShader: Qt.resolvedUrl("line.vert.qsb")
            fragmentShader: Qt.resolvedUrl("line.frag.qsb")
        }
    }
    Lines { total: 57886; file: Qt.resolvedUrl("lines.png"); strong: 1 - Math.max(0.6 * root.covered, Math.min(1, (root.zoom - 4) / 4)) }
    Lines { total: root.store.cables && root.show.cables ? root.store.cables.points : 0; file: root.store.cables ? "file://" + root.store.cables.file : ""; high: root.good; low: root.sec; strong: (root.small ? 0.32 : 0.45) * (1 - 0.3 * root.covered) * Math.max(0.35, 1 - root.zoom / 60) }
    component Arcs: Figure {
        id: bows
        property int most: 100
        property string pack: ""
        property real n: most
        property real steps: 32
        property var arcs: Data { source: bows.pack }
        mesh: GridMesh { resolution: Qt.size(bows.most * 33 - 1, 1) }
        vertexShader: Qt.resolvedUrl("arc.vert.qsb")
        fragmentShader: Qt.resolvedUrl("arc.frag.qsb")
    }
    component Dots: Figure {
        id: marks
        property int most: 260
        property string pack: ""
        property real n: most
        property var dots: Data { source: marks.pack }
        mesh: GridMesh { resolution: Qt.size(marks.most * 4 - 1, 1) }
        vertexShader: Qt.resolvedUrl("dot.vert.qsb")
        fragmentShader: Qt.resolvedUrl("dot.frag.qsb")
    }
    Dots { id: sparks; most: sparkRing.size; visible: root.show.routes && pack !== "" }
    Arcs { id: pings; most: pingRing.size; visible: root.show.pings && pack !== "" }
    Arcs { id: arcs }
    Dots { id: dots }

    // --- names ---------------------------------------------------------------------
    property var cities: []
    // The biggest first; one that would write over it is left out.
    function apart(list) {
        const kept = []
        for (const c of list) {
            const p = project(c.lat, c.lon), long = (c.name.length + 12) * (small ? 5 : 6)
            if (p.z > 0.2 && !kept.some(k => Math.abs(k[1] - p.y) < 15 && p.x < k[0] + k[2] && p.x + long > k[0])) kept.push([p.x, p.y, long, c])
        }
        return kept.map(k => k[3])
    }
    Timer {
        // After it has come to rest: which cities are in view, and how is the weather there?
        interval: 700; repeat: true; running: root.labels && root.store.alive
        property string was: ""
        property string then: ""
        onTriggered: {
            const now = [root.lon0.toFixed(2), root.lat0.toFixed(2), root.zoom.toFixed(1)].join()
            const at = root.unproject(root.width / 2, root.height / 2)
            if (now !== then || now === was || !at) { then = now; if (root.spin && root.idle > 12 && root.idle % 20 > 1) return; if (now === was) return; if (root.idle <= 12) return }
            was = now
            const r = Math.min(70, Math.hypot(root.width, root.height) / 2 / root.radius / root.rad)
            root.store.ask({ ask: "cities", lat: at[0], lon: at[1], r: r, n: root.small ? 9 : 26, air: true }, v => { root.cities = root.apart(v.list); tiles.read() })
        }
    }
    Repeater {
        model: root.labels ? root.cities : []
        Item {
            id: city
            required property var modelData
            readonly property var at: root.project(modelData.lat, modelData.lon)
            x: at.x; y: at.y
            visible: at.z > 0.2 && root.open >= 1
            opacity: Math.min(1, (at.z - 0.2) * 4) * 0.9
            Rectangle { x: -1; y: -1; width: 3; height: 3; radius: 1.5; color: root.fg; opacity: 0.7 }
            Row {
                x: 6; y: -height / 2; spacing: 5
                Text { text: city.modelData.name; color: root.fg; opacity: 0.75; font { family: root.font; pixelSize: root.small ? 10 : 12; weight: city.modelData.capital ? Font.DemiBold : Font.Normal } style: Text.Outline; styleColor: Qt.alpha(root.ink, 0.7) }
                Text { visible: !!city.modelData.air; text: city.modelData.air ? Math.round(city.modelData.air.c) + "° " + root.store.sky_(city.modelData.air.code) : ""; color: root.acc; font { family: root.font; pixelSize: root.small ? 9 : 11 } style: Text.Outline; styleColor: Qt.alpha(root.ink, 0.7) }
            }
        }
    }

    Repeater {
        model: root.covered > 0.6 && root.map === "light" ? tiles.names : []
        Text {
            required property var modelData
            readonly property var at: root.project(modelData.lat, modelData.lon)
            readonly property bool road: modelData.kind === "road"
            x: at.x - width / 2; y: at.y - height / 2; rotation: modelData.turn
            textFormat: Text.PlainText; text: modelData.name
            color: road ? Qt.tint(root.sec, Qt.alpha(root.fg, 0.45)) : root.fg; opacity: road ? 0.85 : 0.7
            font { family: root.font; pixelSize: root.small ? 10 : road ? 11 : 13; letterSpacing: road ? 0.3 : 1.2; capitalization: road ? Font.MixedCase : Font.AllUppercase }
            style: Text.Outline; styleColor: Qt.alpha(root.ink, 0.85)
        }
    }

    Repeater {
        // By the line that is busiest; one name for each, and none over another.
        model: {
            const kept = []
            if (root.titles) for (const p of root.places) {
                const name = root.store.nameOf(p.list[0]), text = (name.length > 26 ? name.slice(0, 25) + "…" : name) + (p.list.length > 1 ? "  +" + (p.list.length - 1) : "")
                if (!p.live || kept.length >= root.titles || kept.some(k => Math.abs(k.lat - p.lat) < 5 / root.goal && Math.abs(k.lon - p.lon) < 26 / root.goal)) continue
                kept.push({ lat: p.lat, lon: p.lon, text: text, kind: p.kind })
            }
            return kept
        }
        Text {
            required property var modelData
            readonly property var at: root.project(modelData.lat, modelData.lon)
            x: at.x + 9; y: at.y - height / 2; opacity: Math.max(0, Math.min(1, (at.z - 0.1) * 5)); visible: opacity > 0 && root.open >= 1
            textFormat: Text.PlainText; text: modelData.text
            color: Qt.tint(modelData.kind === 3 ? root.good : modelData.kind === 2 ? root.warm : root.acc, Qt.alpha(root.fg, 0.55))
            font { family: root.font; pixelSize: 11 } style: Text.Outline; styleColor: Qt.alpha(root.ink, 0.85)
        }
    }

    // --- the hand --------------------------------------------------------------------
    function under(x, y) {
        const hits = [], put = (lat, lon, thing) => { if (lat === null || lat === undefined) return; const p = project(lat, lon), d = Math.hypot(p.x - x, p.y - y); if (p.z > 0 && d < 15) hits.push([d, thing]) }
        for (const p of places) put(p.lat, p.lon, { kind: "place", place: p })
        if (stationAt) put(stationAt[0], stationAt[1], { kind: "station", at: stationAt })
        if (show.flow) for (const f of store.flow) put(f.lat, f.lon, { kind: "flow", flow: f })
        if (show.outages) for (const o of store.outages) put(o.lat, o.lon, { kind: "outage", outage: o })
        if (show.storms) for (const s of store.storms) put(s.lat, s.lon, { kind: "storm", storm: s })
        if (show.quakes) for (const q of store.quakes) put(q.lat, q.lon, { kind: "quake", quake: q })
        return hits.length ? hits.sort((a, b) => a[0] - b[0])[0][1] : null
    }
    property var hovered: null
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: pressed && far > 4 ? Qt.ClosedHandCursor : root.hovered ? Qt.PointingHandCursor : Qt.OpenHandCursor
        property real px: 0
        property real py: 0
        property real far: 0
        property real when: 0
        onPressed: e => { px = e.x; py = e.y; far = 0; when = Date.now(); root.vx = root.vy = 0; root.aim = null; root.hold = null; root.goal = root.zoom; root.idle = 0 }
        onPositionChanged: e => {
            if (!pressed) { root.hovered = root.under(e.x, e.y); return }
            const dx = e.x - px, dy = e.y - py, now = Date.now(), dt = Math.max(0.004, (now - when) / 1000)
            far += Math.hypot(dx, dy); px = e.x; py = e.y; when = now
            if (far <= 4) return
            const a = -dx / root.radius / Math.max(0.25, Math.cos(root.lat0)), b = dy / root.radius
            root.lon0 += a; root.lat0 = Math.max(-1.5, Math.min(1.5, root.lat0 + b)); root.idle = 0
            root.vx = root.vx * 0.6 + a / dt * 0.4; root.vy = root.vy * 0.6 + b / dt * 0.4
        }
        onReleased: { if (Date.now() - when > 90 || !root.moving) root.vx = root.vy = 0 }
        onClicked: e => {
            if (far > 4) return
            const it = root.under(e.x, e.y)
            root.picked(it)
            if (!it) { const at = root.unproject(e.x, e.y); if (at) root.looked(at[0], at[1]) }
        }
        onDoubleClicked: e => root.zoomBy(2.6, e.x, e.y)
        onWheel: e => { if (!root.wheels) { e.accepted = false; return } root.zoomBy(Math.pow(1.0016, e.angleDelta.y || e.pixelDelta.y * 4), e.x, e.y) }
        onExited: root.hovered = null
    }
    Text {
        x: root.small ? (parent.width - width) / 2 : parent.width - width - 4
        y: root.small ? 30 : parent.height - height - 4
        width: root.small ? Math.min(implicitWidth, root.height * 0.42) : implicitWidth
        wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
        visible: root.covered > 0.3
        text: root.map === "earth" ? "NASA EOSDIS GIBS" : "© OpenStreetMap contributors, OpenMapTiles, OpenFreeMap"
        color: root.fg; opacity: 0.5; font { family: root.font; pixelSize: 9 }
    }
}
