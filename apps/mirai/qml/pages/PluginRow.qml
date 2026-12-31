import QtQuick
import Rt
import ".."

// One plugin or add-on: what it is, its switch, and below that all else about it.
Item {
    id: root
    property var win
    property var page
    property string sort: "plugin"      // or addon, offer
    property var o: ({})
    readonly property string key: sort + " " + (o.name ?? "")
    readonly property bool open: page.open === key
    readonly property bool idle: page.idle
    readonly property bool folds: sort !== "offer"
    width: parent?.width ?? 0
    height: all.height
    function find(key) { for (let i = 0; i < options.count; i++) if (options.itemAt(i)?.key === key) return options.itemAt(i); return null }

    Column {
        id: all
        width: parent.width
        Rectangle { visible: (root.o.index ?? 0) > 0; width: parent.width; height: 1; color: Look.fade(Look.line, 0.22) }
        Item {
            width: parent.width; height: names.height + 26
            Tap {
                id: head
                objectName: root.key
                enabled: root.folds
                width: parent.width - side.width - 14; height: parent.height
                Accessible.name: root.o.title ?? ""
                onClicked: root.page.open = root.open ? "" : root.key
                Rectangle { anchors { fill: parent; leftMargin: -10; topMargin: 3; bottomMargin: 3 } radius: Look.round(10); color: Look.fade(Look.accent, head.hot ? 0.06 : 0); border { width: 1; color: Look.fade(Look.accent, head.activeFocus ? 0.6 : 0) } Behavior on color { ColorAnimation { duration: Look.quick } } }
                Glyph { id: fold; visible: root.folds; anchors.verticalCenter: parent.verticalCenter; text: "\u{F0142}"; size: 16; color: root.open ? Look.accent : Look.dim; rotation: root.open ? 90 : 0; Behavior on rotation { NumberAnimation { duration: Look.quick } } }
                Column {
                    id: names
                    x: 26; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x; spacing: 4
                    Row {
                        spacing: 10
                        Words { id: title; width: Math.min(implicitWidth, names.width - tag.width - 10); elide: Text.ElideRight; text: root.o.title ?? ""; font.pixelSize: 14; color: root.open ? Look.accent : Look.fg; Behavior on color { ColorAnimation { duration: Look.quick } } }
                        Words { id: tag; width: Math.min(implicitWidth, names.width * 0.5); elide: Text.ElideRight; text: root.o.from ?? root.o.by ?? ""; color: Look.second; font.pixelSize: 11; anchors.baseline: title.baseline }
                    }
                    Words { objectName: root.key + " help"; visible: text; width: parent.width; text: root.o.help ?? ""; color: root.o.wrong ? Look.danger : Look.dim; font.pixelSize: 11; wrapMode: Text.WordWrap; lineHeight: 1.2 }
                }
            }
            Row {
                id: side
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                Toggle { objectName: root.key + " switch"; visible: root.folds; enabled: root.sort === "addon" || root.idle; opacity: enabled ? 1 : 0.5; on: root.o.on ?? false; Accessible.name: root.o.title ?? ""; onClicked: root.page.turn(root.sort, root.o) }
                Press { objectName: root.key + " get"; visible: !root.folds; enabled: root.idle; words: "Get"; glyph: "\u{F0415}"; onClicked: root.page.fetch(root.o.name) }
            }
        }
        Loader {
            width: parent.width
            active: root.sort !== "addon"
            sourceComponent: PluginWork { win: root.win; of: root.o.name ?? "" }
        }
        Fold {
            shown: root.open
            Column {
                x: 8; width: parent.width - 8
                bottomPadding: 10
                Repeater {
                    id: options
                    model: root.o.options?.length ?? 0
                    Item {
                        id: one
                        required property int index
                        readonly property var s: root.o.options[index] ?? ({ key: "" })
                        readonly property string key: s.key
                        readonly property alias line: line
                        width: parent.width; height: line.height
                        Line {
                            id: line
                            s: one.s; v: one.s.v; changed: one.s.set ?? false
                            onChosen: value => root.sort === "addon" ? root.win.latest(root.key + one.key, () => root.win.ask("plugins.option", [root.o.name, one.key, value])) : root.win.set(one.key, value)
                            onReset: root.sort === "addon" ? root.win.ask("plugins.option", [root.o.name, one.key, one.s.default]) : root.win.ask("reset", one.key)
                        }
                    }
                }
                Words { visible: root.sort === "plugin" && !root.o.wanted; leftPadding: 18; topPadding: 4; bottomPadding: 6; width: parent.width; wrapMode: Text.WordWrap; text: "Its options are here once it is on."; color: Look.fade(Look.dim, 0.8); font.pixelSize: 11 }
                Flow {
                    x: 2; width: parent.width - 2; spacing: 2
                    Press { objectName: root.key + " try"; visible: root.sort === "plugin"; enabled: root.idle && (root.o.fits ?? false); words: "Try in a window"; glyph: "\u{F05B2}"; onClicked: root.page.go("plugins.try", root.o.name) }
                    Press { objectName: root.key + " build"; visible: root.sort === "plugin"; enabled: root.idle; words: "Build again"; glyph: "\u{F0450}"; onClicked: root.page.go("plugins.build", root.o.name) }
                    Press { objectName: root.key + " folder"; words: "Its folder"; glyph: "\u{F024B}"; onClicked: root.win.ask("plugins.folder", [root.sort, root.o.name]) }
                    Press { objectName: root.key + " remove"; visible: root.o.net ?? false; enabled: root.idle && !root.o.wanted; words: "Remove"; glyph: "\u{F0A7A}"; tone: "danger"; hint: root.o.wanted ? "Switch it off first" : ""; onClicked: root.page.remove(root.o) }
                }
            }
        }
    }
}
