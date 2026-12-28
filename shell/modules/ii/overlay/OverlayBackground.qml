import QtQuick
import qs.core as Core
import qs.modules.common

Rectangle {
    id: contentItem
    anchors.fill: parent
    color: Core.Settings.o.hologram ? "transparent" : Appearance.m3colors.m3surfaceContainer
}
