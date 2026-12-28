.pragma library

function compact(value) {
    if (value == null || !isFinite(value)) return "—"
    if (value < 1000) return String(Math.round(value))
    const unit = value >= 1e9 ? 1e9 : value >= 1e6 ? 1e6 : 1e3
    return (value / unit).toFixed(1).replace(/\.0$/, "") + (unit === 1e9 ? "B" : unit === 1e6 ? "M" : "K")
}

function percent(value) {
    return value == null ? "—" : Math.round(value * 100) + "%"
}

function reset(target, now) {
    if (!target) return "Reset time unavailable"
    if (target <= now) return "Waiting for next reading"
    const minutes = Math.ceil((target - now) / 60)
    const hours = Math.floor(minutes / 60)
    const days = Math.floor(hours / 24)
    if (days) return "Resets in " + days + "d " + (hours % 24) + "h"
    return "Resets in " + (hours ? hours + "h " : "") + (minutes % 60) + "m"
}

function timestamp(epoch, clock24) {
    return epoch ? Qt.formatDateTime(new Date(epoch * 1000), "ddd, MMM d  ·  " + (clock24 ? "HH:mm" : "h:mm AP")) : "—"
}

function hourBuckets(rows) {
    const result = []
    for (let hour = 0; hour < 24; ++hour) result.push({ hour, tokens: 0, eventCount: 0 })
    for (const row of rows) {
        const bucket = result[row.hour]
        if (!bucket) continue
        bucket.tokens += row.tokens
        bucket.eventCount += row.eventCount
    }
    return result
}
