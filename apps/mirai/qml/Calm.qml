import QtQuick

// Glides, without overshoot.
SpringAnimation { spring: 0.96 * Look.speed * Look.speed; damping: 0.248 * Look.speed; epsilon: 0.004 }
