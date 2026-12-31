import QtQuick

// Whether any of its place on the page can be seen. What is out of sight
// stands still. `turned` tells whoever counts how many there are to see.
Item {
    id: root
    anchors.fill: parent
    signal turned(bool on)
    property bool told: false
    function tell(on) { if (on !== told) { told = on; turned(on) } }
    onSeenChanged: tell(seen)
    Component.onCompleted: tell(seen)
    Component.onDestruction: tell(false)
    readonly property Item view: { for (let p = parent; p; p = p.parent) if (p.contentItem !== undefined && p.contentY !== undefined) return p; return null }
    readonly property bool seen: {
        if (!view || !visible || height <= 0) return false;
        view.contentY; view.contentHeight;
        const y = mapToItem(view, 0, 0).y;
        return y < view.height && y + height > 0;
    }
}
