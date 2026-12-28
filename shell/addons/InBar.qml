import QtQuick
import QtQuick.Layouts
import qs.core
import qs.parts

// The add-ons' place in the bar.
RowLayout {
    id: root
    property var screen
    spacing: 14
    visible: Addons.inBar.length > 0
    Repeater {
        model: Addons.inBar
        Loader {
            id: load
            required property var modelData
            Layout.alignment: Qt.AlignVCenter
            Component.onCompleted: setSource(Addons.source(modelData, "Bar.qml"), { about: modelData, screen: root.screen })
            Label { anchors.centerIn: parent; visible: load.status === Loader.Error; text: "!"; color: Theme.rose }
            Binding { target: load; property: "Layout.preferredWidth"; value: load.status === Loader.Error ? 14 : load.item?.implicitWidth ?? 0 }
        }
    }
}
