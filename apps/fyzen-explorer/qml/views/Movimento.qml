import QtQuick
import "../components"

// Files arriving, leaving and making room, for every view alike. The tab says
// what changed on disk; this keeps the time and answers, for any path, how
// much of it exists and how far it still is from its place. A view only tells
// where a cell is, so recycled items never lose or repeat an animation.
Item {
    id: m
    anchors.fill: parent
    property var aba: null
    // Cells near the screen as [first, last], the path in a cell, and the
    // point where a cell is now, measured from the visible corner.
    property var faixa: () => [0, -1]
    property var chave: (k) => aba.item(k).caminho || ""
    property var lugar: (k) => null
    // From cell k to the one d further, for files that come from off screen.
    property var passo: (k, d) => null
    // The visible corner in the coordinates that ghosts are drawn in.
    property var canto: () => Qt.point(0, 0)
    property var assentar: () => {}
    // Cells that are not files, such as a pile of files, by key: [count, row].
    property var extras: () => ({})

    readonly property bool cheio: !Tema.reduzir && !Tema.subtle && arquivos.movimento === "completo"
    readonly property bool parado: Tema.reduzir || arquivos.movimento === "minimo"
    readonly property bool ativo: relogio.running
    readonly property int tempoEscrita: Tema.d(!cheio ? 160 : Tema.hologram ? 1150 : 380)
    readonly property int tempoQueda: Tema.d(!cheio ? 140 : Tema.hologram ? 850 : 320)
    readonly property int tempoPasso: Tema.d(cheio ? 420 : 140)
    property real agora: 0
    // Files that are gone but still breaking up. Rows by key in mortos.
    readonly property ListModel fantasmas: ListModel {}
    property var mortos: ({})
    readonly property int maximo: 90

    property var _chegadas: ({})
    property var _desvios: ({})
    property var _fotos: ({})
    property var _extras: ({})
    property real _fim: 0
    property int _conta: 0

    // Progress of the file operation, eased between its reports.
    readonly property var vivo: arquivos.vivo
    property real _parte: 0
    property string _vivo: ""
    // An erased file stays as it was last seen until the folder is read again.
    property var _presos: ({})
    property var _ultimo: null
    onVivoChanged: {
        const c = vivo ? vivo.caminho : ""
        if (c !== _vivo) {
            if (_ultimo && !parado && visible) {
                if (_ultimo.apagar) { _presos[_vivo] = _resta(true); soltar.restart() }
                else _escrever(_vivo, _resta(false))
                agora += 0.01
            }
            _vivo = c; _parte = 0
        }
        _ultimo = vivo
    }
    function _resta(apagar) { return apagar ? 1 - 0.92 * _parte : 0.12 + 0.88 * _parte }
    // Write the rest of a file that is there in part.
    function _escrever(c, p) {
        if (!relogio.running) { _chegadas = {}; _desvios = {}; agora = 0 }
        _chegadas[c] = agora - p * tempoEscrita
        _fim = Math.max(_fim, agora + tempoEscrita)
    }
    // Nothing went after all, as when the operation was cancelled.
    Timer {
        id: soltar
        interval: 1200
        onTriggered: {
            const l = m._presos
            m._presos = {}
            for (const c in l) m._escrever(c, l[c])
        }
    }

    function _entre(x) { return Math.max(0, Math.min(1, x)) }
    // How much of a file exists, from 0 to 1.
    function dado(c) {
        const t = _chegadas[c], quando = agora
        let p = 1
        if (t !== undefined) p = _entre((quando - t) / tempoEscrita)
        if (vivo && vivo.caminho === c) p = Math.min(p, _resta(vivo.apagar))
        else if (_presos[c] !== undefined) p = Math.min(p, _presos[c])
        return p
    }
    function some(c) { const quando = agora; return _presos[c] !== undefined || !!vivo && vivo.apagar && vivo.caminho === c }
    function desvio(c) {
        const d = _desvios[c], quando = agora
        if (!d) return Qt.point(0, 0)
        const f = 1 - _entre((quando - d.t) / tempoPasso), g = f * f * f
        return Qt.point(d.x * g, d.y * g)
    }
    function resto(chave) {
        const f = mortos[chave], quando = agora
        return f ? f.p * (1 - _entre((quando - f.t) / tempoQueda)) : 0
    }

    function fotografar() {
        _fotos = {}
        _extras = extras()
        if (parado || !visible) return
        assentar()
        const [a, b] = faixa()
        for (let k = a; k <= b; k++) {
            const c = chave(k), p = c && lugar(k)
            if (!p) continue
            const d = desvio(c)
            _fotos[c] = { x: p.x + d.x, y: p.y + d.y, p: dado(c) }
        }
    }
    function mudar(chegaram, sairam, trocaram, antes) {
        if (parado || !visible) return
        if (!relogio.running) { _chegadas = {}; _desvios = {}; agora = 0; _fim = 0 }
        assentar()
        const mais = extras()
        chegaram = chegaram.concat(Object.keys(mais).filter(c => !_extras[c]))
        sairam = sairam.concat(Object.keys(_extras).filter(c => !mais[c]).map(c => _extras[c][1]))
        const c0 = canto(), novos = new Set(chegaram), velhos = {}
        for (const v in trocaram) velhos[trocaram[v]] = v
        let mortes = 0
        for (const row of sairam) {
            delete _presos[row.caminho]
            const f = _fotos[row.caminho]
            if (!f || fantasmas.count >= maximo) continue
            const k = "f" + _conta++, t = agora + Math.min(mortes++ * 28, 420)
            mortos[k] = { row: row, t: t, p: Math.max(0.15, f.p) }
            fantasmas.append({ chave: k, px: f.x + c0.x, py: f.y + c0.y })
            _fim = Math.max(_fim, t + tempoQueda)
        }
        // Let a file start to break up before the others take its place.
        const espera = mortes && cheio ? tempoQueda * 0.66 : 0
        const [a, b] = faixa()
        let chegadas = 0, andou = false
        for (let k = a; k <= b; k++) {
            const c = chave(k), p = c && lugar(k)
            if (!p || novos.has(c)) continue
            const f = _fotos[c] || _fotos[velhos[c]]
            let x = 0, y = 0
            if (f) { x = f.x - p.x; y = f.y - p.y }
            else {
                const i = antes[velhos[c] || c], d = i === undefined ? 0 : i - aba.indiceDe(c), q = d ? passo(k, d) : null
                if (q) { x = Math.max(-width, Math.min(width, q.x)); y = Math.max(-height, Math.min(height, q.y)) }
            }
            if (Math.abs(x) + Math.abs(y) < 0.5) { delete _desvios[c]; continue }
            // Files that already wait or move do not wait longer, or a folder
            // that keeps changing would never close its gaps.
            const ja = _desvios[c], move = ja && agora < ja.t + tempoPasso
            const t = move ? Math.max(agora, Math.min(ja.t, agora + espera)) : agora + espera
            _desvios[c] = { x: x, y: y, t: t }
            _fim = Math.max(_fim, t + tempoPasso)
            andou = true
        }
        const abre = espera + (andou && cheio ? Tema.d(170) : 0)
        for (const c of chegaram) _chegadas[c] = agora + abre
        for (let k = a; k <= b; k++) {
            const c = chave(k)
            // A pile that gained or lost files writes its upper part again.
            if (mais[c] && _extras[c] && mais[c][0] !== _extras[c][0]) {
                _chegadas[c] = agora - tempoEscrita * 0.35
                _fim = Math.max(_fim, agora + tempoEscrita)
            }
            if (novos.has(c)) _chegadas[c] = agora + abre + Math.min(chegadas++ * 60, 700)
        }
        if (chegaram.length) _fim = Math.max(_fim, agora + abre + (chegadas ? Math.min(chegadas * 60, 700) : 0) + tempoEscrita)
        _fotos = {}
        // Take effect before the next frame is drawn.
        agora += 0.01
    }
    // Another folder, view or order has nothing to do with what was moving.
    function parar() {
        _chegadas = {}; _desvios = {}; mortos = {}; _presos = {}
        soltar.stop()
        fantasmas.clear()
        _fim = 0
    }
    onAbaChanged: parar()
    onVisibleChanged: if (!visible) parar()
    Connections {
        target: m.aba
        function onVaiMudar() { m.fotografar() }
        function onMudou(chegaram, sairam, trocaram, antes) { m.mudar(chegaram, sairam, trocaram, antes) }
        function onCaminhoMudou() { m.parar() }
    }
    FrameAnimation {
        id: relogio
        running: m._fim > 0 || (!!m.vivo && !m.parado && m.visible)
        onTriggered: {
            // A slow frame delays the animation instead of skipping it.
            const dt = Math.min(50, frameTime * 1000)
            m.agora += dt
            if (m.vivo) m._parte += (m.vivo.parte - m._parte) * (1 - Math.exp(-dt / 90))
            for (let i = m.fantasmas.count - 1; i >= 0; i--) {
                const k = m.fantasmas.get(i).chave
                if (m.agora - m.mortos[k].t >= m.tempoQueda) { m.fantasmas.remove(i); delete m.mortos[k] }
            }
            if (m._fim > 0 && m.agora >= m._fim && !m.fantasmas.count) m._fim = 0
        }
        onRunningChanged: if (!running) { m._chegadas = {}; m._desvios = {} }
    }
}
