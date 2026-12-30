import QtQuick

Text {
    property bool caps: false
    color: Look.fg
    textFormat: Text.PlainText
    font { family: Look.font; pixelSize: caps ? 11 : 13; letterSpacing: caps ? 1.4 : 0; capitalization: caps ? Font.AllUppercase : Font.MixedCase }
}
