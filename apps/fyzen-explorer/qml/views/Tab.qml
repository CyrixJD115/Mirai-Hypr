import QtQuick
import Fyzen.Explorer 1.0

// One tab or split pane. Rust owns filesystem I/O, sorting, normalization
// and search. The GUI thread owns model mutations, focus and history.
QtObject {
    id: tab
    required property var owner
    readonly property FileModel modelo: FileModel {}
    property string caminho: ""
    readonly property bool ehLixeira: caminho === "trash:"
    readonly property bool ehRecentes: caminho === "recent:"
    property string titulo: ""
    property string codigo: "0x000000"
    property var migalhas: []
    property bool carregando: false
    // True while the folder on screen is read again, and in the carregou that
    // follows. Views update in place then, instead of making an entrance.
    readonly property bool atualizacao: caminho !== "" && _lido === caminho
    property string _lido: ""
    property string erro: ""
    readonly property bool negado: erro !== "" && erro === owner.textos["erro.semPermissao"]
    property string livre: ""
    property string contagem: ""
    property var grupos: []

    property string visao: "pilhas"
    property string ordem: "nome"
    property bool decrescente: false
    property bool mostrarOcultos: false
    property bool agruparTipos: false
    property bool agrupar: false
    property string filtro: ""

    property int atual: -1
    property var selecionados: []
    readonly property int qtdSelecionados: selecionados.length
    property string tamanhoSelecao: ""
    property bool buscando: false
    property bool modoBusca: false
    property string textoBusca: ""
    property var historico: []
    readonly property bool podeVoltar: _position > 0
    readonly property bool podeAvancar: _position + 1 < _history.length

    signal caminhoMudou()
    signal estadoMudou()
    signal opcoesMudou()
    signal selecaoMudou()
    signal atualMudou()
    signal gruposMudou()
    signal carregou()
    // Around a refresh that added or removed files. chegaram has new paths,
    // sairam rows that are gone, trocaram old paths by new ones after a rename
    // and antes the index every path had.
    signal vaiMudar()
    signal mudou(var chegaram, var sairam, var trocaram, var antes)
    signal navegou(string direcao)

    property var _history: []
    property int _position: -1
    property var _all: []
    property var _visible: []
    property var _byPath: ({})
    property var _folded: ({})
    property var _index: ({})
    property var _focus: []
    property int _anchor: -1
    property bool _applying: true
    property bool _closed: false
    property var _watched: []
    property var _searchOptions: ({})
    property int _scan: 0
    property bool _suja: false
    property real _inicio: 0
    property real _custo: 0
    property int _count: 0
    property int _search: 0
    property var _pending: ({})
    property var _requested: ({})
    property var _scanOptions: ({})

    function _options() {
        return { ordem: ordem, decrescente: decrescente, agrupar: agrupar, recentes: ehRecentes }
    }
    readonly property var views: ({stacks: "pilhas", list: "lista", grid: "grade", racks: "racks"})
    readonly property var sortKeys: ({name: "nome", size: "tamanho", date: "data", type: "tipo"})
    readonly property string viewName: Object.keys(views).find(k => views[k] === visao) || "stacks"
    function _applyOptions(options) {
        if (!options) return
        if (Object.keys(views).includes(options.view)) visao = views[options.view]
        if (Object.keys(sortKeys).includes(options.sort)) ordem = sortKeys[options.sort]
        if (options.descending !== undefined) decrescente = !!options.descending
        if (options.showHidden !== undefined) mostrarOcultos = !!options.showHidden
        if (options.groupTypes !== undefined) agruparTipos = !!options.groupTypes
    }
    function _save() {
        if (_applying || _closed) return
        const options = { view: viewName, sort: Object.keys(sortKeys).find(k => sortKeys[k] === ordem),
                          descending: decrescente, showHidden: mostrarOcultos, groupTypes: agruparTipos }
        if (owner.lembrarVisaoPorPasta && caminho) owner.guardarVisaoDaPasta(caminho, options)
        else owner.lembrarPrefs(options)
        opcoesMudou()
    }
    onVisaoChanged: {
        if (_applying) return
        _save()
        if (visao === "pilhas") _automatic()
    }
    onOrdemChanged: if (!_applying) { _save(); _sort() }
    onDecrescenteChanged: if (!_applying) { _save(); _sort() }
    onAgruparChanged: if (!_applying) {
        owner.lembrarPrefs({ group: agrupar })
        opcoesMudou()
        _sort()
    }
    onAgruparTiposChanged: _save()
    onMostrarOcultosChanged: if (!_applying) {
        _save()
        if (modoBusca) return
        _stopCounts()
        for (const row of _all) if (row.ehPasta) {
            Object.assign(row, { filhos: -1, filhosLimite: false, subpastas: [], subpastasTotal: -1,
                                 arquivosTotal: -1, subpastasEstado: "" })
        }
        _publish()
        _startCounts()
    }
    onFiltroChanged: if (!_applying && !modoBusca) { opcoesMudou(); _publish() }
    onAtualChanged: {
        if (atual < -1 || atual >= _visible.length) atual = -1
        else atualMudou()
    }
    function init(path, items) {
        const prefs = owner.prefs || {}
        const settings = prefs.tab || {}
        _applyOptions(settings)
        if (owner.profile.view in views) visao = views[owner.profile.view]
        agrupar = !!settings.group
        focar(path || "~", items || [])
    }

    // Navigation keeps symlink components intact. On startup an inaccessible
    // location should display its own error in the pane.
    function _location(path, check) {
        return Native.call("tab.location", [path, caminho, check])
    }
    function _visit(place, direction, focus, fromHistory) {
        if (!place || place.erro) {
            if (place && place.negado && !owner.admin)
                owner.acessoNegado({ metodo: "abrir", args: [place.pedido], aba: tab })
            return place ? place.erro : ""
        }
        _cancel()
        _applying = true
        _focus = focus || place.focus || []
        _watch(place.watch)
        if (!fromHistory && caminho !== place.caminho) {
            _history = _history.slice(0, _position + 1).concat([place.caminho])
            _position = _history.length - 1
        }
        caminho = place.caminho
        titulo = place.titulo
        codigo = place.codigo
        migalhas = place.migalhas
        historico = _history.map((p, i) => ({
            caminho: p, titulo: p.split("/").pop() || p, atual: i === _position, k: i - _position
        }))
        _applyOptions(owner.visaoDaPasta(caminho))
        if (_focus.some(p => p.split("/").pop().startsWith("."))) mostrarOcultos = true
        filtro = ""
        modoBusca = false
        textoBusca = ""
        _clear()
        _applying = false
        caminhoMudou()
        opcoesMudou()
        navegou(direction)
        _reload()
        return ""
    }
    function irPara(text) {
        if (!text || !text.trim()) return ""
        return _visit(_location(text, true), "ir")
    }
    function focar(path, items) {
        if (path === caminho && !modoBusca) {
            _focus = items || []
            if (_focus.some(p => p.split("/").pop().startsWith("."))) {
                _applying = true
                mostrarOcultos = true
                _applying = false
                opcoesMudou()
            }
            _reload()
        } else _visit(_location(path, false), "ir", items)
    }
    function abrirIndice(i) {
        const it = item(i)
        if (!it.ehPasta) return
        const place = _location(it.caminho, true), message = _visit(place, "entrar")
        if (message && !place.negado) owner.notificar("erro", message)
    }
    function ativar(i) {
        const it = item(i)
        if (it.ehPasta) abrirIndice(i)
        else if (it.caminho && !ehLixeira) owner.abrir(it.caminho)
    }
    function voltar() { irHistorico(-1) }
    function avancar() { irHistorico(1) }
    function irHistorico(k) {
        const next = Math.max(0, Math.min(_history.length - 1, _position + k))
        if (next === _position || next < 0) return
        _position = next
        _visit(_location(_history[next], false), k < 0 ? "voltar" : "avancar", [], true)
    }
    function subir() {
        if (ehLixeira || ehRecentes) _visit(_location("~", false), "subir")
        else if (caminho !== "/") _visit(_location("..", false), "subir", [caminho])
    }
    function recarregar() {
        if (modoBusca) buscar(textoBusca, _searchOptions)
        else _reload()
    }
    function pasta_real() { return ehLixeira || ehRecentes ? "" : caminho }
    function revalidarPastas() {
        if (!_closed && !modoBusca) debounce.restart()
    }
    function fechar() {
        if (_closed) return
        _closed = true
        _cancel()
        _watch([])
    }
    function _watch(paths) {
        for (const p of _watched) Native.unwatch(p)
        _watched = paths || []
        for (const p of _watched) Native.watch(p)
    }
    function _stopCounts() {
        if (_count) Native.cancel(_count)
        _count = 0
        for (const id in _pending) Native.cancel(Number(id))
        _pending = {}
        _requested = {}
        deadlines.stop()
    }
    function _cancel() {
        debounce.stop()
        _stopCounts()
        pararBusca()
        if (_scan) Native.cancel(_scan)
        _scan = 0
        carregando = false
    }
    function _clear() {
        _lido = ""
        _all = []
        _visible = []
        _byPath = {}
        _folded = {}
        _index = {}
        _anchor = atual = -1
        _select([])
        grupos = []
        gruposMudou()
        modelo.reset([])
    }
    function _reload() {
        if (_closed) return
        _cancel()
        _suja = false
        _inicio = Date.now()
        carregando = true
        erro = ""
        _scanOptions = _options()
        _scan = Native.run("tab.scan", [caminho, _scanOptions])
        estadoMudou()
    }
    function _loaded(result, error) {
        _scan = 0
        erro = error
        livre = result ? result.free : ""
        _all = result ? result.rows.slice() : []
        // Show what is known about a folder until it has been counted again.
        const known = ["filhos", "filhosLimite", "subpastas", "subpastasTotal", "arquivosTotal", "subpastasEstado"]
        const old = _byPath, shown = _visible, before = _index, live = atualizacao && !error
        if (atualizacao) for (const row of _all) {
            const was = row.ehPasta && old[row.caminho]
            if (was && was.ehPasta) for (const key of known) row[key] = was[key]
        }
        _byPath = {}
        _folded = {}
        for (const row of _all) _register(row)
        const change = live ? _difference(old, shown) : null
        if (change) vaiMudar()
        if (_scanOptions.ordem !== ordem || _scanOptions.decrescente !== decrescente || _scanOptions.agrupar !== agrupar) _sort()
        else _publish()
        if (change) mudou(change.chegaram.filter(p => _index[p] !== undefined), change.sairam, change.trocaram, before)
        if (_focus.length) {
            const indices = _focus.map(p => indiceDe(p)).filter(i => i >= 0)
            _focus = []
            if (indices.length) {
                _anchor = atual = indices[0]
                selecionarIndices(indices, false)
            }
        }
        carregando = false
        estadoMudou()
        carregou()
        _lido = caminho
        _startCounts()
        _custo = Date.now() - _inicio
        if (_suja) debounce.start()
    }
    // A renamed file keeps its inode, so it is neither new nor gone.
    function _difference(old, shown) {
        const gone = shown.filter(row => !_byPath[row.caminho])
        const fresh = _all.filter(row => !old[row.caminho])
        if (!gone.length && !fresh.length) return null
        const inodes = {}, renamed = {}
        for (const row of gone) if (row.codigo) inodes[row.codigo] = row
        for (const row of fresh) {
            const was = inodes[row.codigo]
            if (was && was.ehPasta === row.ehPasta) { renamed[was.caminho] = row.caminho; delete inodes[row.codigo] }
        }
        const kept = new Set(Object.values(renamed))
        return { chegaram: fresh.map(row => row.caminho).filter(p => !kept.has(p)),
                 sairam: gone.filter(row => !renamed[row.caminho]), trocaram: renamed }
    }
    function _register(row) {
        // Keep the normalized search key outside the public model roles.
        _folded[row.caminho] = row._folded
        delete row._folded
        _byPath[row.caminho] = row
    }
    function _sort() {
        if (modoBusca) return
        const keys = _all.map((r, i) => ({ i: i, nome: r.nome, tipo: r.tipo, ehPasta: r.ehPasta,
                                             tamanho: r.tamanho, filhos: r.filhos, modificado: r.modificado }))
        const order = Native.call("tab.sort", [keys, _options()])
        _all = order.map(pair => {
            const row = _all[pair[0]]
            row.secao = pair[1]
            return row
        })
        _publish()
    }
    function _publish() {
        const old = item(atual).caminho
        const anchor = item(_anchor).caminho
        const prefix = filtro ? Native.call("tab.fold", [filtro]) : ""
        const rows = _all.filter(r => (mostrarOcultos || ehLixeira || !r.oculto) && (!prefix || _folded[r.caminho].includes(prefix)))
        // Views read the rows as soon as they are here.
        const selected = new Set(selecionados)
        for (const row of rows) row.selecionado = selected.has(row.caminho)
        _visible = rows
        const index = {}
        _visible.forEach((row, i) => { index[row.caminho] = i })
        _index = index
        modelo.reset(_visible)
        atual = indiceDe(old)
        _anchor = indiceDe(anchor)
        _groups()
        _select(selecionados)
        estadoMudou()
        if (visao === "pilhas") _automatic()
    }
    function _groups() {
        const groups = {}, catalog = owner.textos
        let folders = 0
        _visible.forEach((row, i) => {
            if (row.ehPasta) folders++
            if (!groups[row.grupo]) groups[row.grupo] = { indices: [], bytes: 0 }
            groups[row.grupo].indices.push(i)
            groups[row.grupo].bytes += Math.max(0, row.tamanho)
        })
        const order = ["pastas", "imagem", "video", "audio", "documento", "codigo", "compactado", "executavel", "outro"]
        const out = [], old = {}
        for (const g of grupos) old[g.id] = g
        order.forEach((key, i) => {
            const g = groups[key]
            if (!g) return
            const next = { id: key, rotulo: catalog["grupo." + key], codigo: "GRP_0x0" + (i + 1),
                              quantidade: g.indices.length, indices: g.indices, tamanhoTexto: key === "pastas" ? "" : _size(g.bytes) }
            // An unchanged group stays the same object, so its files stay put.
            out.push(JSON.stringify(old[key]) === JSON.stringify(next) ? old[key] : next)
        })
        if (out.length !== grupos.length || out.some((g, i) => g !== grupos[i])) grupos = out
        gruposMudou()
        contagem = catalog["rodape.contagem"].replace("{n}", _visible.length).replace("{pastas}", folders)
    }
    function _size(bytes) { return Native.call("tab.size", [bytes]) }

    // Directory counts arrive independently from the first visible rows.
    // Each batch is indexed by path rather than row number, since the user
    // can change order or filter during the read.
    function _startCounts() {
        const paths = _all.filter(it => it.ehPasta).map(it => it.caminho)
        if (paths.length) _count = Native.run("tab.count", [paths, mostrarOcultos])
    }
    function _automatic() {
        pedirSubpastas(_visible.slice(0, 48).map((_, i) => i))
    }
    function pedirSubpastas(indices) {
        if (_closed) return
        const paths = []
        for (const i of indices) {
            const row = _visible[i]
            if (!row || !row.ehPasta || _requested[row.caminho]) continue
            _requested[row.caminho] = true
            paths.push(row.caminho)
            row.subpastasEstado = "lendo"
        }
        if (!paths.length) return
        const job = Native.run("tab.children", [paths, mostrarOcultos])
        _pending[job] = { paths: paths, deadline: Date.now() + 3000 }
        deadlines.start()
    }
    function _patch(path, changes) {
        const row = _byPath[path]
        if (!row) return
        const i = indiceDe(path)
        for (const key in changes) {
            if (row[key] === changes[key] || JSON.stringify(row[key]) === JSON.stringify(changes[key])) continue
            row[key] = changes[key]
            if (i >= 0) modelo.update(i, key, changes[key])
        }
    }
    function _batch(token, rows) {
        if (!rows || !rows.length) return
        if (token === _search) {
            const batch = rows.slice()
            for (const row of batch) {
                _index[row.caminho] = _visible.length
                _register(row)
                _visible.push(row)
            }
            modelo.append(batch)
            _groups()
        } else if (token === _count || _pending[token]) {
            for (const pair of rows) _patch(pair[0], pair[1])
        }
    }
    function miniaturaFalhou(path) { _patch(path, { miniatura: "" }) }
    readonly property Timer deadlines: Timer {
        interval: 300
        repeat: true
        onTriggered: {
            let waiting = false
            for (const key in tab._pending) {
                const entry = tab._pending[key]
                if (Date.now() < entry.deadline) { waiting = true; continue }
                for (const path of entry.paths) {
                    const row = tab._byPath[path]
                    if (row && row.subpastasEstado === "lendo") tab._patch(path, { subpastasEstado: "tempo" })
                }
            }
            if (!waiting) stop()
        }
    }
    readonly property Timer debounce: Timer {
        // Follow a folder while it is still changing, at a pace it can keep.
        interval: Math.max(120, Math.min(1500, 3 * tab._custo))
        onTriggered: if (!tab.modoBusca) tab._reload()
    }
    readonly property Connections jobs: Connections {
        target: Native
        function onChanged(path) {
            if (!tab._closed && !tab.modoBusca && tab._watched.includes(path)) {
                if (tab.ehRecentes) tab._watch(tab._watched)
                if (tab._scan) tab._suja = true
                else if (!tab.debounce.running) tab.debounce.start()
            }
        }
        function onPartial(token, result) {
            if (!tab._closed) tab._batch(token, result)
        }
        function onFinished(token, result, error) {
            if (tab._closed) return
            if (token === tab._scan) { tab._loaded(result, error); return }
            tab._batch(token, result)
            if (token === tab._search) {
                tab._search = 0
                tab.buscando = false
                tab.erro = error
                tab.estadoMudou()
            } else if (token === tab._count) tab._count = 0
            else if (tab._pending[token]) delete tab._pending[token]
        }
    }

    function buscar(text, options) {
        if (ehLixeira || ehRecentes) return
        const opts = Object.assign({ ocultos: mostrarOcultos }, options || {})
        const filters = ["tag", "grupo", "desdeDias", "tamanhoMin", "tamanhoMax", "avaliacaoMin"]
        if (!text.trim() && !filters.some(k => opts[k] != null && opts[k] !== "")) return
        _cancel()
        modoBusca = buscando = true
        textoBusca = text
        erro = ""
        _searchOptions = opts
        _clear()
        _search = Native.run("tab.search", [caminho, text, opts])
        estadoMudou()
    }
    function pararBusca() {
        if (_search) Native.cancel(_search)
        _search = 0
        if (buscando) { buscando = false; estadoMudou() }
    }
    function sairBusca() {
        if (!modoBusca) return
        pararBusca()
        modoBusca = false
        textoBusca = ""
        _clear()
        _reload()
    }

    function indiceDe(path) { return _index[path] ?? -1 }
    function item(i) { return _visible[i] || {} }
    function pularPara(prefix) {
        const normalized = Native.call("tab.fold", [prefix])
        if (!normalized) return -1
        const start = prefix.length === 1 ? atual + 1 : Math.max(0, atual)
        for (let i = 0; i < _visible.length; i++) {
            const index = (start + i) % _visible.length
            if (_folded[_visible[index].caminho].startsWith(normalized)) return index
        }
        return -1
    }
    function _select(paths) {
        const selected = new Set(paths)
        let bytes = 0
        const visible = []
        for (const row of _visible) {
            row.selecionado = selected.has(row.caminho)
            if (row.selecionado) {
                visible.push(row.caminho)
                bytes += Math.max(0, row.tamanho)
            }
        }
        tamanhoSelecao = visible.length ? _size(bytes) : ""
        if (selecionados.length === visible.length && visible.every((p, i) => p === selecionados[i])) return
        selecionados = visible
        modelo.select(visible)
        selecaoMudou()
    }
    function selecionar(i, mode) {
        const it = _visible[i]
        if (!it) return
        if (mode !== "intervalo" || _anchor < 0 || _anchor >= _visible.length) _anchor = i
        atual = i
        if (mode === "intervalo") {
            const lo = Math.min(i, _anchor), hi = Math.max(i, _anchor)
            _select(_visible.slice(lo, hi + 1).map(row => row.caminho))
        } else if (mode === "alternar" && it.selecionado) {
            _select(selecionados.filter(p => p !== it.caminho))
        } else if (mode === "adicionar" || mode === "alternar") {
            _select(selecionados.concat([it.caminho]))
        } else _select([it.caminho])
    }
    function selecionarIndices(indices, add) {
        const paths = add ? selecionados.slice() : []
        for (const i of indices) if (_visible[i]) paths.push(_visible[i].caminho)
        _select(paths)
    }
    function selecionarPorPadrao(pattern, add) {
        if (!pattern.trim()) return 0
        const found = Native.call("tab.pattern", [pattern, _visible.map(row => row.nome)])
        if (found === -1) return -1
        selecionarIndices(found, add)
        return qtdSelecionados
    }
    function selecionarTudo() { _select(_visible.map(r => r.caminho)) }
    function limparSelecao() { _select([]) }
    function inverterSelecao() { _select(_visible.filter(r => !r.selecionado).map(r => r.caminho)) }
}
