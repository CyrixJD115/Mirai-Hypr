import QtQuick

// A question before something that cannot be undone. What changes nothing is
// chosen already.
Column {
    id: root
    property var win
    readonly property var q: win.question ?? ({})
    width: parent.width
    spacing: 14
    Component.onCompleted: no.forceActiveFocus(Qt.TabFocusReason)
    Words { width: parent.width; wrapMode: Text.WordWrap; caps: true; text: root.q.title ?? ""; color: root.q.danger ? Look.danger : Look.second }
    Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.3; text: root.q.text ?? "" }
    Item { width: 1; height: 1 }
    Row {
        anchors.right: parent.right
        spacing: 8
        Press { id: no; objectName: "no"; words: root.q.no ?? "Keep it"; onClicked: root.win.answer(false) }
        Press { objectName: "yes"; words: root.q.yes ?? "Yes"; glyph: root.q.glyph ?? ""; tone: root.q.danger ? "danger" : "main"; onClicked: root.win.answer(true) }
    }
}
