import QtQuick

// Arrives quickly, with a hint of overshoot. It may be sent elsewhere on the
// way without a jump.
SpringAnimation { spring: 4.16 * Look.speed * Look.speed; damping: 0.384 * Look.speed; epsilon: 0.004 }
