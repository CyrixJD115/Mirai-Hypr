pragma Singleton
import QtQuick

QtObject {
    property var o: ({ fps: 60, glow: 1, line: 1, heavy: false, accent: "#00E0F0", second: "#60A8F0", warm: "#FFB454", danger: "#F06A98", good: "#00D8A8", bg: "#081020", ink: "#000010", fg: "#E8F4FC", dim: "#7E9ABC" })
    readonly property color accent: o.accent
    readonly property color second: o.second
    readonly property color warm: o.warm
    readonly property color danger: o.danger
    readonly property color good: o.good
    readonly property color bg: o.bg
    readonly property color ink: o.ink
    readonly property color fg: o.fg
    readonly property color dim: o.dim
    readonly property bool moves: o.fps > 0
    readonly property string head: "Orbitron"
    readonly property string body: "Rajdhani"
    function kind(k) { return k === "remote" ? warm : k === "tail" ? good : k === "lan" ? dim : accent }
}
