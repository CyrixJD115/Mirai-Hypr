import QtQuick
import ".."

// The rows of a list with keys. New ones come in and old ones leave softly, the
// others close up, and whatever stays keeps its focus.
ListView {
    id: root
    width: parent?.width ?? 0
    height: contentHeight
    interactive: false
    // A row that is "current" would take the focus from what is in it.
    currentIndex: -1
    // All of them are there: the page scrolls, not this.
    cacheBuffer: 1 << 20
    // Only for rows that come and go. What unfolds within one takes its own time.
    property bool stirs: false
    property bool ready: false
    onCountChanged: if (ready) { stirs = true; calm.restart() }
    Timer { id: calm; interval: Look.slow + 60; onTriggered: root.stirs = false }
    Timer { interval: 1; running: true; onTriggered: root.ready = true }
    Behavior on height { enabled: root.stirs; NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
    component Go: NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic }
    add: Transition { Go { property: "opacity"; from: 0; to: 1 } Go { property: "x"; from: 24; to: 0 } }
    remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Look.quick } }
    // One that is moved while it still comes in would stay half there.
    move: Transition { Go { property: "y" } Go { property: "opacity"; to: 1 } Go { property: "x"; to: 0 } }
    displaced: Transition { Go { property: "y" } Go { property: "opacity"; to: 1 } Go { property: "x"; to: 0 } }
}
