import QtQuick
import ".."

// A small desktop in the colours of the draft, at any place between modern and
// futuristic. `st` is what den-core says that place looks like.
Item {
    id: root
    property var c: ({})
    property string logo: ""
    property string cover: ""
    property var st: ({})
    readonly property var fonts: st.fonts ?? ({})
    function pick(key) { return Qt.color(c[key]?.slice(0, 7) ?? "#808080") }
    readonly property real round: (st.radius ?? 2.5) * 0.7
    clip: true

    component Said: Words { property string tint: "foreground"; property string use: "main"; color: root.pick(tint); font { family: root.fonts[use] ?? Look.mono; pixelSize: 11 } }
    component Plate: DeskPlate { st: root.st; accent: root.pick("accent"); ground: root.pick("background"); steel: root.pick("muted") }

    Rectangle { anchors.fill: parent; radius: Look.round(14); color: root.pick("darker_background") }
    Cover { anchors.fill: parent; visible: root.cover !== ""; file: root.cover; wide: 1120; radius: Look.round(14) }

    Plate { // the bar
        x: 10; y: 10; width: root.width - 20; height: 30
        most: 9
        Row {
            x: 12; spacing: 8; anchors.verticalCenter: parent.verticalCenter
            Image { width: 16; height: 16; anchors.verticalCenter: parent.verticalCenter; source: root.logo ? "file://" + encodeURI(root.logo).replace(/#/g, "%23").replace(/[?]/g, "%3F") : "qrc:/art/mirai.svg"; sourceSize: Qt.size(64, 64); fillMode: Image.PreserveAspectFit; mipmap: true; asynchronous: true }
            Repeater { model: 4; Rectangle { required property int index; anchors.verticalCenter: parent.verticalCenter; width: index ? 7 : 18; height: 7; radius: Math.min(3.5, root.round); color: root.pick(index ? "muted" : "accent") } }
        }
        Row {
            anchors.centerIn: parent; spacing: 5
            Said { use: "numbers"; text: "10" }
            Said { use: "numbers"; tint: "accent"; text: "42" }
        }
        Row {
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } spacing: 10
            Said { visible: root.width > 380; tint: "dark_foreground"; text: "Rain later" }
            Said { use: "numbers"; tint: "blue"; text: "7 °C" }
        }
    }
    Plate { // a terminal
        x: 22; y: 58; width: Math.min(root.width - 44, 262); height: said.height + 24
        Column {
            id: said
            x: 13; y: 12; spacing: 4
            Row { spacing: 6; Said { use: "mono"; tint: "green"; text: "mirai@den" } Said { use: "mono"; tint: "blue"; text: "~" } Said { use: "mono"; text: "den theme next" } }
            Said { use: "mono"; tint: "dark_foreground"; text: "aurora ember synth" }
            Row { spacing: 6; Said { use: "mono"; tint: "yellow"; text: "warning:" } Said { use: "mono"; tint: "orange"; text: "far" } Said { use: "mono"; tint: "magenta"; text: "too" } Said { use: "mono"; tint: "red"; text: "cosy" } }
        }
    }
    Plate { // the launcher
        readonly property real track: root.st.track ?? 1.4
        width: 206; height: 132
        x: root.width - width - 22; y: root.height - height - 20
        Column {
            x: 13; y: 11; width: parent.width - 26; spacing: 7
            Said { use: "label"; tint: "blue"; text: "Apps"; font { pixelSize: 10; letterSpacing: parent.parent.track; capitalization: root.st.caps ? Font.AllUppercase : Font.MixedCase } }
            Said { tint: "dark_foreground"; text: "Search apps…" }
            Rectangle { width: parent.width; height: 1; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Look.fade(root.pick("accent"), 0) } GradientStop { position: 0.5; color: root.pick("accent") } GradientStop { position: 1; color: Look.fade(root.pick("accent"), 0) } } }
            Rectangle {
                width: parent.width; height: 24; radius: Math.min(8, root.round); color: Look.fade(root.pick("accent"), 0.15)
                Said { x: 9; anchors.verticalCenter: parent.verticalCenter; tint: "accent"; text: "Firefox" }
            }
            Said { leftPadding: 9; text: "Files" }
        }
    }
    Rectangle { anchors.fill: parent; radius: Look.round(14); color: "transparent"; border { width: 1; color: Look.fade(Look.line, 0.6) } }
}
