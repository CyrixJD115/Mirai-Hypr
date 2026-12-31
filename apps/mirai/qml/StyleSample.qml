import QtQuick
import Rt

// A small desktop in the theme's colours, made of the same frames and letters as
// everything else: it is always what the style is now.
Item {
    id: root
    property string picture: ""
    /// The page has arrived: what is on it may open.
    property bool ready: true
    property real a: Look.motion ? 0 : 1
    readonly property bool narrow: width < 520
    height: narrow ? 236 : 284
    Accessible.role: Accessible.Graphic
    Accessible.name: "A small desktop that shows the style"

    onReadyChanged: if (ready && a < 1) play()
    Component.onCompleted: if (ready) play()
    NumberAnimation { id: opening; target: root; property: "a"; from: 0; to: 1; duration: Look.opening * 1.5 }
    function play() { if (Look.motion) opening.restart(); else a = 1 }
    function part(i) { return Math.max(0, Math.min(1, a * 1.5 - i * 0.125)) }
    // Another way to open is shown once the hand rests.
    readonly property string way: Look.reveal + (Look.o.duration ?? 0)
    onWayChanged: if (ready && Look.motion) again.restart()
    Timer { id: again; interval: 450; onTriggered: root.play() }

    Rectangle {
        anchors.fill: parent
        radius: wall.corner
        gradient: Gradient { GradientStop { position: 0; color: Look.mix(Look.bg, Look.second, 0.3) } GradientStop { position: 1; color: Look.mix(Look.ink, Look.accent, 0.12) } }
    }
    Thumb { id: wall; anchors.fill: parent; visible: ready; file: root.picture; round: 16 }

    Frame { // the bar
        small: true; solid: 0.86; a: root.part(0)
        x: 10; y: 10; width: parent.width - 20; height: 30
        Row {
            x: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 5
            Repeater {
                model: 4
                Rectangle { required property int index; anchors.verticalCenter: parent.verticalCenter; width: index === 1 ? 20 : 7; height: 7; radius: Look.round(4); color: index === 1 ? Look.accent : Look.fade(Look.fg, index === 3 ? 0.2 : 0.45) }
            }
        }
        Words { number: true; anchors.centerIn: parent; text: "21:45"; size: 12 }
        Row {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 9
            Glyph { text: "\u{F05A9}"; size: 13; color: Look.accent; anchors.verticalCenter: parent.verticalCenter }
            Glyph { text: "\u{F057E}"; size: 13; anchors.verticalCenter: parent.verticalCenter }
            Words { number: true; text: "82 %"; size: 11; color: Look.dim; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    Frame { // a window
        id: sheet
        solid: 0.9; a: root.part(1)
        x: root.narrow ? 10 : 26; y: root.narrow ? 50 : 58
        width: root.narrow ? parent.width * 0.52 : Math.min(400, parent.width * 0.5); height: parent.height - y - (root.narrow ? 12 : 22)
        Column {
            x: 18; y: 15; width: parent.width - 36; spacing: 9
            Words { caps: true; text: "Notes"; color: Look.second }
            Words { title: true; width: parent.width; elide: Text.ElideRight; text: "First light"; size: root.narrow ? 15 : 19 }
            Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.3; maximumLineCount: root.narrow ? 2 : root.width < 760 ? 3 : 4; elide: Text.ElideRight; color: Look.dim; size: 12; text: "Corners, light, letters and movement change together, and every place between the two ends is one of its own." }
        }
        Row {
            anchors { left: parent.left; leftMargin: 18; bottom: parent.bottom; bottomMargin: 14 }
            spacing: 10
            Press { words: "Keep"; tone: "main"; activeFocusOnTab: false }
            Toggle { on: true; activeFocusOnTab: false; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    Frame { // a notification
        small: true; solid: 0.92; a: root.part(2); lit: 0.35
        anchors { right: parent.right; rightMargin: root.narrow ? 10 : 26 }
        y: sheet.y; width: menu.width; height: 58
        Glyph { id: bell; x: 14; anchors.verticalCenter: parent.verticalCenter; text: "\u{F009A}"; color: Look.accent; size: 17 }
        Column {
            anchors { left: bell.right; leftMargin: 12; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 3
            Words { width: parent.width; elide: Text.ElideRight; text: "The build is done"; size: 12 }
            Words { width: parent.width; elide: Text.ElideRight; text: "2 min 14 s"; number: true; color: Look.dim; size: 11 }
        }
    }
    Frame { // a menu
        id: menu
        small: true; solid: 0.92; a: root.part(3)
        anchors { right: parent.right; rightMargin: root.narrow ? 10 : 26; bottom: sheet.bottom }
        width: root.narrow ? parent.width * 0.4 : Math.min(250, parent.width * 0.32); height: rows.count * 25 + 14
        Column {
            x: 7; y: 7; width: parent.width - 14
            Repeater {
                id: rows
                model: [["\u{F0349}", "Search"], ["\u{F03D8}", "Themes"], ["\u{F0493}", "Settings"], ["\u{F0425}", "Power"]].slice(0, root.narrow ? 3 : 4)
                Rectangle {
                    id: item
                    required property var modelData
                    required property int index
                    width: parent.width; height: 25; radius: Look.round(8)
                    color: Look.fade(Look.accent, index === 1 ? 0.16 : 0)
                    Row {
                        x: 9; spacing: 9; anchors.verticalCenter: parent.verticalCenter
                        Glyph { text: item.modelData[0]; size: 13; color: item.index === 1 ? Look.accent : Look.dim; anchors.verticalCenter: parent.verticalCenter }
                        Words { text: item.modelData[1]; size: 12; color: item.index === 1 ? Look.accent : Look.fg; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
            }
        }
    }
    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton } // only to look at
}
