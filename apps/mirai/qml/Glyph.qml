import QtQuick

// A sign from the Nerd font. Always this one, whatever font the words are in.
Text {
    property alias size: root.font.pixelSize
    id: root
    color: Look.fg
    textFormat: Text.PlainText
    font { family: Look.glyphs; pixelSize: 16 }
}
