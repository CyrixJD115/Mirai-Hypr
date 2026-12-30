import QtQuick
import qs.core
import qs.parts

// The add-ons in a panel, one after the other. In an upright panel one that does
// not know how to stand (`upright`) lies on its side.
Item {
    id: root
    property var screen
    property bool vertical: false
    property bool far: false
    property real thick: 40
    property real zoom: 1
    property bool awake: true
    property real gap: 14
    readonly property var places: {
        const at = [];
        let end = 0;
        for (let i = 0; i < all.count; i++) { const long = all.itemAt(i)?.along ?? 0; at.push(end); if (long > 0) end += long + gap * Math.min(1, long / 12) }
        return { at: at, along: Math.max(0, end - gap) };
    }
    readonly property real along: places.along
    implicitWidth: vertical ? thick : along
    implicitHeight: vertical ? along : thick
    Repeater {
        id: all
        model: Addons.inBar
        Item {
            id: one
            required property var modelData
            required property int index
            readonly property var it: load.item
            readonly property bool broken: load.status === Loader.Error
            readonly property bool stands: root.vertical && (it?.upright ?? false)
            readonly property real zoom: stands ? 1 : Math.min(root.zoom, (root.thick - 2) / 26)
            readonly property real along: broken ? 14 : !it ? 0 : stands ? it.implicitHeight : it.implicitWidth * zoom
            x: root.vertical ? 0 : root.places.at[index] ?? 0; y: root.vertical ? root.places.at[index] ?? 0 : 0
            width: root.vertical ? root.thick : along; height: root.vertical ? along : root.thick
            Loader {
                id: load
                anchors.centerIn: parent
                width: one.stands ? root.thick : item?.implicitWidth ?? 0; height: item?.implicitHeight ?? 0
                scale: one.zoom
                rotation: root.vertical && !one.stands ? (root.far ? 90 : -90) : 0
                Component.onCompleted: setSource(Addons.source(one.modelData, "Bar.qml"), { about: one.modelData, screen: root.screen })
            }
            // Only what the add-on knows about: older ones have neither.
            Binding { target: load.item; when: load.item?.vertical !== undefined; property: "vertical"; value: root.vertical }
            Binding { target: load.item; when: load.item?.awake !== undefined; property: "awake"; value: root.awake }
            Label { anchors.centerIn: parent; visible: one.broken; text: "!"; color: Theme.rose }
        }
    }
}
