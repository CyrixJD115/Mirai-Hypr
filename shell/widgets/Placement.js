// Work in logical pixels. A free rectangle can start at an edge of the
// usable screen or just outside an obstacle. Prefer the requested centre.
function find(room, width, height, obstacles, cx, cy, columns) {
    const gap = 18
    const lastX = room.x + room.width - width, lastY = room.y + room.height - height
    if (lastX < room.x || lastY < room.y) return null
    const x = Math.max(room.x, Math.min(lastX, cx - width / 2))
    const y = Math.max(room.y, Math.min(lastY, cy - height / 2))
    const xs = [x, room.x, lastX], ys = [y, room.y, lastY]
    for (const r of obstacles) {
        xs.push(r.x + r.width + gap, r.x - width - gap)
        ys.push(r.y + r.height + gap, r.y - height - gap)
    }
    let best = null, distance = Infinity
    for (const left of xs) {
        if (left < room.x || left > lastX) continue
        const horizontal = Math.abs(x - left)
        // Tidy fills a column before moving away from the screen edge.
        const cost = columns ? horizontal * (room.height + 1) : horizontal * horizontal
        if (cost >= distance) continue
        const blocking = obstacles.filter(r => left < r.x + r.width + gap && left + width + gap > r.x)
        for (const top of ys) {
            if (top < room.y || top > lastY) continue
            const d = cost + (columns ? Math.abs(y - top) : (y - top) * (y - top))
            if (d >= distance || blocking.some(r => top < r.y + r.height + gap && top + height + gap > r.y)) continue
            distance = d
            best = { x: left, y: top, width, height }
        }
    }
    return best
}
