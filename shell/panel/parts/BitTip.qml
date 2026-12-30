import QtQuick
import qs.core
import qs.parts as Mirai

// A few words about the thing pointed at.
BitPopup {
    id: root
    property string text
    margin: 10
    wait: 450
    reachable: false
    readonly property string words: text
    Mirai.Label { width: Math.min(implicitWidth, 420); text: root.words; wrapMode: Text.Wrap; maximumLineCount: 12; track: 0.2; color: Theme.fg; font.pixelSize: 12 }
}
