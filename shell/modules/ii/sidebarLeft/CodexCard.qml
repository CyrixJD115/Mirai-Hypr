import QtQuick
import QtQuick.Layouts
import qs.core
import qs.parts

Rectangle {
    id: card
    property string title
    property string detail
    property color accent: Theme.neon
    default property alias contents: body.data

    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + 24
    radius: 10
    color: Qt.tint(Theme.bg, Qt.alpha(accent, 0.038))
    border.color: Qt.alpha(accent, 0.17)

    ColumnLayout {
        id: body
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: 8
        RowLayout {
            visible: !!card.title
            Layout.fillWidth: true
            spacing: 8
            Label { text: card.title; font.pixelSize: 13; font.bold: true; track: 0; color: Theme.fg }
            Label { text: card.detail; Layout.fillWidth: true; horizontalAlignment: Text.AlignRight; track: 0; color: card.accent }
        }
    }
}
