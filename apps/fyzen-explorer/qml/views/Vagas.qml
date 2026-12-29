import QtQuick

// A row per key for a view whose data lives in a JavaScript array. A new
// array inserts and removes only what differs, so items stay where they are.
QtObject {
    id: v
    readonly property ListModel linhas: ListModel {}
    property var _chaves: []
    function acertar(novas) {
        const velhas = _chaves, l = linhas
        _chaves = novas
        if (velhas.length && novas.length && Math.abs(novas.length - velhas.length) <= 128) {
            const ha = new Set(novas), havia = new Set(velhas)
            const fora = [], dentro = []
            velhas.forEach((c, i) => { if (!ha.has(c)) fora.push(i) })
            novas.forEach((c, i) => { if (!havia.has(c)) dentro.push(i) })
            if (fora.length + dentro.length <= 128) {
                // Neighbours go and come together, so the view works once.
                for (let i = fora.length - 1, a; i >= 0; i = a - 1) {
                    for (a = i; a > 0 && fora[a - 1] === fora[a] - 1;) a--
                    l.remove(fora[a], i - a + 1)
                }
                for (let i = 0, b; i < dentro.length; i = b) {
                    for (b = i + 1; b < dentro.length && dentro[b] === dentro[b - 1] + 1;) b++
                    l.insert(Math.min(dentro[i], l.count), _novas(b - i))
                }
            }
        }
        if (l.count > novas.length) l.remove(novas.length, l.count - novas.length)
        else if (l.count < novas.length) l.append(_novas(novas.length - l.count))
    }
    function _novas(n) { return Array.from({ length: n }, () => ({ vaga: 0 })) }
}
