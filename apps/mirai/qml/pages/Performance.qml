import QtQuick
import Rt
import ".."

// How often things draw: what is read, and the curves that follow it.
Page {
    id: root
    readonly property var o: Rt.state.performance
    readonly property var load: Rt.state.load
    rows: [rest]
    Watch { name: "performance.watch"; wanted: root.win.active }
    function find(key) {
        if (key === "desktop:tuner") return automatic;
        if (key === "hypr:plugin:vortex:fps" && !o.vortex) { win.say("Turn on the window effects under Animations to change this."); return null }
        const curve = /^desktop:tuner(Curve\w*|Widgets|Panels|Wallpaper|Windows|Bars|Apps)$/.test(key);
        if (curve) win.ask("performance.find", key);
        return curve ? drawn : rest.find(key);
    }

    Frame { // now
        a: root.win.part(1)
        width: parent.width; height: Math.max(ring.height, words.height) + 36
        Ring {
            id: ring
            objectName: "load"
            readonly property var now: root.load.now
            property real shown: now ? now[0] : 0
            // Shortly: in between the page rests.
            Behavior on shown { enabled: Look.motion && sight.seen; NumberAnimation { duration: Look.slow; easing.type: Easing.InOutSine } }
            Sight { id: sight }
            x: 24; anchors.verticalCenter: parent.verticalCenter
            width: 104; value: shown / 100; danger: shown > 92
            Accessible.name: root.load.says[0] + (now ? " " + Math.round(now[0]) + root.load.unit : "")
            Column {
                anchors.centerIn: parent
                Words { mono: true; anchors.horizontalCenter: parent.horizontalCenter; text: ring.now ? Math.round(ring.shown) : "\u2014"; color: ring.danger ? Look.danger : Look.fg; font { pixelSize: 25; weight: Font.Light } }
                Words { anchors.horizontalCenter: parent.horizontalCenter; text: root.load.unit; color: Look.dim; font.pixelSize: 10 }
            }
        }
        Column {
            id: words
            anchors { left: ring.right; leftMargin: 24; right: auto.left; rightMargin: 20; verticalCenter: parent.verticalCenter }
            spacing: 6
            Words { width: parent.width; elide: Text.ElideRight; caps: true; text: root.load.says[0]; color: Look.second }
            Words { objectName: "says"; width: parent.width; wrapMode: Text.WordWrap; text: root.load.says[1]; font.pixelSize: 18 }
            Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.25; text: root.load.says[2]; color: Look.dim; font.pixelSize: 12 }
        }
        Column {
            id: auto
            anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter }
            spacing: 5
            Toggle { objectName: "tuner"; on: root.o.on; Accessible.name: "Automatic tuning"; onClicked: root.win.set("desktop:tuner", !on) }
            Words { anchors.horizontalCenter: parent.horizontalCenter; text: "Auto"; color: Look.dim; font.pixelSize: 11 }
        }
        Found { id: automatic }
    }

    Card {
        a: root.win.part(3)
        name: "Response curve"
        over: Found { id: drawn }
        Item {
            width: parent.width; height: tabs.height
            Flow { // whose
                id: tabs
                width: parent.width; spacing: 8
                Repeater {
                    model: root.o.tabs.length
                    Tap {
                        id: tab
                        required property int index
                        readonly property bool on: root.o.part === index
                        readonly property var says: root.load.tabs[index] ?? ["", false]
                        objectName: "part " + index
                        implicitWidth: Math.max(name.implicitWidth, 58) + 26; implicitHeight: 50
                        Accessible.role: Accessible.PageTab
                        Accessible.name: root.o.tabs[index] + ", " + says[0]
                        onClicked: root.win.ask("performance.part", index)
                        Rectangle {
                            anchors.fill: parent; radius: Look.round(12)
                            color: Look.fade(Look.accent, tab.on ? 0.13 : tab.hot ? 0.07 : 0.02)
                            border { width: 1; color: tab.on || tab.activeFocus ? Look.fade(Look.accent, 0.8) : Look.fade(Look.line, 0.4) }
                            Behavior on color { ColorAnimation { duration: Look.quick } }
                            Behavior on border.color { ColorAnimation { duration: Look.quick } }
                        }
                        Words { id: name; x: 13; y: 9; text: root.o.tabs[tab.index]; color: tab.on ? Look.accent : Look.fg; font.pixelSize: 12 }
                        Words { mono: true; x: 13; y: 28; text: tab.says[0]; color: tab.says[1] ? Look.second : Look.dim; font.pixelSize: 11 }
                    }
                }
            }
        }
        Fold { // how it goes
            shown: root.o.part > 0
            Flow {
                width: parent.width; spacing: 4
                Pills { most: parent.width; of: [["shared", "Shared"], ["own", "Own curve"], ["never", "Fixed FPS"]]; value: root.o.mode; onChosen: how => root.win.ask("performance.mode", how) }
                Press { objectName: "copy"; words: "Copy shared"; opacity: root.o.mode === "own" ? 1 : 0; visible: opacity > 0; enabled: root.o.mode === "own"; Behavior on opacity { NumberAnimation { duration: Look.quick } } onClicked: root.win.ask("performance.copy") }
            }
        }
        CurveEditor {
            id: editor
            win: root.win; command: "performance.edit"; c: root.o
            opacity: root.o.on ? 1 : 0.6
            Behavior on opacity { NumberAnimation { duration: Look.quick } }
            locked: root.o.locked; now: root.load.now
            names: [root.o.heat ? "\u00B0C" : "CPU %", "Frame rate %"]
            labels: [root.o.heat ? "Temperature" : "CPU load", "Frame rate"]; units: [root.o.heat ? "\u00B0C" : "%", "%"]
        }
        Fold {
            shown: !root.o.locked
            Column {
                width: parent.width; spacing: 14
                Flow {
                    width: parent.width; spacing: 2
                    Repeater { model: root.o.presets.length; Press { required property int index; objectName: "preset " + index; words: root.o.presets[index]; tone: root.o.preset === index ? "main" : "quiet"; onClicked: root.win.ask("performance.preset", index) } }
                }
                Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2; text: "Click to add a point, drag to move it or right-click to remove it. Arrow keys move the chosen one, Ctrl with them chooses another. The dashed line is the reading, the dot the smoothed one."; color: Look.dim; font.pixelSize: 11 }
            }
        }
        Fold {
            shown: root.o.locked
            Words { objectName: "locked"; width: parent.width; wrapMode: Text.WordWrap; text: root.o.mode === "never" ? "Uses the fixed FPS limit below at every load." : "Follows the shared curve. Choose Own curve to set independent points."; color: Look.dim; font.pixelSize: 11 }
        }
    }
    Sections { id: rest; win: root.win; from: 5; but: ["Curves"]; without: root.o.vortex ? ["desktop:tuner"] : ["desktop:tuner", "hypr:plugin:vortex:fps"] }
    Words {
        width: parent.width - 36; x: 18; wrapMode: Text.WordWrap; lineHeight: 1.3; color: Look.dim; font.pixelSize: 11
        opacity: Look.ramp(0.3, 0.8, root.win.part(10))
        text: "The tabs show target frame rates. Battery, game and visibility settings can reduce them further. Hyprland controls workspace transitions and window movement separately."
    }
}
