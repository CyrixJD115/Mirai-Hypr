import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.core
import qs.parts
import qs.panel
import qs.modules.common
import qs.modules.ii.overview
import qs.services as II

// One pill that is what you need at the moment: workspaces and time, the song,
// a running timer or recording, a notification. A click opens it. It hangs
// below the bar; over windows it folds to a line once you have seen it.
Variants {
    model: Config.options.island.enable && Config.options.island.screens === "main" ? [Quickshell.screens[0]] : Quickshell.screens

    PanelWindow {
        id: root
        required property var modelData
        readonly property var cfg: Config.options.island
        readonly property bool here: cfg.screens === "main" || Ui.focused === modelData.name
        // In the bar's place, or on its own below it.
        readonly property var spot: GlobalStates.barOpen ? Panels.islandSpot(modelData.name) : null
        readonly property bool inBar: spot !== null
        readonly property bool low: inBar && spot.edge === "bottom"
        readonly property bool open: IslandState.open && IslandState.monitor === modelData.name
        readonly property bool centered: open && IslandState.expanded
        // Resize the layer once for the flight. Return the idle surface to its
        // small buffer after landing, without unmapping or stealing more input.
        property real flight: centered ? 1 : 0
        onFlightChanged: {
            if (flight === 1) Qt.callLater(() => {
                if (root.centered && search.item) pill.landingHeight = search.item.implicitHeight + 30
            })
            else if (flight === 0) pill.landingHeight = 0
        }
        Behavior on flight { NumberAnimation { duration: Theme.slow; easing.type: Easing.InOutCubic } }
        readonly property bool enlarged: open || flight > 0 || search.active
        readonly property bool bare: (Hyprland.monitorFor(modelData)?.activeWorkspace?.toplevels.values.length ?? 0) === 0
        property bool fresh: true // something is new
        readonly property bool tucked: !inBar && cfg.tuck && mode === "small" && !fresh && !bare && !pointer.hovered
        // What makes it show itself again.
        readonly property string news: [Live.player?.trackTitle, Live.playing, Live.power, Paw.filming, Paw.paused, Paw.finishing, Paw.left > 0, small.timer, small.watch, small.tasks.length, Live.listening, Live.writing, II.SongRec.running].join()
        onNewsChanged: { fresh = true; calm.restart() }
        Timer { id: calm; interval: root.cfg.tuckAfter * 1000; running: true; onTriggered: root.fresh = false }
        readonly property string mode: open ? "search" : cfg.enable && !IslandState.open && here && Live.note ? "note" : "small"

        function place() {
            const seen = visible && pill.visible, s = modelData
            return { x: Math.round(s.x + (s.width - width) / 2 + pill.x), y: Math.round(s.y + (low ? s.height - height : 0) + pill.y), width: seen ? Math.round(pill.width) : 0, height: Math.round(pill.height) }
        }
        Component.onCompleted: IslandState.pills[modelData.name] = root
        Component.onDestruction: if (IslandState.pills[modelData.name] === root) delete IslandState.pills[modelData.name]

        screen: modelData
        // Above the bar, whichever of them came first; so it has to make room
        // for fullscreen windows by itself.
        readonly property bool covered: Hyprland.monitorFor(modelData)?.activeWorkspace?.hasFullscreen ?? false
        visible: !GlobalStates.screenLocked && (cfg.enable || open) && (!covered || mode !== "small")
        color: "transparent"
        anchors { top: !low; bottom: low }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "furarchy-island"
        WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        implicitWidth: Math.min(modelData.width, enlarged ? 1024 : 760)
        implicitHeight: Math.min(modelData.height, enlarged ? modelData.height : 420)
        mask: Region { item: pill.visible ? grip : null }
        // Looked at only while it is folded, and seldom.
        property real far: 0
        Timer { interval: 2000; repeat: true; triggeredOnStart: true; running: root.tucked && Live.playing; onTriggered: { const p = Live.player; if (p) { p.positionChanged(); root.far = p.length > 0 ? Math.min(1, p.position / p.length) : 1 } } }
        // The compositor must commit the new layer size and keyboard mode
        // before grabbing clicks outside. Otherwise the first grab is cleared.
        Timer { id: settling; interval: 65; running: root.open }
        HyprlandFocusGrab { windows: [root]; active: root.open && !settling.running; onCleared: if (root.open) IslandState.close() }

        Item { // a little larger than a folded one, to be found
            id: grip
            anchors.horizontalCenter: pill.horizontalCenter
            y: root.low ? pill.y - (root.tucked ? 8 : 0) : pill.y - (root.tucked ? 4 : 0)
            width: pill.width; height: pill.height + (root.tucked ? 12 : 0)
            HoverHandler { id: pointer }
        }
        Rectangle {
            id: pill
            readonly property Item inside: root.mode === "search" ? search.item : root.mode === "note" ? note.item : small
            readonly property bool wanted: root.mode !== "small" || root.inBar || small.busy
            property real off: root.inBar ? root.spot.from + (root.spot.thick - 32) / 2 : (above > 0 ? above + (root.tucked ? 2 : 6) : 8)
            readonly property real above: Panels.reach(root.modelData.name, "top")
            Behavior on off { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            property real rest: wanted ? 0 : -(off + 50)
            Behavior on rest { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            visible: wanted || rest > -(off + 49)
            x: (root.width - width) / 2 + aside * (1 - root.flight)
            // Where its part of the panel is, as far as this window goes.
            property real aside: root.inBar && !root.open ? Math.max(-(root.width - width) / 2, Math.min((root.width - width) / 2, root.spot.centre - root.modelData.width / 2)) : 0
            Behavior on aside { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            readonly property real edge: root.low ? root.height - height - off - rest : off + rest
            // Center the floating island on arrival. Hold the toolbar still while
            // switching tools, typing or receiving a notification, space permitting.
            property real landingHeight: 0
            readonly property real middle: Math.max(0, Math.min(root.height - height - 12,
                (root.height - (landingHeight || height)) / 2))
            y: Math.round(edge * (1 - root.flight) + middle * root.flight)
            width: root.tucked ? 150 : (inside?.width ?? 100) + (root.mode === "small" ? 30 : 36)
            height: root.tucked ? 5 : root.mode === "small" ? 32 : (inside?.implicitHeight ?? 32) + 30
            Behavior on width { enabled: Settings.o.motion; SpringAnimation { spring: 4.2; damping: 0.36; mass: 0.9; epsilon: 0.3 } }
            Behavior on height { enabled: Settings.o.motion; SpringAnimation { spring: 4.2; damping: 0.38; mass: 0.9; epsilon: 0.3 } }
            radius: Settings.o.hologram ? 0 : Math.min(26, height / 2)
            clip: !Settings.o.hologram
            color: Settings.o.hologram ? "transparent" : Theme.ink
            Rectangle { // folded: the line, as far as the song is
                anchors.fill: parent; color: Qt.alpha(Theme.ink, 0.8); opacity: root.tucked ? 1 : 0
                border { width: 1; color: Qt.alpha(Theme.neon, 0.25) }
                Behavior on opacity { NumberAnimation { duration: Theme.fast } }
                Rectangle { x: 1; y: 1; height: parent.height - 2; width: (parent.width - 2) * root.far; color: Live.recordingSince ? Theme.rose : Theme.neon; opacity: 0.8 }
            }
            Backing { id: back; duration: root.open ? Math.round(Motion.panelMs * 0.6) : Motion.panelMs; shown: Ui.awake && pill.wanted && !root.tucked; visible: !root.tucked && Settings.o.hologram; cut: root.mode === "small" ? 9 : 20; glow: root.mode === "small" ? 0.25 : 0.6; grid: root.mode === "small" ? 0 : 1; body: 1; unfold: true; flat: true; lit: root.mode === "small" ? 0.1 : 0.4; tone: Live.recordingSince ? Theme.rose : Live.power ? Theme.mint : Theme.neon }
            border { width: Settings.o.hologram ? 0 : 1; color: Live.power || Live.recordingSince ? Qt.alpha(Live.recordingSince ? Theme.rose : Theme.mint, 0.8) : Qt.alpha(Theme.neon, root.mode === "small" ? 0.28 : 0.5) }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: event => {
                    if (event.button === Qt.MiddleButton) { if (Live.player) Live.player.togglePlaying() }
                    else if (event.button === Qt.RightButton) Ui.toggleControl()
                    else if (root.mode === "small") IslandState.show("home", false, root.modelData.name)
                }
                onWheel: event => { if (root.mode === "small") Hyprland.dispatch("hl.dsp.focus({ workspace = '" + (event.angleDelta.y < 0 ? "r+1" : "r-1") + "' })") }
            }
            Reveal {
                frame: back
                clip: true
                Small {
                    id: small
                    anchors.centerIn: parent
                    island: root
                    opacity: root.mode === "small" && !root.tucked ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
                }
                component Page: Loader {
                    property string mode
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: mode === "search" && root.open ? 15 : (parent.height - height) / 2
                    enabled: root.mode === mode
                    active: root.mode === mode || opacity > 0.01
                    opacity: root.mode === mode ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Theme.slow } }
                }
                Page { id: note; mode: "note"; sourceComponent: Note { wide: root.cfg.noteWidth } }
                Page {
                    id: search
                    mode: "search"
                    focus: root.open
                    sourceComponent: SearchWidget { screen: root.modelData }
                    onEnabledChanged: if (enabled) Qt.callLater(() => { if (root.open) item?.focusSearchInput() })
                }
                Trace { anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } width: parent.width * 0.6; strength: !root.tucked && (root.mode !== "small" || Live.playing) ? 0.8 : 0; Behavior on strength { NumberAnimation { duration: Theme.slow } } }
            }
        }
    }
}
