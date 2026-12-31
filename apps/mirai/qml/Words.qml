import QtQuick

// `caps` is a label, `number` counts, `mono` is for codes, paths and keys; what
// wraps is there to be read. The style says which fonts these are; nobody names one.
Text {
    property bool caps: false
    property bool mono: false
    property bool number: false
    property bool title: false
    /// As large as it is in the letters of the instruments. The font to read has smaller ones and gets a little more.
    property real size: caps ? 11 : 13
    readonly property string letters: mono ? Look.mono : number ? Look.numbers : caps ? Look.label : title ? Look.title : wrapMode === Text.NoWrap ? Look.font : Look.reading
    color: Look.fg
    textFormat: Text.PlainText
    font {
        family: letters
        pixelSize: Look.sized(size, letters)
        weight: caps ? Look.labelWeight : Font.Normal
        letterSpacing: caps ? Look.track : 0
        capitalization: caps && Look.caps ? Font.AllUppercase : Font.MixedCase
        features: Look.features(letters, number)
    }
}
