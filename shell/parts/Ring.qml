import QtQuick
import qs.core

// A ring gauge: smooth when segments is 0, otherwise the login screen's
// charge ring, lighting one segment at a time.
Canvas {
    id: root
    property real value: 0
    property int segments: 0
    property real thickness: 2
    property color tone: Theme.neon
    property color track: Qt.alpha(Theme.steel, 0.55)
    property real shown: value
    Behavior on shown { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
    onThicknessChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onShownChanged: requestPaint()
    onToneChanged: requestPaint()
    onTrackChanged: requestPaint()
    onSegmentsChanged: requestPaint()
    onPaint: {
        const g = getContext("2d"), r = Math.min(width, height) / 2 - thickness, v = Math.max(0, Math.min(1, shown))
        g.reset(); g.lineWidth = thickness; g.lineCap = segments ? "butt" : "round"
        const arc = (a, b, col) => { g.beginPath(); g.strokeStyle = col; g.arc(width / 2, height / 2, r, a, b); g.stroke() }
        const top = -Math.PI / 2
        if (!segments) {
            arc(0, Math.PI * 2, track)
            if (v > 0.005) arc(top, top + v * Math.PI * 2, tone)
            return
        }
        const step = Math.PI * 2 / segments, gap = step * 0.24
        for (let i = 0; i < segments; ++i)
            arc(top + i * step + gap / 2, top + (i + 1) * step - gap / 2, i < Math.round(v * segments) ? tone : track)
    }
}
