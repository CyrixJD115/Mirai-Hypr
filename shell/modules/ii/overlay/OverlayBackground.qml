import QtQuick
import qs.core as Core
import qs.modules.common

Rectangle { // a surface on the panel, as far as surfaces are raised
    id: contentItem
    anchors.fill: parent
    color: Qt.alpha(Appearance.m3colors.m3surfaceContainer, Core.Style.shade)
}
