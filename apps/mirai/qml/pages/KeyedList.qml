import QtQuick
import ".."

// Rows that have a key, all of them at once. One that comes slides in, one that goes
// slides out, and the others close up behind it instead of being made again.
ListView {
    id: root
    /// Not while the page itself opens.
    property bool ready: false
    width: parent?.width ?? 0
    implicitHeight: contentHeight
    height: implicitHeight
    interactive: false
    keyNavigationEnabled: false
    currentIndex: -1
    cacheBuffer: 20000
    visible: count > 0 || height > 1
    component Glide: NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic }
    add: Transition { enabled: root.ready; Glide { property: "opacity"; from: 0; to: 1 } Glide { property: "x"; from: -26; to: 0 } }
    remove: Transition { Glide { property: "opacity"; to: 0 } Glide { property: "x"; to: 26 } }
    // Also for one whose arrival was interrupted.
    displaced: Transition { enabled: root.ready; Glide { properties: "x,y" } Glide { property: "opacity"; to: 1 } }
    Behavior on height { enabled: root.ready && Look.motion; Glide {} }
    Timer { running: true; interval: 600; onTriggered: root.ready = true }
}
