pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.core
import qs.parts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// One panel on one screen: the window at the edge, when it is seen, and its shape.
// The parts are in Strip. For them this is the `host`, see docs/PANELS.md.
PanelWindow {
    id: root
    required property string modelData // "panel@screen"
    readonly property string key: modelData
    readonly property string pid: modelData.split("@")[0]
    readonly property string screenName: modelData.slice(pid.length + 1)
    // The last one there was, while it is taken away.
    readonly property var me: Panels.panel(pid) ?? last
    property var last: null
    onMeChanged: if (me) last = me
    readonly property bool leaving: !Panels.shown.includes(key)
    function opt(key) { return Panels.panelOpt(me, key) }

    // In a drawer: it comes out from under the panel that has the drawer, beside it.
    readonly property bool inner: !!me?.within
    readonly property var up: inner ? Panels.views[Panels.home(me.within) + "@" + screenName] ?? null : null
    property real base: 0 // from the screen's edge to that one's inner edge
    property real middle: 0 // of the drawer, along the edge
    Binding { target: root; property: "base"; when: !!root.up; value: root.up?.inset ?? 0; restoreMode: Binding.RestoreNone }
    Binding { target: root; property: "middle"; when: !!root.up; value: root.up?.middleOf(root.me?.within) ?? 0; restoreMode: Binding.RestoreNone }
    readonly property real inset: inner ? base + depth : edge === "top" ? origin.y - screen.y + depth : edge === "left" ? origin.x - screen.x + depth
        : edge === "bottom" ? screen.y + screen.height - origin.y - height + depth : screen.x + screen.width - origin.x - width + depth
    function middleOf(id) {
        const s = strip.slotOf(id);
        return (vertical ? origin.y - screen.y : origin.x - screen.x) + begin + (s ? strip.project(s.rest + s.size / 2) : length / 2);
    }

    // ---- shape and size ----

    readonly property string edge: opt("edge")
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property bool far: edge === "bottom" || edge === "right"
    readonly property string asked: opt("design")
    readonly property bool joined: asked === "floating" && opt("adapt") && !Panels.editing && touched
    readonly property string design: asked
    readonly property bool lifted: asked === "floating" || asked === "islands" || (asked === "bare" && fits)
    readonly property real thick: opt("thick")
    readonly property real icon: Math.max(12, Math.min(opt("icon"), thick - 6))
    readonly property real textScale: opt("text") / 100
    readonly property real magnify: opt("magnify")
    readonly property real pad: opt("pad")
    readonly property color tone: ({ accent: Theme.neon, second: Theme.peri, text: Theme.fg, amber: Theme.amber, red: Theme.rose, green: Theme.mint, violet: Theme.violet })[opt("tone")] ?? Theme.neon
    readonly property real margin: lifted ? opt("margin") : 0
    property real lift: joined ? 0 : margin // on its way when it joins the edge
    Behavior on lift { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
    readonly property real depth: thick + (joined ? 0 : margin)
    readonly property int away: edge === "top" ? Edges.Bottom : edge === "bottom" ? Edges.Top : edge === "left" ? Edges.Right : Edges.Left

    // Along the edge.
    readonly property real span: vertical ? height : width
    readonly property bool fits: opt("fit") === "content"
    readonly property bool sloped: asked === "notch" || asked === "wave"
    readonly property bool cast: sloped || asked === "arch"
    readonly property real ends: sloped ? Math.min(opt("slope"), span / 6) : 0 // the slopes are outside of what the parts have
    readonly property real most: Math.max(0, span - 2 * margin - 2 * ends)
    // `given` never asks the parts, so that they can ask it.
    readonly property real given: opt("fit") === "custom" ? Math.min(most, span * opt("length") / 100) : span - 2 * lift - 2 * ends
    readonly property real length: opt("fit") !== "content" ? given : inner ? Math.max(strip.plan.total, Panels.editing ? 140 : thick) : strip.plan.total
    readonly property real begin: {
        const free = span - length;
        if (inner) return Math.max(Math.min(6, free / 2), Math.min(free - 6, middle - length / 2));
        const at = opt("fit") === "fill" ? free / 2 : ({ start: ends + (lifted ? lift : 0), end: free - ends - (lifted ? lift : 0) })[opt("align")] ?? free / 2;
        return Math.max(0, Math.min(Math.max(0, free), at + (opt("fit") === "fill" ? 0 : opt("shift"))));
    }
    readonly property bool whole: length >= span - 1
    // Where it meets one on the next edge, both become one frame: the one that
    // has the whole edge draws the corner, further in, and the other none.
    readonly property bool frames: hugs && whole && mode === "always"
    readonly property bool longest: whole && span >= (vertical ? screen.height : screen.width) - 1
    function meets(at) {
        if (!frames) return 0;
        const edge = vertical ? (at ? "bottom" : "top") : at ? "right" : "left";
        return Object.values(Panels.views).filter(v => v && v !== root && v.screenName === screenName && v.edge === edge && v.frames && v.shown && v.longest !== longest).reduce((sum, v) => sum + v.depth, 0);
    }
    readonly property var next: [meets(0), meets(1)]

    // ---- when it is seen ----

    readonly property string mode: opt("hide")
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property bool bare: (monitor?.activeWorkspace?.toplevels.values.length ?? 0) === 0
    readonly property var near: { // the windows here, as [x, y, width, height] on this screen, and whether they float
        if (mode !== "dodge" && !opt("adapt")) return [];
        const m = HyprlandData.monitors.find(m => m.name === screenName);
        const here = o => o.workspace.id === m?.activeWorkspace?.id || (m?.specialWorkspace?.id && o.workspace.id === m.specialWorkspace.id);
        return HyprlandData.windowList.filter(o => o.mapped !== false && !o.hidden && here(o)).map(o => ({ at: [o.at[0] - screen.x, o.at[1] - screen.y, o.size[0], o.size[1]], floats: o.floating }));
    }
    readonly property rect home: { // where it is when it is out, on the screen
        const d = thick + margin, W = screen.width, H = screen.height;
        return vertical ? Qt.rect(far ? W - d : 0, begin, d, length) : Qt.rect(begin, far ? H - d : 0, length, d);
    }
    // Tiled ones reach the edge as soon as the panel leaves it, and Hyprland does not tell when.
    readonly property bool touched: near.some(o => !o.floats || (o.at[0] < home.x + home.width && o.at[0] + o.at[2] > home.x && o.at[1] < home.y + home.height && o.at[1] + o.at[3] > home.y))
    property bool superShow: false
    Timer { id: superWait; interval: 140; onTriggered: root.superShow = true }
    Connections {
        target: GlobalStates
        enabled: root.mode !== "always" && root.opt("super")
        function onSuperDownChanged() { if (GlobalStates.superDown) superWait.restart(); else { superWait.stop(); root.superShow = false } }
    }
    property var holders: []
    readonly property bool holding: holders.length > 0
    function hold(item, on) {
        if (on === holders.includes(item)) return;
        holders = on ? [...holders, item] : holders.filter(i => i !== item && i);
    }
    readonly property bool hovered: hover.hovered
    // A finger does not hover: one touch brings it out, and it stays a moment after the last.
    property bool fingered: false
    Timer { id: finger; interval: 3500; onTriggered: root.fingered = false }
    TapHandler {
        acceptedDevices: PointerDevice.TouchScreen
        onPressedChanged: { root.fingered = true; if (pressed) finger.stop(); else finger.restart() }
    }
    readonly property bool called: entered || fingered || holding || superShow || Panels.editing || Panels.drag !== null
    property bool lingering: false
    onCalledChanged: if (called) { linger.stop(); lingering = true } else linger.restart()
    property bool entered: false // long enough at the edge to mean it
    onHoveredChanged: if (!hovered) { edgeWait.stop(); entered = false } else if (shown) entered = true; else edgeWait.restart()
    Timer { id: edgeWait; interval: Math.max(1, root.opt("edgeWait")); onTriggered: root.entered = true }
    Timer { id: linger; interval: root.opt("leaveWait"); onTriggered: root.lingering = false }
    readonly property bool shown: arrived && !leaving && GlobalStates.barOpen && (inner || mode === "always" || mode === "below" || lingering || (mode === "dodge" && !touched))
    property bool arrived: false
    property real out: shown ? 1 : 0
    onOutChanged: if (out === 0 && leaving) Panels.gone(key)
    onLeavingChanged: if (leaving && out === 0) Panels.gone(key)
    Behavior on out { NumberAnimation { duration: Theme.slow * (root.shown ? 1.3 : 1); easing.type: root.shown ? Easing.OutCubic : Easing.InCubic } }
    readonly property bool covered: monitor?.activeWorkspace?.hasFullscreen ?? false
    readonly property bool awake: visible && out > 0 && !covered

    // ---- the window ----

    screen: Quickshell.screens.find(s => s.name === screenName) ?? Quickshell.screens[0]
    visible: !GlobalStates.screenLocked && !!me && (!arrived || GlobalStates.barOpen || out > 0)
    color: "transparent"
    anchors { top: root.edge !== "bottom"; bottom: root.edge !== "top"; left: root.edge !== "right"; right: root.edge !== "left" }
    readonly property real beyond: Math.max(magnify > 0 ? icon * magnify + 16 : 0, hugs ? Appearance.rounding.screenRounding : 0, asked === "arch" ? opt("slope") + 4 : 0, asked === "orbit" ? orbitRoom : 0, Panels.editing ? 40 : 14)
    readonly property real orbitRoom: 340
    implicitWidth: thick + margin + beyond
    implicitHeight: thick + margin + beyond
    margins {
        top: root.inner && root.edge === "top" ? root.base : 0; bottom: root.inner && root.edge === "bottom" ? root.base : 0
        left: root.inner && root.edge === "left" ? root.base : 0; right: root.inner && root.edge === "right" ? root.base : 0
    }
    exclusiveZone: inner ? -1 : !leaving && GlobalStates.barOpen && mode === "always" ? depth : 0
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "furarchy-panel:" + pid
    mask: Region { item: root.covered ? null : grip; regions: root.magnify > 0 && root.shown && strip.strength > 0 ? strip.hits : [] }

    Component.onCompleted: { last = me; arrived = true; Panels.enlist(root); GlobalFocusGrab.addPersistent(root) }
    Component.onDestruction: { Panels.dismiss(root); GlobalFocusGrab.removePersistent(root) }

    // Hyprland says where the window is; other panels may have pushed it aside.
    readonly property point origin: {
        if (inner) return Qt.point(screen.x + (edge === "right" ? screen.width - base - width : edge === "left" ? base : 0), screen.y + (edge === "bottom" ? screen.height - base - height : edge === "top" ? base : 0));
        const all = HyprlandData.layers?.[screenName]?.levels ?? {};
        for (const level of Object.values(all)) { const l = level.find(l => l.namespace === "furarchy-panel:" + pid); if (l) return Qt.point(l.x, l.y) }
        return Qt.point(screen.x + (edge === "right" ? screen.width - width : 0), screen.y + (edge === "bottom" ? screen.height - height : 0));
    }
    readonly property string stands: [edge, width, height, exclusiveZone].join(" ")
    onStandsChanged: Panels.measure()
    function toDesktop(x, y) { return Qt.point(origin.x + x, origin.y + y) }
    function toScreen(x, y) { return Qt.point(origin.x - screen.x + x, origin.y - screen.y + y) }
    function places() { const p = toDesktop(trunk.x, trunk.y); return { x: Math.round(p.x), y: Math.round(p.y), width: Math.round(trunk.width), height: Math.round(trunk.height), shown: shown, parts: strip.places(), left: strip.plan.crowded } }
    /// The place among the parts for a point of the desktop, or -1 when it is not on this panel.
    function dropAt(x, y) {
        const px = x - origin.x, py = y - origin.y, along = vertical ? py : px, across = vertical ? px : py;
        const inside = far ? (vertical ? width : height) - across : across;
        if (inside < (inner ? 0 : -10) || inside > depth + 26 || along < begin - 40 || along > begin + length + 40) return -1;
        return strip.indexAt(along - begin);
    }
    /// The drawer at a point of the desktop that is on this panel.
    function drawerAt(x, y) {
        const px = x - origin.x, py = y - origin.y, s = strip.slotAt((vertical ? py : px) - begin);
        return s?.kind === "drawer" ? s.me.id : "";
    }
    readonly property var islandAt: {
        const s = strip.islandSlot;
        return s && mode === "always" && !vertical ? { edge: edge, centre: origin.x - screen.x + begin + s.rest + s.size / 2, thick: thick, from: joined ? 0 : margin } : null;
    }

    HoverHandler { id: hover; blocking: false }
    readonly property real pointer: hovered && shown ? (vertical ? hover.point.position.y : hover.point.position.x) : -1
    function project(at) { return strip.project(at) }

    // Where it can be touched: all of it, or a line at the edge while it is away.
    Item {
        id: grip
        readonly property real deep: root.shown ? root.depth + (root.asked === "orbit" ? 0 : 4) : 3
        x: root.asked === "orbit" && root.shown && orbit.item ? orbit.item.shape.x : root.vertical ? (root.far ? root.width - deep : 0) : trunk.x
        y: root.asked === "orbit" && root.shown && orbit.item ? orbit.item.shape.y : root.vertical ? trunk.y : (root.far ? root.height - deep : 0)
        width: root.asked === "orbit" && root.shown && orbit.item ? orbit.item.shape.width : root.vertical ? deep : trunk.width
        height: root.asked === "orbit" && root.shown && orbit.item ? orbit.item.shape.height : root.vertical ? trunk.height : deep
    }

    Item {
        id: trunk
        readonly property real a: root.begin + (root.fits ? strip.project(0) : 0)
        readonly property real b: root.begin + (root.fits ? strip.project(root.length) : root.length)
        readonly property real gone: (1 - root.out) * (root.thick + root.lift + 14)
        readonly property real across: root.lift - gone
        x: root.vertical ? (root.far ? root.width - root.thick - across : across) : a
        y: root.vertical ? a : (root.far ? root.height - root.thick - across : across)
        width: root.vertical ? root.thick : Math.max(0, b - a)
        height: root.vertical ? Math.max(0, b - a) : root.thick
        visible: root.asked !== "orbit" || Panels.editing
        opacity: root.out > 0.001 ? 1 : 0

        // Along the edge, plain or with corners cut into the desktop.
        readonly property color glass: Qt.alpha(Appearance.colors.colLayer0, Appearance.colors.colLayer0.a * root.opt("opacity") / 100)
        Item {
            anchors.fill: parent
            visible: root.hugs || root.asked === "plain"
            Rectangle { anchors.fill: parent; color: trunk.glass }
            Rectangle { // the inner edge
                visible: root.opt("trace")
                x: root.edge === "left" ? parent.width - 1 : 0; y: root.edge === "top" ? parent.height - 1 : 0
                width: root.vertical ? 1 : parent.width; height: root.vertical ? parent.height : 1
                color: Qt.alpha(root.tone, 0.16)
            }
            Repeater {
                model: root.hugs ? 2 : 0
                RoundCorner {
                    required property int index
                    readonly property bool second: index === 1
                    implicitSize: Appearance.rounding.screenRounding
                    color: trunk.glass
                    // At the screen's own corner it is inside; a shorter panel ends in a slope outwards.
                    readonly property bool inside: root.whole
                    property real by: root.longest ? root.next[index] : 0
                    Behavior on by { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                    visible: root.longest || root.next[index] === 0
                    x: root.vertical ? (root.far ? -width : parent.width) : second ? (inside ? parent.width - width - by : parent.width) : (inside ? by : -width)
                    y: !root.vertical ? (root.far ? (inside ? -height : parent.height - height) : (inside ? parent.height : 0)) : second ? (inside ? parent.height - height - by : parent.height) : (inside ? by : -height)
                    corner: root.vertical ? (root.far ? (second === inside ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.TopRight) : (second === inside ? RoundCorner.CornerEnum.BottomLeft : RoundCorner.CornerEnum.TopLeft))
                        : root.far ? (second === inside ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.BottomLeft) : (second === inside ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.TopLeft)
                }
            }
        }
        Loader { // cut from one piece
            anchors.fill: parent
            active: root.cast
            sourceComponent: Slab { edge: root.edge; form: root.asked; slope: root.asked === "arch" ? root.opt("slope") : root.ends; fill: trunk.glass; tone: root.tone; line: root.opt("trace"); glow: root.opt("glow"); shown: root.out }
        }
        // A sheet of light, floating.
        Surface {
            id: sheet
            anchors.fill: parent
            visible: root.asked === "floating"
            readonly property real away: root.margin > 0 ? root.lift / root.margin : 1
            cut: Math.min(root.opt("cut") * away, root.thick / 2.5)
            radius: 20 * away
            body: 0.97 * root.opt("opacity") / 100
            glow: root.opt("glow"); tone: root.tone
            flat: !root.vertical
            open: 0
            shown: Ui.awake && (!root.opt("unfold") || root.shown)
            lit: root.opt("spotlight") && root.hovered ? 0.8 : 0
        }
        // One for each group between the flexible spaces.
        Repeater {
            model: root.asked === "islands" ? root.islands : 0
            Surface {
                required property int index
                readonly property var at: root.islands_[index] ?? [0, 0]
                property real from: at[0]
                property real to: at[1]
                Behavior on from { enabled: strip.settled; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                Behavior on to { enabled: strip.settled; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                readonly property real a: strip.project(from) - trunk.a + root.begin
                readonly property real b: strip.project(to) - trunk.a + root.begin
                x: root.vertical ? 0 : a; y: root.vertical ? a : 0
                width: root.vertical ? parent.width : Math.max(0, b - a); height: root.vertical ? Math.max(0, b - a) : parent.height
                cut: Math.min(root.opt("cut"), root.thick / 2.5); radius: 20
                body: 0.97 * root.opt("opacity") / 100; glow: root.opt("glow"); tone: root.tone
                flat: !root.vertical; open: 0; shown: Ui.awake && to > from
                lit: root.opt("spotlight") && root.pointer >= a + trunk.a && root.pointer <= b + trunk.a ? 0.8 : 0
            }
        }
        Trace { // the light on the edge turned to the desktop
            visible: root.opt("trace") && root.asked !== "bare" && root.asked !== "islands" && root.asked !== "arch"
            readonly property real long: Math.min(900, root.length * 0.6)
            width: long; height: 1
            rotation: root.vertical ? 90 : 0
            x: root.vertical ? (root.far ? 0 : parent.width) - long / 2 : (parent.width - long) / 2
            y: root.vertical ? parent.height / 2 : root.far ? 0 : parent.height - 1
            tone: root.tone
            strength: Ui.focused === root.screenName ? 1 : 0
            Behavior on strength { NumberAnimation { duration: Theme.slow } }
        }
        Item { // it follows the pointer
            id: beam
            readonly property real long: Math.min(root.length, root.icon * 4)
            visible: root.opt("spotlight") && root.asked !== "bare" && opacity > 0
            opacity: root.pointer >= 0 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.fast } }
            property real at: 0
            Binding on at { when: root.pointer >= 0; value: Math.max(0, Math.min((root.vertical ? trunk.height : trunk.width) - beam.long, root.pointer - trunk.a - beam.long / 2)); restoreMode: Binding.RestoreNone }
            x: root.vertical ? (trunk.width - long) / 2 : at; y: root.vertical ? at + (long - trunk.width) / 2 : 1
            width: long; height: root.thick - 2
            rotation: root.vertical ? 90 : 0
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 0.5; color: Qt.alpha(root.tone, 0.13) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
        }
        MouseArea { // the free places
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            enabled: !Panels.editing
            onClicked: event => {
                if (event.button === Qt.RightButton) { const p = mapToItem(null, event.x, event.y), at = root.toScreen(p.x, p.y); return Panels.menu(root.screenName, at.x, at.y, root.pid, "") }
                Panels.act(root.opt(event.button === Qt.LeftButton ? "click" : "middle"), root.opt("command"), root.screenName);
            }
            onWheel: event => {
                const at = root.vertical ? event.y / height : event.x / width;
                Panels.scroll(root.opt(at < 0.5 ? "wheelStart" : "wheelEnd"), event.angleDelta.y > 0);
            }
        }
    }
    DropArea { // files and apps, wherever no part takes them itself
        anchors.fill: parent
        enabled: !Panels.editing
        function id(drop) {
            if (drop.formats.includes("application/x-mirai-app")) return drop.getDataAsString("application/x-mirai-app");
            const one = drop.hasUrls && drop.urls.length === 1 ? decodeURIComponent(String(drop.urls[0])) : "";
            return one.endsWith(".desktop") ? one.split("/").pop().replace(/\.desktop$/, "") : "";
        }
        function over(drag) { const p = root.toDesktop(drag.x, drag.y); Panels.dragTo(p.x, p.y) }
        property bool holds: false
        function hold(on) { if (holds !== on) { holds = on; root.hold(this, on) } }
        onEntered: drag => {
            drag.accepted = drag.hasUrls || drag.formats.includes("application/x-mirai-app");
            if (!drag.accepted) return;
            hold(true);
            Panels.carry(id(drag));
            over(drag);
        }
        onPositionChanged: drag => over(drag)
        onExited: { hold(false); Panels.leaveDrag(root.key) }
        onDropped: drop => { Panels.carry(id(drop)); over(drop); drop.accept(Qt.CopyAction); Panels.putDown(drop.urls); hold(false) }
        Component.onDestruction: hold(false)
    }
    Item { // the parts, from where the panel begins at rest
        x: root.vertical ? trunk.x : root.begin
        y: root.vertical ? root.begin : trunk.y
        width: root.vertical ? root.thick : root.length
        height: root.vertical ? root.length : root.thick
        visible: trunk.visible
        opacity: trunk.opacity
        Reveal {
            frame: sheet
            active: sheet.visible && !strip.settled // later it would cut off what grows out of it
            Strip { id: strip; anchors.fill: parent; host: root }
        }
        MaterialSymbol { // an empty drawer
            anchors.centerIn: parent
            visible: root.inner && !Panels.editing && strip.settled && strip.plan.total <= root.pad * 2 + 1
            text: "add"; iconSize: Math.round(Math.min(24, root.thick * 0.5)); color: fresh.containsMouse ? root.tone : Theme.dim
            MouseArea { id: fresh; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Sounds.play("press"); Panels.edit(root.pid, "", root.screenName) } }
        }
    }
    readonly property bool hugs: asked === "hug"
    // From end to end of each group, for `islands`.
    readonly property var islands_: {
        if (asked !== "islands") return [];
        const out = [], flex = strip.plan.flex;
        let from = 0;
        const total = fits ? strip.plan.total : length;
        for (const [a, b] of flex) { if (a - from > 4 + pad) out.push([from, a]); from = b }
        if (total - from > 4 + pad) out.push([from, total]);
        return out;
    }
    readonly property int islands: islands_.length

    Loader {
        id: orbit
        anchors.fill: parent
        active: root.asked === "orbit" && !Panels.editing
        Component.onCompleted: wear()
        onActiveChanged: wear()
        function wear() { if (active) setSource(Qt.resolvedUrl("Orbit.qml"), { host: root, me: Qt.binding(() => root.me?.parts.find(q => q.kind === "apps") ?? { id: "", kind: "apps", set: {} }) }) }
    }
    Loader {
        id: frame
        anchors.fill: parent
        z: 10
        active: Panels.editing
        onActiveChanged: wear()
        Component.onCompleted: wear()
        function wear() { if (active) setSource(Qt.resolvedUrl("edit/Frame.qml"), { host: root }) }
    }
    /// Where the visible panel is in this window, for what is drawn around it.
    readonly property alias trunk: trunk
    readonly property alias strip: strip
}
