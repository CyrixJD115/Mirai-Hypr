import QtQuick
import "."

Text {
    property bool title: false
    color: title ? Look.accent : Look.fg
    textFormat: Text.PlainText // names come from strangers
    elide: Text.ElideRight
    font { family: title ? Look.head : Look.body; pixelSize: title ? 10 : 14; letterSpacing: title ? 1.6 : 0.2; weight: Font.Medium; capitalization: title ? Font.AllUppercase : Font.MixedCase }
}
