import QtQuick
import qs.core

// A figure of light, drawn by points that run along its lines. `level` lights
// it from below; or each part shines by its own reading. The graphics card
// does the drawing (assets/figures/make.py makes the figures).
Item {
    id: root
    property string figure: "fox"
    property real level: 1
    property var parts: null      // part -> 0 to 1
    property color tone: Theme.neon
    property color weak: Theme.peri
    property bool labels: false
    property real spin: 0.3
    property bool swing: true     // back and forth instead of round and round
    property int sparks: 10
    property bool behind: false
    readonly property real built: pulse.built
    property real lit: level
    Behavior on lit { NumberAnimation { duration: Theme.slow * 2 } }
    readonly property int edges: ({ fox: 100, laptop: 232, pyramid: 56 })[figure] ?? 1
    readonly property real turn: swing ? Math.sin(pulse.t * spin) * 0.55 : pulse.t * spin
    readonly property real lean: figure === "laptop" ? 0.42 : 0.14
    readonly property var places: figure !== "laptop" ? [] : [["cpu", -.14, -.88, -.31], ["gpu", .31, -.88, -.3], ["memory", -.3, -.96, .05], ["disk", .92, -.96, .08], ["battery", -.9, -.96, .5], ["fan", -.92, -.94, -.38], ["light", .93, .5, -.9]]
    readonly property var strength: {
        const names = ["all", "frame", "keys", "cpu", "gpu", "memory", "disk", "battery", "fan", "light", "heat"]
        return Array.from({ length: 16 }, (_, i) => names[i] === "frame" ? 0.4 : names[i] === "keys" ? 0.22 : 0.18 + 0.82 * (parts?.[names[i]] ?? 0.3))
    }
    function rebuild() { pulse.rebuild() }
    onFigureChanged: rebuild()
    Pulse { id: pulse; behind: root.behind; buildSeconds: 2.6 }
    ShaderEffect {
        anchors.fill: parent
        cullMode: ShaderEffect.NoCulling
        mesh: GridMesh { resolution: Qt.size(root.edges * 2 - 1, 1) }
        property real edges: root.edges
        property real built: root.built
        property real t: pulse.t
        property real turn: root.turn
        property real lean: root.lean
        property real level: root.parts ? -1 : root.lit
        property real sparks: root.sparks / root.edges
        property vector2d size: Qt.vector2d(width, height)
        // Columns first, as the card has it.
        property matrix4x4 parts: { const s = root.strength; return Qt.matrix4x4(s[0], s[4], s[8], s[12], s[1], s[5], s[9], s[13], s[2], s[6], s[10], s[14], s[3], s[7], s[11], s[15]) }
        property color tone: root.tone
        property color weak: root.weak
        property var figure: Image { source: root.figure ? Qt.resolvedUrl("../assets/figures/" + root.figure + ".png") : ""; smooth: false; visible: false }
        vertexShader: Qt.resolvedUrl("../shaders/wire.vert.qsb")
        fragmentShader: Qt.resolvedUrl("../shaders/wire.frag.qsb")
    }
    Repeater {
        model: root.labels ? root.places : []
        Item {
            id: one
            required property var modelData
            readonly property var at: {
                let [_, x, y, z] = modelData, c = Math.cos(root.turn), s = Math.sin(root.turn), k = Math.min(root.width / 2.7, root.height / 2.5);
                [x, z] = [x * c + z * s, z * c - x * s]; c = Math.cos(root.lean); s = Math.sin(root.lean);
                [y, z] = [y * c - z * s, z * c + y * s]; k *= 3.6 / (3.6 - z)
                return [root.width / 2 + x * k, root.height * 0.52 - y * k]
            }
            readonly property bool east: at[0] > root.width / 2
            opacity: Math.max(0, root.built * 5 - 4)
            x: at[0]; y: at[1]
            Rectangle { antialiasing: true; width: 34; height: 1; color: Qt.alpha(root.tone, 0.7); transformOrigin: Item.Left; rotation: one.modelData[0] === "light" ? (one.east ? -30 : 210) : (one.east ? 30 : 150) }
            Column {
                x: one.east ? 34 : -34 - width; y: one.modelData[0] === "light" ? -32 : 6
                Label { anchors.right: one.east ? undefined : parent.right; text: Readings.short_[one.modelData[0]] ?? ""; font.pixelSize: 9; track: 1.4; color: root.tone }
                Label { anchors.right: one.east ? undefined : parent.right; text: Readings.show(one.modelData[0]); font.pixelSize: 11; track: 0; color: Theme.fg }
            }
        }
    }
}
