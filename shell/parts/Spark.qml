import QtQuick
import qs.core

// The last while as a line: `values` from 0 to 1, the newest last. With
// `reading`, the last minute of one of the live numbers.
Canvas {
    id: root
    property string reading: ""
    property var values: reading ? Readings.past[reading] ?? [] : []
    property int room: 60 // how many fit
    property color tone: Theme.neon
    implicitWidth: 160; implicitHeight: 32
    onValuesChanged: requestPaint()
    onToneChanged: requestPaint()
    onPaint: {
        const g = getContext("2d"), v = values; g.reset()
        g.fillStyle = Qt.alpha(tone, 0.14); g.fillRect(0, height - 1, width, 1)
        if (!v?.length) return
        const x = i => width - (v.length - 1 - i) / (room - 1) * width, y = i => height - 2 - Math.max(0, Math.min(1, v[i])) * (height - 4)
        g.beginPath(); g.moveTo(x(0), y(0))
        for (let i = 1; i < v.length; ++i) g.lineTo(x(i), y(i))
        g.strokeStyle = tone; g.lineWidth = 1; g.stroke()
        g.lineTo(width, height); g.lineTo(x(0), height); g.fillStyle = Qt.alpha(tone, 0.08); g.fill()
    }
}
