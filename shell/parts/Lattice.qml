import QtQuick
import qs.core

// The login screen's dot grid over its ink-to-navy fade.
Rectangle {
    id: root
    property real step: 40
    gradient: Gradient {
        GradientStop { position: 0; color: Theme.ink }
        GradientStop { position: 1; color: Theme.bg }
    }
    Canvas {
        anchors.fill: parent
        property color a: Theme.steel
        property color b: Theme.neon
        onAChanged: requestPaint()
        onBChanged: requestPaint()
        onPaint: {
            const g = getContext("2d"); g.reset()
            for (let y = root.step / 2, j = 0; y < height; y += root.step, ++j)
                for (let x = root.step / 2, i = 0; x < width; x += root.step, ++i) {
                    const lit = (i * 73 + j * 151) % 23 === 0
                    g.fillStyle = lit ? Qt.alpha(b, 0.4) : Qt.alpha(a, 0.4)
                    g.fillRect(Math.round(x), Math.round(y), 2, 2)
                }
        }
    }
}
