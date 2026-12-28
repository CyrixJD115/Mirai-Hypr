import QtQuick

// Qt timers fire on display ticks. Keep the next requested deadline instead
// of adding an entire interval to a late tick. A low frame rate changes the
// number of pictures, without stretching the transition or the music.
Timer {
    id: clock
    required property real fps
    property int durationMs: 0   // zero runs until stopped
    signal frame(real seconds, real elapsedMs)
    property double began: 0
    property double last: 0
    property double next: 0
    readonly property real period: 1000 / Math.max(1, fps)
    repeat: true

    function schedule(now) {
        const due = durationMs > 0 ? Math.min(next, began + durationMs) : next
        interval = Math.max(1, Math.round(due - now))
    }
    onRunningChanged: if (running) {
        began = last = Date.now()
        next = began + period
        schedule(began)
    }
    onPeriodChanged: if (running) {
        next = last + period
        schedule(Date.now())
    }
    onTriggered: {
        const now = Date.now()
        // Ignore a backwards wall-clock adjustment and skip overdue frames.
        if (now < last) { began -= last - now; next = now; last = now }
        const seconds = Math.min(1, (now - last) / 1000)
        last = now
        next = next + period > now ? next + period : now + period
        const elapsed = now - began
        if (durationMs > 0 && elapsed >= durationMs) { frame(seconds, elapsed); return }
        schedule(now)
        frame(seconds, elapsed)
    }
}
