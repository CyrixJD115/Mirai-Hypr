import QtQuick
import Quickshell
import qs.core
import qs.panel
import qs.parts as Mirai
import "../Made.js" as Made

// A part somebody has put together out of pieces, without code. It is all data:
// the pieces say what they show, BitSources knows what that is right now. See
// "Parts of your own" in docs/PANELS.md.
BitPart {
    id: root
    readonly property var pieces: { const p = me.set.pieces; return p?.length ? Array.from(p).slice(0, 24) : [] }
    readonly property real gap: opt("room") * Math.min(1.5, unit)
    // One from somebody else runs nothing before the user has seen what.
    readonly property string from: String(me.set.from ?? "")
    readonly property bool allowed: from === "" || me.set.allowed === true
    readonly property var commands: Own.commands(me.set)
    readonly property bool waits: !allowed && commands.length > 0
    readonly property alias src: src
    readonly property string tipText: String(opt("tip") ?? "")

    BitSources {
        id: src
        part: root.me; screenName: root.host.screenName; awake: root.awake; allowed: root.allowed
        used: {
            const all = []
            const note = (key, text) => { try { all.push(...Made.names(key, text)) } catch (e) {} } // the editor says so
            for (const p of root.pieces) for (const key of ["words", "file", "value", "if", "alarm"]) if (Own.piece(p, key) !== undefined) note(key, Own.piece(p, key))
            note("tip", root.tipText)
            return Array.from(new Set(all))
        }
        quick: { const all = JSON.stringify(root.pieces) + root.tipText; return (all.match(/\{time:[^}]*\}/g) ?? []).some(m => /s/.test(m.replace(/'[^']*'/g, ""))) }
    }

    readonly property int firstOne: { for (let i = 0; i < all.count; i++) if (all.itemAt(i)?.shows) return i; return -1 }
    readonly property bool empty: pieces.length === 0
    wanted: empty || waits || firstOne >= 0
    implicitWidth: vertical ? host.thick : empty ? sign.width : row.implicitWidth + (waits ? lock.width + 4 : 0)
    implicitHeight: vertical ? (empty ? sign.height : row.implicitHeight + (waits ? lock.height + 4 : 0)) : host.thick
    Accessible.role: Accessible.Button
    Accessible.name: Made.words(tipText, src) || "Part of your own"

    function run(command) {
        command = command.trim()
        if (!command) return
        if (!allowed) return pinned = true
        Quickshell.execDetached(src.line(command))
        if (src.asks) again.restart()
    }
    Timer { id: again; interval: 400; onTriggered: src.go() }
    property bool pinned: false
    onWaitsChanged: if (!waits) pinned = false
    onClicked: button => {
        if (empty) { if (button === Qt.LeftButton) Panels.edit("", me.id, host.screenName) }
        else if (waits) pinned = !pinned
        else run(String(opt(button === Qt.MiddleButton ? "right" : "click")))
    }
    onScrolled: up => { if (allowed) run(String(opt(up ? "up" : "down"))) }

    Item {
        anchors.fill: parent
        visible: !root.empty
        Grid {
            id: row
            columns: root.vertical ? 1 : Math.max(1, root.pieces.length)
            x: root.vertical ? 0 : 0
            Repeater {
                id: all
                model: root.pieces.length
                BitPiece { root_: root }
            }
        }
        Item { // it waits for a yes
            id: lock
            visible: root.waits
            width: Math.round(16 * root.unit); height: width
            x: root.vertical ? (parent.width - width) / 2 : row.implicitWidth + 4
            y: root.vertical ? row.implicitHeight + 4 : (parent.height - height) / 2
            BitSign { anchors.centerIn: parent; symbol: "lock"; size: parent.width; color: Theme.amber; fill: root.pointed ? 1 : 0 }
        }
    }
    BitSign { // nothing in it yet
        id: sign
        anchors.centerIn: parent
        width: implicitWidth; height: implicitHeight
        visible: root.empty
        symbol: "construction"; size: Math.round(Math.min(root.host.thick - 8, 19 * root.unit)); color: root.pointed ? root.tone : Theme.dim
    }

    BitTip {
        target: root; host: root.host
        text: root.empty ? "Click to put it together" : root.waits ? "Click to see what it wants to run" : [Made.words(root.tipText, src), src.trouble].filter(Boolean).join("\n")
        wanted: root.pointed && text !== "" && !root.pinned
    }
    BitPopup {
        target: root; host: root.host; tone: Theme.amber
        wanted: root.pinned
        wait: 1
        OwnConsent { part: root.me; onDone: root.pinned = false }
    }
}
