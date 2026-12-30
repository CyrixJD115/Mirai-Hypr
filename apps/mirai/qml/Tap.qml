import QtQuick

// Something to press: with the mouse, a finger or the keyboard.
Item {
    id: root
    property alias hovered: over.hovered
    readonly property alias pressed: tap.pressed
    readonly property bool hot: enabled && (hovered || activeFocus)
    property string hint: ""
    signal clicked()
    function press(x, y) { Look.spark = mapToItem(null, x, y); Look.sparked = Date.now(); clicked() }
    activeFocusOnTab: enabled
    HoverHandler { id: over; enabled: root.enabled; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; enabled: root.enabled; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: e => root.press(e.position.x, e.position.y) }
    Keys.onSpacePressed: press(width / 2, height / 2)
    Keys.onReturnPressed: press(width / 2, height / 2)
    Keys.onEnterPressed: press(width / 2, height / 2)
    Accessible.role: Accessible.Button
    Accessible.name: hint
    Accessible.onPressAction: clicked()

    Loader { // what it does, when that is not written on it
        active: root.hint !== "" && (root.hovered || opacity > 0)
        z: 10
        anchors { bottom: parent.top; bottomMargin: 8; horizontalCenter: parent.horizontalCenter }
        opacity: root.hint !== "" && over.hovered ? 1 : 0
        Behavior on opacity { SequentialAnimation { PauseAnimation { duration: over.hovered ? 350 : 0 } NumberAnimation { duration: Look.quick } } }
        sourceComponent: Frame {
            small: true; solid: 0.97
            width: words.implicitWidth + 22; height: 27
            // Never out of the window.
            x: { root.hovered; const at = root.mapToItem(null, root.width / 2, 0).x, w = root.Window.width; return Math.max(0, 8 + width / 2 - at) - Math.max(0, at + width / 2 + 8 - w) }
            Words { id: words; anchors.centerIn: parent; text: root.hint; font.pixelSize: 11 }
        }
    }
}
