import QtQuick
import qs.core

Text {
    property real track: 1
    color: Theme.dim
    font.family: Theme.font
    font.pixelSize: 11
    font.letterSpacing: track
    textFormat: Text.PlainText
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
}
