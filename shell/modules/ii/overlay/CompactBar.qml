import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs
import qs.core
import qs.parts
import qs.menu
import qs.widgets as W
import qs.services as II
import qs.modules.common
import qs.modules.common.widgets as C
import qs.modules.ii.overlay.fpsLimiter
import qs.modules.ii.overlay.notes

// The game bar as one panel: a strip of signs to go through, and below it the
// one that is in the middle. Scroll, drag, arrow keys, or LB and RB.
Holo {
    id: root
    property string screenName: ""
    property real limit: 900
    readonly property var mine: W.Widgets.list.filter(w => w.screen === "gamebar")
    readonly property var keys: ["home", ...mine.map(w => "w:" + w.id), "tools", "notes", "add"]
    readonly property string page: keys[strip.currentIndex] ?? "home"
    readonly property var entry: page.startsWith("w:") ? mine.find(w => "w:" + w.id === page) ?? null : null
    function about(key) {
        const own = ({ home: ["home", "Home"], tools: ["point_scan", "Aim and FPS"], notes: ["edit_note", "Notes"], add: ["add", "Add widgets"] })[key]
        if (own) return own
        const item = mine.find(w => "w:" + w.id === key)
        const t = W.Widgets.types[item?.kind]
        const multiple = item && mine.filter(w => w.kind === item.kind).length > 1
        return [t?.symbol || "widgets", multiple ? item.id : t?.title ?? item?.kind ?? ""]
    }
    function go(by) { slide.way = by; by > 0 ? strip.incrementCurrentIndex() : strip.decrementCurrentIndex() }
    // Pages come and go; stay on the same one.
    property string kept: Persistent.states.overlay.page
    property bool settled: false
    onKeysChanged: find()
    Connections {
        target: W.Widgets
        function onCreated(id, screenName) {
            if (screenName !== "gamebar" || !GlobalStates.overlayOpen) return
            Qt.callLater(() => {
                const i = root.keys.indexOf("w:" + id)
                if (i >= 0) strip.currentIndex = i
            })
        }
    }
    Component.onCompleted: { W.Widgets.learn(); find(); settled = true }
    function find() { const i = keys.indexOf(kept); settled = false; strip.currentIndex = i < 0 ? 0 : i; settled = true }
    onPageChanged: if (settled) { kept = page; Persistent.states.overlay.page = page; Sounds.play("hover"); scroll.contentY = 0; slide.restart() }

    unfold: true
    shown: GlobalStates.overlayOpen
    sound: "panel"
    body: 0.95
    width: 440; height: Math.max(0, Math.min(limit, 104 + Math.max(60, below.height) + 20))
    Behavior on height { enabled: root.open >= 1; NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
    MouseArea { // the wheel goes through the pages, wherever nothing else wants it
        anchors.fill: parent; acceptedButtons: Qt.AllButtons
        property real sum: 0
        onWheel: e => { sum += e.angleDelta.y || -e.angleDelta.x; while (Math.abs(sum) >= 120) { root.go(sum > 0 ? -1 : 1); sum -= sum > 0 ? 120 : -120 } }
    }

    Process { // a controller, while the bar is open
        running: GlobalStates.overlayOpen
        command: ["den", "pad"]
        stdout: SplitParser { onRead: what => { if (what === "left") root.go(-1); else if (what === "right") root.go(1); else if (what === "back") GlobalStates.overlayOpen = false } }
    }

    Item { // the strip
        id: head
        width: parent.width; height: 58
        Glyph { id: before; x: 10; anchors.verticalCenter: parent.verticalCenter; size: 18; symbol: "chevron_left"; onClicked: root.go(-1) }
        Glyph { id: after; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } size: 18; symbol: "chevron_right"; onClicked: root.go(1) }
        PathView {
            id: strip
            anchors { left: before.right; right: after.left; top: parent.top; bottom: parent.bottom }
            clip: true
            model: ScriptModel { values: root.keys }
            pathItemCount: Math.min(7, root.keys.length)
            preferredHighlightBegin: 0.5; preferredHighlightEnd: 0.5
            highlightRangeMode: PathView.StrictlyEnforceRange
            highlightMoveDuration: Theme.fast
            snapMode: PathView.SnapToItem
            path: Path {
                startX: 0; startY: strip.height / 2
                PathAttribute { name: "near"; value: 0 }
                PathLine { x: strip.width / 2; y: strip.height / 2 }
                PathAttribute { name: "near"; value: 1 }
                PathLine { x: strip.width; y: strip.height / 2 }
                PathAttribute { name: "near"; value: 0 }
            }
            delegate: Item {
                id: sign
                required property string modelData
                required property int index
                readonly property bool on: PathView.isCurrentItem
                readonly property real near: PathView.near ?? 0
                width: 44; height: 44
                opacity: 0.25 + 0.75 * near
                scale: 0.8 + 0.25 * near
                C.MaterialSymbol { anchors.centerIn: parent; text: root.about(sign.modelData)[0]; iconSize: 24; fill: sign.on ? 1 : 0; color: sign.on || at.containsMouse ? Theme.neon : Theme.fg }
                Rectangle { visible: W.Widgets.list.some(w => "w:" + w.id === sign.modelData && w.pin === true); x: 34; y: 6; width: 4; height: 4; color: Theme.amber }
                MouseArea { id: at; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { slide.way = sign.near < 1 && sign.x > strip.width / 2 ? 1 : -1; strip.currentIndex = sign.index } }
            }
            Rectangle { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 } width: 22; height: 2; color: Theme.amber }
        }
    }
    Trace { y: head.height; x: 16; width: parent.width - 32 }
    Item {
        id: name
        y: head.height + 4; x: 22; width: parent.width - 44; height: 34
        Label { anchors.verticalCenter: parent.verticalCenter; width: parent.width - widgetTools.width - 6; text: root.about(root.page)[1].toUpperCase(); font.pixelSize: 11; track: 2.5; color: Theme.neon }
        Row {
            id: widgetTools
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 2
            Glyph { visible: !!root.entry; size: 15; symbol: "keep"; on: root.entry?.pin === true; tone: Theme.amber; onClicked: { W.Widgets.set(root.entry.id, "pin", root.entry.pin !== true); if (root.entry.away) W.Widgets.set(root.entry.id, "away", false) } }
            Glyph { visible: root.entry?.pin === true; size: 15; symbol: "mouse"; on: root.entry?.through !== true; onClicked: W.Widgets.set(root.entry.id, "through", root.entry.through !== true) }
            Glyph { visible: !!root.entry; size: 15; symbol: "tune"; onClicked: { const p = root.mapToItem(null, 0, 0); Menus.settings(root.screenName, root.entry.id, Qt.rect(p.x, p.y, root.width, root.height)) } }
            Glyph {
                visible: !!root.entry; size: 15; symbol: "more_horiz"
                onClicked: {
                    const p = mapToItem(null, 0, height)
                    const id = root.entry.id
                    Menus.open(root.screenName, p.x, p.y, id, () => [
                        ...load.actionRows(),
                        { label: "Duplicate", glyph: "content_copy", run: () => W.Widgets.run(["copy", id]) },
                        { label: "Copy to desktop", glyph: "desktop_windows", run: () => W.Widgets.run(["copy", id, root.screenName]) },
                        { label: "Remove", glyph: "delete", danger: true, run: () => W.Widgets.run(["remove", id]) }
                    ])
                }
            }
            Label { height: 27; leftPadding: 10; text: Clock.hour + ":" + Clock.minute + (Sys.hasBattery ? "   " + Math.round(Sys.charge * 100) + "%" : ""); track: 0; font.pixelSize: 12; color: Theme.fg }
        }
    }
    Flickable {
        id: scroll
        anchors { fill: parent; topMargin: 104; bottomMargin: 14; leftMargin: 22; rightMargin: 22 }
        contentHeight: below.height; clip: true
        interactive: contentHeight > height
        Item {
            id: below
            width: scroll.width; height: load.active ? (load.problem ? 90 : (load.item?.implicitHeight ?? 0) * load.grown) : own.item?.implicitHeight ?? 0
            opacity: 1
            NumberAnimation { id: slide; property int way: 1; target: below; property: "x"; from: way * 40; to: 0; duration: Theme.fast; easing.type: Easing.OutCubic }
            W.WidgetHost {
                id: load
                active: !!root.entry
                entry: root.entry
                screenName: root.screenName
                surface: "compact"
                availableWidth: scroll.width
                still: !GlobalStates.overlayOpen
                readonly property real grown: item ? Math.min(1.25, scroll.width / Math.max(1, item.implicitWidth)) : 1
                x: (scroll.width - (item?.implicitWidth ?? 0) * grown) / 2
                scale: grown; transformOrigin: Item.TopLeft
            }
            Loader { // or one of the bar's own pages
                id: own
                active: !load.active
                width: scroll.width
                sourceComponent: ({ tools, notes, add })[root.page] ?? home
            }
            Label { visible: !!load.problem; width: scroll.width; wrapMode: Text.Wrap; maximumLineCount: 5; track: 0; text: load.problem; color: Theme.rose }
        }
    }

    Component {
        id: home
        Column {
            spacing: 14
            Component.onCompleted: { Readings.users++; Hyprland.refreshMonitors() }
            Component.onDestruction: Readings.users--
            Grid {
                id: quick
                columns: 4; spacing: 6
                component Do: Toggle { width: (scroll.width - 18) / 4 }
                Do { symbol: "screenshot_region"; text: "Part"; onClicked: OverlayContext.shoot(false) }
                Do { symbol: "photo_camera"; text: "Screenshot"; onClicked: OverlayContext.shoot(true) }
                Do { symbol: "radio_button_checked"; text: on ? Live.span(Live.recordingFor) : "Record"; on: !!Live.recordingSince; tone: on ? Theme.rose : Theme.neon; onClicked: OverlayContext.record() }
                Do { readonly property bool off: Audio.mic?.audio?.muted ?? true; symbol: off ? "mic_off" : "mic"; text: "Microphone"; on: !off; enabled: !!Audio.mic?.audio; onClicked: Audio.mic.audio.muted = !off }
                Do { symbol: "notifications_off"; text: "Do not disturb"; on: II.Notifications.silent; onClicked: II.Notifications.silent = !II.Notifications.silent }
                Do { symbol: "sports_esports"; text: Motion.game && on ? "Game active" : "Game mode"; on: Settings.o.gameMode; onClicked: Settings.o.gameMode = !Settings.o.gameMode }
                Do { symbol: "open_in_full"; text: "Spread out"; onClicked: Config.options.overlay.compact = false }
                Do { symbol: "tune"; text: "Settings"; onClicked: { GlobalStates.overlayOpen = false; Quickshell.execDetached(["den", "open", "gaming"]) } }
            }
            Item {
                width: scroll.width; height: 16
                Label { width: parent.width - cap.width - 8; text: GameDisplay.rate; color: Theme.neon; track: 0 }
                Label { id: cap; anchors.right: parent.right; text: GameDisplay.limit; color: Theme.amber; track: 0 }
            }
            Row {
                spacing: 6
                Repeater {
                    model: [["system", "settings", "System"], ["performance", "bolt", "Performance"], ["balanced", "balance", "Balanced"], ["quiet", "energy_savings_leaf", "Quiet"]]
                    Toggle {
                        required property var modelData
                        width: (scroll.width - 18) / 4
                        symbol: modelData[1]; text: modelData[2]
                        on: Settings.o.gameProfile === modelData[0]
                        onClicked: Settings.o.gameProfile = modelData[0]
                    }
                }
            }
            Label {
                width: scroll.width; track: 0
                text: !Settings.o.gameMode ? "Enable Game mode to use the selected profile."
                    : (Motion.game ? "Game detected" : "Waiting for a game") + (Settings.o.gameBattery !== "same" ? "  ·  On battery: " + Settings.o.gameBattery : "")
            }
            Item {
                visible: !!Live.player; width: scroll.width; height: 32
                Label { width: parent.width - 110; y: 0; text: Live.player?.trackTitle || "Unknown"; font.pixelSize: 13; track: 0; color: Theme.fg }
                Label { width: parent.width - 110; y: 17; text: Live.player?.trackArtist || ""; font.pixelSize: 11; track: 0 }
                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    Glyph { symbol: "skip_previous"; onClicked: II.MprisController.previous() }
                    Glyph { symbol: Live.playing ? "pause" : "play_arrow"; on: Live.playing; onClicked: II.MprisController.togglePlaying() }
                    Glyph { symbol: "skip_next"; onClicked: II.MprisController.next() }
                }
            }
            Grid {
                columns: 2; columnSpacing: 20; rowSpacing: 4
                Repeater { model: ["cpu", "gpu", "memory", "heat"]; Meter { required property string modelData; width: (scroll.width - 20) / 2; reading: modelData } }
            }
            Label {
                visible: (Readings.r.fans?.length ?? 0) > 0
                width: scroll.width; track: 0
                text: (Readings.r.fans ?? []).map((rpm, i) => "Fan " + (i + 1) + "   " + Math.round(rpm) + " RPM").join("       ")
            }
            Row {
                spacing: 10
                Glyph { size: 16; symbol: Audio.muted ? "volume_off" : "volume_up"; danger: Audio.muted; on: Audio.muted; onClicked: Audio.toggleMute() }
                Slide { width: scroll.width - 38; anchors.verticalCenter: parent.verticalCenter; value: Audio.volume; onMoved: v => Audio.set(v) }
            }
        }
    }
    Component {
        id: tools
        Column {
            spacing: 14
            Row {
                spacing: 6
                Toggle { width: (scroll.width - 6) / 2; symbol: "point_scan"; text: "Crosshair"; on: OverlayContext.over("crosshair"); onClicked: OverlayContext.setOver("crosshair", !on) }
                Toggle { width: (scroll.width - 6) / 2; symbol: "imagesmode"; text: "Floating picture"; on: OverlayContext.over("floatingImage"); onClicked: OverlayContext.setOver("floatingImage", !on) }
            }
            Item { width: scroll.width; height: controls.implicitHeight; FpsLimiterContent { id: controls } }
        }
    }
    Component { id: notes; Item { implicitHeight: 320; NotesContent {} } }
    Component {
        id: add
        W.Catalog {
            screenName: "gamebar"
            limit: Math.min(440, root.limit - 134)
            onDismiss: root.go(1)
            onAdd: kind => {
                const offset = (root.mine.length % 5) * 0.045
                W.Widgets.run(["add", kind, (0.82 - offset).toFixed(3), (0.3 + offset).toFixed(3), "gamebar"])
            }
        }
    }
}
