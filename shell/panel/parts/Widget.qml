import QtQuick
import qs.core
import qs.panel
import qs.widgets
import qs.parts as Mirai

// A widget of the desktop: small in the panel, or behind an icon that opens it.
// Each has options of its own, kept in this part as `own.<key>`.
BitPart {
    id: root
    readonly property string kind: String(opt("widget"))
    readonly property var type: Widgets.types[kind] ?? null
    readonly property string trouble: !Widgets.catalogReady ? "" : kind === "" ? "Click to choose a widget"
        : !type ? "There is no widget called " + kind : type.broken || (inside.status === Loader.Error || big?.status === Loader.Error ? "It cannot be shown. The shell's log says why." : "")
    readonly property var entry: {
        const set = {}
        for (const k of Object.keys(me.set)) if (k.startsWith(Own.mark)) set[k.slice(Own.mark.length)] = me.set[k]
        return { id: me.id, kind: kind, screen: host.screenName, tone: opt("tone"), back: "none", scale: 1, opacity: 1, set: set }
    }
    function change(key, value) { Own.set(me.id, Own.mark + key, value) }

    // ---- in the panel ----

    readonly property string how: opt("how")
    readonly property bool fine: kind !== "" && !!type && !type.broken
    readonly property real wide: inside.item?.implicitWidth ?? 0
    readonly property real tall: inside.item?.implicitHeight ?? 0
    readonly property real deepest: Math.max(12, host.thick - 6)
    readonly property real factor: { // to the thickness, and to the room along
        if (wide <= 0 || tall <= 0) return 0
        const [across, along] = vertical ? [wide, tall] : [tall, wide]
        return Math.min(1.5, deepest / across, room / along)
    }
    // Letters of 12 are to stay above 7. Once it has shrunk to an icon it is
    // only measured again when something it depends on changes.
    property bool small: false
    readonly property bool tries: fine && how !== "icon" && !small
    readonly property bool shows: tries && inside.status === Loader.Ready && factor > 0
    function weigh() { if (how === "auto" && tries && inside.status === Loader.Ready && wide > 0 && tall > 0 && isFinite(factor) && factor < 0.6) small = true }
    onFactorChanged: Qt.callLater(weigh)
    readonly property string about: [kind, how, host.thick, vertical, JSON.stringify(entry.set)].join(" ")
    onAboutChanged: small = false
    WidgetHost {
        id: inside
        active: root.tries && !!root.type
        entry: root.entry
        surface: "panel"; screenName: root.host.screenName
        still: !root.awake; away: !root.awake
        availableWidth: isFinite(root.room) ? root.room : 600
        change: root.change
        visible: root.shows
        anchors.centerIn: parent
        width: root.wide; height: root.tall
        scale: root.factor
    }

    // ---- behind an icon ----

    readonly property bool iconic: !shows && (!tries || inside.status !== Loader.Loading)
    readonly property string symbol: trouble && kind !== "" ? "error" : opt("symbol").trim() || type?.symbol || "widgets"
    readonly property real sign: Math.round(Math.min(host.thick - 8, 20 * unit))
    readonly property bool labelled: opt("label") && !vertical && fine
    implicitWidth: shows && !vertical ? wide * factor : vertical ? host.thick : row.implicitWidth
    implicitHeight: shows && vertical ? tall * factor : vertical ? sign : host.thick
    Accessible.role: Accessible.Button
    Accessible.name: trouble || type?.title || "Widget"
    Row {
        id: row
        visible: root.iconic
        anchors.centerIn: parent
        spacing: Math.round(5 * root.unit)
        BitSign { anchors.verticalCenter: parent.verticalCenter; symbol: root.symbol; size: root.sign; fill: popup.open ? 1 : 0; color: root.trouble ? Theme.amber : root.pointed || popup.open ? root.tone : Theme.fg }
        Mirai.Label { visible: root.labelled; anchors.verticalCenter: parent.verticalCenter; text: root.type?.title ?? ""; font.pixelSize: root.mid; track: 0.3; color: root.pointed || popup.open ? root.tone : Theme.fg }
    }
    property bool pinned: false
    onClicked: button => {
        if (button !== Qt.LeftButton) return
        if (trouble) Panels.edit("", me.id, host.screenName)
        else pinned = !pinned
    }
    onKindChanged: pinned = false

    property Item big: null
    BitTip { target: root; host: root.host; text: root.trouble || (root.shows ? "" : root.type?.title ?? ""); wanted: root.pointed && text !== "" && (root.trouble !== "" || !root.opt("peek")) && !popup.open }
    BitPopup {
        id: popup
        target: root; host: root.host; tone: root.tone
        wait: root.pinned ? 1 : 260
        wanted: root.fine && (root.pinned || (root.opt("peek") && root.iconic && root.pointed))
        Item {
            readonly property real by: root.opt("scale") / 100
            implicitWidth: Math.max(40, (whole.item?.implicitWidth ?? 0) * by); implicitHeight: Math.max(30, (whole.item?.implicitHeight ?? 0) * by)
            WidgetHost {
                id: whole
                entry: root.entry
                surface: "panel"; screenName: root.host.screenName
                availableWidth: 900
                change: root.change
                anchors.centerIn: parent
                width: item?.implicitWidth ?? 0; height: item?.implicitHeight ?? 0
                scale: parent.by
                Component.onCompleted: root.big = this
                Component.onDestruction: if (root.big === this) root.big = null
            }
            Mirai.Label { anchors.centerIn: parent; visible: whole.problem !== ""; text: whole.problem; color: Theme.amber }
        }
    }
}
