import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    implicitWidth: opt("width"); implicitHeight: words.height
    Label { id: words; width: parent.width; text: String(root.opt("text")).replace(/\\n/g, "\n"); wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: root.opt("size"); track: 0.3; color: root.tone; lineHeight: 1.25 }
}
