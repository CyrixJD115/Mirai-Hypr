import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.ii.overlay

StyledOverlayWidget {
    id: root
    title: "FPS & frame limit"
    minimumWidth: 315
    minimumHeight: contentItem.implicitHeight
    contentItem: FpsLimiterContent {
        radius: root.contentRadius
    }
}
