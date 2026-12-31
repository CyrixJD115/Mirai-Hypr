import QtQuick

// `caps` is a label, `mono` is for numbers, codes, paths and keys. The style
// says which fonts these are; nobody names one.
Text {
    property bool caps: false
    property bool mono: caps
    color: Look.fg
    textFormat: Text.PlainText
    font { family: mono ? Look.mono : Look.font; pixelSize: caps ? 11 : 13; letterSpacing: caps ? 1.4 : 0; capitalization: caps ? Font.AllUppercase : Font.MixedCase }
}
