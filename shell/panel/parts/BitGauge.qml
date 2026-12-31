import QtQuick
import qs.modules.common
import qs.core

// A ring with a sign in it and the number beside it, or below it.
Grid {
    id: root
    property string symbol
    property real value: 0
    property string text: Math.round(value * 100)
    property color tone: Theme.neon
    property bool alarm: false
    property bool vertical: false
    property bool number: true
    property bool moving: true
    property real size: 22
    property real letters: 12
    columns: vertical ? 1 : 2
    columnSpacing: Math.round(size * 0.22); rowSpacing: 0
    horizontalItemAlignment: Grid.AlignHCenter; verticalItemAlignment: Grid.AlignVCenter
    property color ink: alarm ? Theme.rose : tone
    Behavior on ink { ColorAnimation { duration: Theme.slow } }
    BitRing {
        width: root.size; height: root.size; thickness: Math.max(1.5, root.size / 11)
        value: Math.max(0, Math.min(1, root.value))
        tone: root.ink
        BitSign { anchors.centerIn: parent; symbol: root.symbol; size: Math.round(root.size * 0.6); fill: 1; color: root.alarm ? Theme.rose : Theme.fg }
    }
    // Always as wide as two digits, so that its neighbours stay where they are.
    Item {
        visible: root.number
        implicitWidth: Math.max(digits.width, wide.height > 0 ? wide.advanceWidth("00") : 0); implicitHeight: digits.height
        FontMetrics { id: wide; font { family: Appearance.font.family.numbers; pixelSize: Style.fit(Appearance.font.family.numbers, Math.max(1, root.letters)); features: Style.letters(Appearance.font.family.numbers, true) } }
        BitRoll { id: digits; quick: true; x: root.vertical ? (parent.width - width) / 2 : 0; text: root.text; size: root.letters; moving: root.moving; color: root.alarm ? Theme.rose : Theme.fg }
    }
}
