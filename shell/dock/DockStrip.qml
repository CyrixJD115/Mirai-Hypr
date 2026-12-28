pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.services as II

// Laying out the four sections in resting coordinates keeps the icon under
// the pointer still, even as both sides of the strip stretch away from it.
Item {
    id: strip
    required property var dock
    required property bool tracking
    required property real pointer // along the fixed window, relative to its centre
    readonly property var cfg: dock.cfg
    readonly property bool vertical: dock.upright
    readonly property bool panel: cfg.design === "panel"
    readonly property bool spread: panel && cfg.spread
    readonly property real edge: cfg.design === "floating" ? 8 : 0
    readonly property real thick: dock.size + dock.pad * 2
    readonly property real span: vertical ? dock.height : dock.width
    readonly property real pitch: dock.pitch
    readonly property real space: cfg.separators === "none" ? 0 : pitch * 0.30
    readonly property real reach: 2.4 * pitch
    readonly property real inset: dock.pad + 1.28 * cfg.magnify * dock.size
    readonly property var layout: {
        const list = []
        let cursor = 0
        function add(key, kind, length, data) {
            list.push({key, kind, from: cursor, to: cursor + length, data})
            cursor += length
        }
        function divide(name) {
            if (cursor && space) add("divider:" + name, "divider", space, null)
        }
        if (cfg.launcher) add("start", "start", pitch, null)
        let group = ""
        for (const app of dock.apps) {
            const section = app.pinned ? "pins" : "running"
            if (group !== section) divide(section)
            group = section
            add("app:" + app.appId, "app", pitch, app)
        }
        const endApps = cursor
        if (dock.meters.length) {
            if (spread) cursor = Math.max(cursor, span - inset * 2 - pitch * dock.meters.length - (endApps ? space : 0))
            if (endApps) divide("meters")
            for (const key of dock.meters) add("meter:" + key, "meter", pitch, key)
        }
        return { list, length: cursor, endApps, beginMeters: cursor - pitch * dock.meters.length }
    }
    readonly property real origin: spread ? inset - span / 2 : -layout.length / 2
    // Avoid pushing a distant group along an otherwise empty panel.
    readonly property bool separated: spread && layout.beginMeters - layout.endApps > reach * 2
    property real strength: tracking && !dragged ? cfg.magnify * dock.size / pitch : 0
    Behavior on strength { NumberAnimation { duration: Theme.fast * 0.75; easing.type: Easing.OutCubic } }

    // Integral of (1 - x²)², saturated outside the lens. Moving shared slot
    // boundaries enlarges the targets with the artwork and never overlaps them.
    function project(at) {
        const base = origin + at
        if (!strength) return base
        const distance = at <= layout.endApps ? pointer - origin - layout.endApps : origin + layout.beginMeters - space - pointer
        const weight = separated ? 1 - Math.max(0, Math.min(1, distance / reach)) : 1
        const x = Math.max(-1, Math.min(1, (base - pointer) / reach))
        return base + weight * strength * reach * x * (1 - x*x * (2/3 - x*x / 5))
    }
    readonly property real first: panel ? -span / 2 : project(0) - dock.pad
    readonly property real last: panel ? span / 2 : project(layout.length) + dock.pad
    readonly property real gone: (1 - dock.out) * (thick + edge + 12)
    width: vertical ? thick : last - first
    height: vertical ? last - first : thick
    x: dock.side === "left" ? edge - gone : dock.side === "right" ? dock.width - width - edge + gone : span / 2 + first
    y: vertical ? span / 2 + first : dock.height - height - edge + gone
    visible: !dock.orbit && layout.list.length > 0
    opacity: dock.out > 0.001 ? 1 : 0

    Surface {
        id: backdrop
        anchors.fill: parent
        visible: strip.cfg.design !== "minimal"
        open: 0
        shown: Ui.awake && (!strip.cfg.unfold || strip.dock.shown)
        duration: strip.cfg.unfold ? Math.min(330, Motion.panelMs) : Motion.panelMs
        flat: !strip.vertical
        radius: strip.panel ? 0 : 22
        cut: strip.panel ? 0 : Math.min(16, strip.thick / 3)
        lit: strip.tracking && strip.cfg.spotlight ? 0.8 : 0
        // The highlight slides along the inward-facing edge of the glass.
        Item {
            readonly property real length: Math.min(strip.last - strip.first, strip.pitch * 3.5)
            readonly property real pos: Math.max(0, Math.min(strip.last - strip.first - length, strip.pointer - strip.first - length / 2))
            width: length; height: strip.thick - 4
            x: strip.vertical ? (parent.width - width) / 2 : pos
            y: strip.vertical ? pos + (width - height) / 2 : 2
            rotation: strip.dock.side === "left" ? 90 : strip.dock.side === "right" ? -90 : 0
            opacity: strip.cfg.spotlight && strip.tracking ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.fast } }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 0.5; color: Qt.alpha(Theme.neon, 0.13) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
            Trace { width: parent.width; height: 2 }
        }
    }
    // Keep targets still during a drag and change the saved order only on
    // release over another pin. Dropping outside cancels the gesture.
    property Item dragged: null
    property int delta: 0
    property real marker: 0
    function drag(item, point) {
        dragged = item
        dock.card_(null, false)
        delta = 0
        const along = (vertical ? point.y : point.x) + first - origin
        const across = vertical ? point.x : point.y
        if (across < -dock.pad || across > thick + dock.pad) return
        const pins = layout.list.filter(slot => slot.data?.pinned)
        const from = pins.findIndex(slot => slot.data.appId === item.app.appId)
        const to = pins.findIndex(slot => slot.from <= along && along < slot.to)
        if (from < 0 || to < 0 || from === to) return
        delta = to - from
        marker = origin + (delta < 0 ? pins[to].from : pins[to].to) - first
    }
    function drop(commit) {
        const id = dragged?.app?.appId
        dragged = null
        if (commit && id && delta) II.TaskbarApps.movePin(id, delta)
        delta = 0
    }
    Rectangle {
        z: 1; radius: 2; color: Theme.neon
        visible: !!strip.dragged && strip.delta !== 0
        width: strip.vertical ? strip.dock.size : 3
        height: strip.vertical ? 3 : strip.dock.size
        x: strip.vertical ? strip.dock.pad : strip.marker - 1.5
        y: strip.vertical ? strip.marker - 1.5 : strip.dock.pad
    }
    property var hits: []
    Reveal {
        frame: backdrop
        active: true
        Repeater {
            model: ScriptModel { objectProp: "key"; values: strip.layout.list }
            onItemAdded: (_, item) => strip.hits = [...strip.hits, item.hit]
            onItemRemoved: (_, item) => strip.hits = strip.hits.filter(hit => hit !== item.hit)
            Loader {
                id: cell
                required property var modelData
                readonly property Region hit: Region { item: cell }
                readonly property real begin: strip.project(modelData.from)
                readonly property real along: strip.project(modelData.to) - begin
                readonly property real extra: Math.max(0, along - strip.pitch)
                readonly property real across: strip.dock.size + extra
                width: strip.vertical ? across : along
                height: strip.vertical ? along : across
                x: strip.vertical ? strip.dock.pad - (strip.dock.side === "right" ? extra : 0) : begin - strip.first
                y: strip.vertical ? begin - strip.first : strip.dock.pad - extra
                sourceComponent: modelData.kind === "divider" ? divider : modelData.kind === "meter" ? meter : icon
                Component {
                    id: icon
                    DockItem {
                        dock: strip.dock
                        track: strip
                        launcher: cell.modelData.kind === "start"
                        app: cell.modelData.data
                        zoom: cell.across / strip.dock.size
                    }
                }
                Component {
                    id: meter
                    DockMeter { dock: strip.dock; metric: cell.modelData.data }
                }
                Component {
                    id: divider
                    Item {
                        id: separator
                        readonly property bool sliced: strip.cfg.separators === "slice"
                        visible: strip.cfg.separators !== "space"
                        rotation: (strip.vertical ? 90 : 0) + (sliced ? 17 : 0)
                        Row {
                            anchors.centerIn: parent
                            spacing: 3
                            Repeater {
                                model: separator.sliced ? 2 : 1
                                Rectangle {
                                    required property int index
                                    antialiasing: separator.sliced
                                    width: 1; height: strip.dock.size * 0.71
                                    color: Qt.alpha(index ? Theme.neon : Theme.dim, index ? 0.65 : 0.8)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
