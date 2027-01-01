import QtQuick
import Rt
import "../den"

// The words of a picture. They are copied already; what is changed here is copied again.
Column {
    id: root
    property var win
    property var found: null        // { text, links, codes, why, copied }
    property bool busy: false
    property real most: 320
    readonly property string words: text.text
    readonly property int count: words.trim() ? words.trim().split(/\s+/).length : 0
    width: parent?.width ?? 0
    spacing: 14
    onFoundChanged: if (found) text.text = found.text
    Component.onCompleted: if (found) text.text = found.text
    function copy() { Rt.call("words.copy", text.selectedText || text.text).then(() => win.say(text.selectedText ? "The marked words are copied" : "Copied")) }
    Item {
        width: parent.width; height: 32
        Words { anchors.verticalCenter: parent.verticalCenter; caps: true; color: Look.second; text: root.busy ? "Reading" : root.count ? root.count + (root.count === 1 ? " word" : " words") : "No words" }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 6
            Small { visible: root.found?.copied ?? false; anchors.verticalCenter: parent.verticalCenter; text: "Copied"; color: Look.good; px: 12 }
            Press { objectName: "copy words"; glyph: "\u{F018F}"; words: text.selectedText ? "Copy these" : "Copy"; tone: "main"; enabled: text.text !== ""; onClicked: root.copy() }
        }
    }
    Note { visible: root.busy; busy: true; text: "Reading the picture, on this computer" }
    Note { visible: !root.busy && root.found !== null && !root.found.text; glyph: "\u{F06D1}"; text: root.found?.why ?? "" }
    Rectangle {
        visible: !root.busy && (root.found?.text ?? "") !== ""
        width: parent.width; height: Math.min(root.most, Math.max(96, text.contentHeight + 24))
        radius: Look.round(8)
        color: Look.fade(Look.accent, text.activeFocus ? 0.05 : 0.02)
        border { width: 1; color: Look.fade(text.activeFocus ? Look.accent : Look.line, 0.45) }
        Flickable {
            id: room
            anchors { fill: parent; margins: 12 }
            contentWidth: width; contentHeight: text.contentHeight
            clip: true; boundsBehavior: Flickable.StopAtBounds
            function follow(r) { if (r.y < contentY) contentY = r.y; else if (r.y + r.height > contentY + height) contentY = r.y + r.height - height }
            TextEdit {
                id: text
                objectName: "words"
                width: room.width
                height: Math.max(contentHeight, room.height)
                wrapMode: TextEdit.Wrap; selectByMouse: true; activeFocusOnTab: true
                color: Look.fg; selectionColor: Look.fade(Look.accent, 0.35); selectedTextColor: Look.fg
                font { family: Look.font; pixelSize: 14 }
                Accessible.name: "The words in the picture"
                onCursorRectangleChanged: room.follow(cursorRectangle)
                Keys.onEscapePressed: event => event.accepted = false
            }
        }
    }
    component Line: Tap {
        id: line
        property string glyph
        property string text
        width: root.width; height: 30
        Accessible.name: text
        Rectangle { anchors.fill: parent; radius: Look.round(8); color: Look.fade(Look.accent, line.hot ? 0.08 : 0); border { width: 1; color: Look.fade(Look.accent, line.activeFocus ? 0.6 : 0) } }
        Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; size: 14; text: line.glyph; color: Look.accent }
        Small { x: 36; width: parent.width - 46; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideMiddle; px: 12; mono: true; text: line.text; color: line.hot ? Look.accent : Look.fg }
    }
    Column {
        visible: (root.found?.links.length ?? 0) > 0
        width: parent.width; spacing: 2
        Words { caps: true; text: "Addresses"; color: Look.second; bottomPadding: 6 }
        Repeater { model: root.found?.links ?? []; Line { required property string modelData; objectName: "link"; glyph: "\u{F0339}"; text: modelData; onClicked: root.win.ask("visit", modelData) } }
    }
    Column {
        visible: (root.found?.codes.length ?? 0) > 0
        width: parent.width; spacing: 2
        Words { caps: true; text: "Codes"; color: Look.second; bottomPadding: 6 }
        Repeater {
            model: root.found?.codes ?? []
            Line {
                required property string modelData
                readonly property bool web: /^https?:/i.test(modelData)
                glyph: web ? "\u{F0339}" : "\u{F0433}"; text: modelData
                onClicked: if (web) root.win.ask("visit", modelData); else Rt.call("words.copy", modelData).then(() => root.win.say("Copied"))
            }
        }
    }
}
