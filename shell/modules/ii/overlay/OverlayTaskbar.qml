pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs
import qs.core
import qs.parts
import qs.widgets as W
import qs.services as II
import qs.modules.common
import qs.modules.common.widgets as C

// The bar of the spread-out game bar: a small strip of signs to scroll through,
// each opening or closing its window, and what one wants in the middle of a game.
Holo {
    id: root
    signal more(var from)
    signal tidy()
    sound: "panel"
    shown: GlobalStates.overlayOpen && !Config.options.overlay.compact
    unfold: true; flat: true; body: 0.94; cut: 10
    width: all.width + 20; height: 46
    readonly property var keys: [...W.Widgets.list.filter(w => w.screen === "gamebar").map(w => "w:" + w.id), ...OverlayContext.availableWidgets.map(t => "t:" + t.identifier)]
    function step(by) { const room = strip.contentWidth - strip.width; if (room > 0) { run.to = Math.max(0, Math.min(room, (run.running ? run.to : strip.contentX) + by * 80)); run.restart() } }
    MouseArea {
        anchors.fill: parent; acceptedButtons: Qt.AllButtons
        onWheel: e => root.step((e.angleDelta.y || -e.angleDelta.x) > 0 ? -1 : 1)
    }
    component Line: Rectangle { anchors.verticalCenter: parent?.verticalCenter; width: 1; height: 20; color: Qt.alpha(Theme.neon, 0.25) }
    component Quick: Glyph { size: 18; anchors.verticalCenter: parent?.verticalCenter; property string tip: ""; C.StyledToolTip { text: parent.tip } }
    Row {
        id: all
        x: 10; height: parent.height; spacing: 6
        Quick { symbol: "chevron_left"; size: 14; enabled: strip.contentX > 1; onClicked: root.step(-2) }
        ListView {
            id: strip
            width: Math.min(5, root.keys.length) * 40; height: parent.height
            orientation: ListView.Horizontal; clip: true; boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel { values: root.visible ? root.keys : [] }
            NumberAnimation { id: run; target: strip; property: "contentX"; duration: Theme.fast; easing.type: Easing.OutCubic }
            delegate: Item {
                id: sign
                required property string modelData
                readonly property string key: modelData.slice(2)
                readonly property var mine: modelData.startsWith("w:") ? W.Widgets.list.find(w => w.id === key) ?? null : null
                readonly property var type: mine ? W.Widgets.types[mine.kind] ?? null : null
                readonly property bool on: mine ? !mine.away : Persistent.states.overlay.open.includes(key)
                width: 40; height: strip.height
                Quick {
                    anchors.centerIn: parent; size: 20
                    symbol: sign.mine ? sign.type?.symbol || "widgets" : OverlayContext.availableWidgets.find(t => t.identifier === sign.key)?.materialSymbol ?? "widgets"
                    on: sign.on
                    tip: sign.mine ? sign.type?.title ?? "" : ({ crosshair: "Crosshair", fpsLimiter: "FPS limit", floatingImage: "Floating picture", notes: "Notes" })[sign.key] ?? sign.key
                    onClicked: {
                        if (sign.mine) W.Widgets.set(sign.key, "away", sign.on)
                        else if (sign.on) Persistent.states.overlay.open = Persistent.states.overlay.open.filter(t => t !== sign.key)
                        else Persistent.states.overlay.open.push(sign.key)
                    }
                }
                Rectangle { visible: sign.mine?.pin === true && sign.on; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 3 } width: 12; height: 1; color: Theme.amber }
            }
        }
        Quick { symbol: "chevron_right"; size: 14; enabled: strip.contentX < strip.contentWidth - strip.width - 1; onClicked: root.step(2) }
        Quick { id: add; symbol: "add"; tip: "More widgets"; onClicked: root.more(add) }
        Line {}
        Quick { symbol: "photo_camera"; tip: "Screenshot"; onClicked: OverlayContext.shoot(false) }
        Quick { symbol: "radio_button_checked"; tip: on ? "Stop recording" : "Record the screen"; danger: on; on: !!Live.recordingSince; onClicked: OverlayContext.record() }
        Quick { readonly property bool off: Audio.mic?.audio?.muted ?? true; symbol: off ? "mic_off" : "mic"; tip: "Microphone"; on: !off; onClicked: if (Audio.mic?.audio) Audio.mic.audio.muted = !off }
        Line {}
        Quick { symbol: "auto_awesome_mosaic"; tip: "Tidy up"; onClicked: root.tidy() }
        Quick { symbol: "close_fullscreen"; tip: "Compact"; onClicked: Config.options.overlay.compact = true }
        Line {}
        Label { anchors.verticalCenter: parent.verticalCenter; leftPadding: 4; rightPadding: 6; text: Clock.hour + ":" + Clock.minute + (Sys.hasBattery ? "  " + Math.round(Sys.charge * 100) + "%" : ""); track: 0; font.pixelSize: 13; color: Theme.fg }
    }
}
