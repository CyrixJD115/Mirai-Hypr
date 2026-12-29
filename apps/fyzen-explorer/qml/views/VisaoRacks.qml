import QtQuick
import "../components"

// The folder as a server hall, seen from above its middle aisle. Every item is
// a rack: folders have a slot for each item inside, files grow with their size
// and show their own bytes. Scrolling flies along the aisle. The rack under
// the pointer comes closer and its slots slide out, so everything can be
// reached at any distance. One unit is a pixel in the first row; everything
// further away shrinks by the same perspective.
Item {
    id: v
    function detachModel() {}
    property var aba: arquivos.aba
    property real arrival: 1
    readonly property real zm: Math.max(0.5, Math.min(3, (arquivos.zoom || 100) / 100))
    readonly property int total: { revisao; return aba ? aba.modelo.rowCount() : 0 }

    // The eye: how far the first row is, how high it looks down from, and
    // where the ground ends on screen.
    readonly property real perto: 1000
    readonly property real horizonte: Math.round(Math.max(34, Math.min(120, height * 0.13)))
    readonly property real olho: Math.max(60, height - horizonte - 44)
    // A low pane gets longer streets and smaller pictures, so that rows still
    // look over each other.
    readonly property real aperto: Math.max(0.6, Math.min(1, olho / 540))
    readonly property real um: zm * aperto
    readonly property real rua: 390 * Math.sqrt(zm) / Math.pow(aperto, 0.9)
    readonly property real lote: Math.round(168 * zm)
    readonly property real largo: Math.round(90 * zm)
    readonly property real fundo: Math.round(76 * zm)
    readonly property real teto: Math.min(olho * 0.40, 250 * zm)
    readonly property int alcance: 10
    readonly property int maxColunas: Math.max(1, Math.floor((width - 40) / lote - 0.4))
    // Few files stand closer together. The steps are wide, so that racks
    // rarely change rows when a file comes or goes.
    readonly property int colunas: Math.min(maxColunas, total <= 3 ? 3 : total <= 8 ? 4 : maxColunas)
    readonly property bool agrupada: !!aba && aba.agrupar && !aba.modoBusca

    // Rows of racks with the place they stand at, and the signs of groups.
    property var filas: []
    property var placas: []
    property int revisao: 0
    // The slot that the keyboard is on, or -1.
    property int subFoco: -1
    readonly property int focado: aba ? aba.atual : -1
    onFocadoChanged: subFoco = -1
    readonly property real ultima: filas.length ? filas[filas.length - 1].z : 0
    function montar() {
        const n = aba ? aba.modelo.rowCount() : 0, out = [], signs = []
        let z = 0, i = 0
        while (i < n) {
            let fim = n
            if (agrupada) {
                const s = aba.item(i).secao || ""
                fim = i + 1
                while (fim < n && (aba.item(fim).secao || "") === s) fim++
                z += 0.55
                signs.push({ z: z, texto: s, n: fim - i })
            }
            for (; i < fim; i += colunas, z++) out.push({ z: z, ini: i, n: Math.min(colunas, fim - i) })
            i = fim
        }
        filas = out
        placas = signs
        revisao++
    }
    function montarDepois() { Qt.callLater(montar) }
    onColunasChanged: montarDepois()
    onAgrupadaChanged: montarDepois()
    onAbaChanged: montarDepois()
    Component.onCompleted: montar()
    Connections {
        target: v.aba
        function onCarregou() { v.montarDepois() }
        function onSelecaoMudou() { v.revisao++ }
        function onOpcoesMudou() { v.montarDepois() }
        function onCaminhoMudou() { voo.contentY = 0; v.subFoco = -1; v.largar(); leitor.esquecer() }
    }
    Connections {
        target: v.aba ? v.aba.modelo : null; ignoreUnknownSignals: true
        function onModelReset() { v.montarDepois() } function onLayoutChanged() { v.montarDepois() }
        function onRowsInserted() { v.montarDepois() } function onRowsRemoved() { v.montarDepois() }
        function onDataChanged() { Qt.callLater(() => v.revisao++) }
    }
    function filaDe(k) {
        let a = 0, b = filas.length - 1
        while (a < b) { const c = (a + b + 1) >> 1; if (filas[c].ini <= k) a = c; else b = c - 1 }
        return a
    }
    function filaEm(z) {
        let a = 0, b = filas.length
        while (a < b) { const c = (a + b) >> 1; if (filas[c].z < z) a = c + 1; else b = c }
        return a
    }
    // Where a rack stands, in units. Every other row is half a lot off, so
    // the ones behind look through the gaps.
    function lugar(k) {
        if (k < 0 || k >= total || !filas.length) return null
        const f = filaDe(k), c = k - filas[f].ini
        return Qt.point((c - (filas[f].n - 1) / 2) * lote + (f % 2 ? 0.25 : -0.25) * lote, filas[f].z * rua)
    }
    function altura(it) {
        const t = it.ehPasta ? Math.log(1 + Math.max(0, it.filhos ?? 0)) / Math.log(200)
                             : Math.log(1 + Math.max(0, it.tamanho || 0) / 400) / Math.log(4e6)
        return Math.round(26 * um + (teto - 26 * um) * Math.max(0, Math.min(1, t)))
    }

    // How far the eye has flown, in rows, and how far it leans to a side.
    readonly property real chegada: 1 - Math.pow(1 - arrival, 3)
    readonly property real viagem: voo.contentY / scroll.passo - (Tema.full ? 1.6 * (1 - chegada) : 0)
    property real lado: 0
    Behavior on lado { enabled: Tema.full; NumberAnimation { duration: Tema.d(340); easing.type: Easing.OutCubic } }
    // The part of the pane that a rack takes up, or null when out of sight.
    function retDe(k) {
        const p = lugar(k); if (!p) return null
        const d = p.y / rua - viagem, z = perto + d * rua
        if (z < perto * 0.3 || d > alcance) return null
        const s = perto / z, h = altura(aba.item(k))
        return Qt.rect(width / 2 + (p.x - lado - largo / 2) * s, horizonte + (olho - h - 50 * um) * s, largo * s, (h + 50 * um + 24) * s)
    }

    // Up leads away from the viewer, the way it looks.
    function moverFoco(dx, dy, shift) {
        if (!aba || !total) return
        if (subFoco >= 0 && dy && !shift) { ciclarSub(dy); return }
        subFoco = -1
        const de = Math.max(0, aba.atual)
        let novo = de + dx
        if (dy) {
            const f = filaDe(de), g = f - dy
            if (g < 0 || g >= filas.length) return
            novo = filas[g].ini + Math.min(filas[g].n - 1, de - filas[f].ini)
        }
        novo = Math.max(0, Math.min(total - 1, novo))
        aba.selecionar(novo, shift ? "intervalo" : "unico")
        if (!shift) aba.atual = novo
        ate(novo, true)
        const p = lugar(novo)
        lado = p ? p.x * 0.14 : 0
    }
    function paginar(d) { moverFoco(0, d > 0 ? -Math.min(2, filas.length - 1 - filaDe(Math.max(0, aba.atual))) : Math.min(2, filaDe(Math.max(0, aba.atual))), false) }
    function indiceAtual() { return aba ? aba.atual : -1 }
    function mostrar(i) { ate(i, false) }
    function ate(i, suave) {
        if (!suave) scroll.stop()
        const p = lugar(i); if (!p) return
        const z = p.y / rua, c = (scroll.scrolling ? scroll.destination : voo.contentY) / scroll.passo
        const novo = z < c ? z : z > c + 1.5 ? z - 1 : c
        if (Math.abs(novo - c) > 0.01) scroll.irPara(novo * scroll.passo, suave)
    }

    // Stop at a row, never between two, where racks that were passed would
    // stand in the way.
    onViagemChanged: { if (proximo_) largar(); olhar.restart(); if (arrival >= 1) pousar.restart() }
    property real _parado: 0
    Timer {
        id: pousar
        interval: 130
        onTriggered: {
            if (scroll.scrolling || voo.flicking || voo.dragging || elastico.ativo || v.filas.length < 2) { if (elastico.ativo || scroll.scrolling) restart(); return }
            const max = Math.max(0, v.ultima - 1), z = v.viagem
            let k = v.filaEm(z), alvo = v.filas[Math.min(k, v.filas.length - 1)].z
            const antes = k > 0 ? v.filas[k - 1].z : 0
            // Go on in the direction of the flight, unless it was a nudge.
            if (alvo - z > 0.001 && (z < v._parado ? z - antes < 0.85 * (alvo - antes) : z - antes < 0.15 * (alvo - antes))) alvo = antes
            alvo = Math.min(max, alvo)
            v._parado = alvo
            if (Math.abs(alvo - z) > 0.004) scroll.irPara(alvo * scroll.passo, true)
        }
    }

    // The rack under the pointer or the keyboard comes closer after a moment.
    property var sob: null
    property var proximo_: null
    onSobChanged: { if (proximo_ && proximo_ !== sob) largar(); olhar.restart() }
    function largar() { if (proximo_) { proximo_.voltar(); proximo_ = null } }
    function trazer(t, x, y) {
        if (proximo_ === t) return
        largar()
        proximo_ = t
        t.vir(x, y)
    }
    Timer {
        id: olhar
        interval: 90
        onTriggered: {
            if (elastico.ativo || abre.running) return
            if (v.sob && !scroll.scrolling) v.trazer(v.sob, v.sob.pontoX, v.sob.pontoY)
            else if (v.sob) restart()
            else v.trazerFocado()
        }
    }
    onSubFocoChanged: trazerFocado()
    function rackDe(k) {
        for (let i = 0; i < pares.count; i++) { const t = pares.itemAt(i); if (t && t.k === k && t.visible) return t }
        return null
    }
    function trazerFocado() {
        if (sob) return
        if (subFoco < 0) { largar(); return }
        const t = rackDe(focado)
        if (t && !scroll.scrolling) trazer(t, 0, -t.h / 2)
        else olhar.restart()
    }
    function ciclarSub(d) {
        const t = rackDe(focado)
        if (!t || !t.ehPasta || !t.gavetas || !t.frente) return false
        subFoco = subFoco < 0 ? (d > 0 ? 0 : t.gavetas - 1) : (subFoco + d + t.gavetas) % t.gavetas
        return true
    }
    function sairSub() { if (subFoco < 0) return false; subFoco = -1; return true }
    function parteAtual() {
        const t = subFoco >= 0 ? rackDe(focado) : null, u = t ? t.item(subFoco) : null
        return u && u.caminho ? u : null
    }
    function abrirParte(t, u) {
        if (!u || !aba || aba.ehLixeira) return
        largar()
        if (u.mais) aba.ativar(t.k)
        else if (u.ehPasta) aba.irPara(u.caminho)
        else Ds.janela.previewItem(u)
    }
    function ativarAtual() {
        const t = subFoco >= 0 ? rackDe(focado) : null
        if (t) abrirParte(t, t.item(subFoco))
        else if (focado >= 0) Ds.janela.ativar(focado)
    }
    // A slot opens when no second click follows. Two open the rack itself.
    property real saindo: 0
    property var _clicado: null
    function clicarParte(t, i) {
        _clicado = { t: t, u: t.item(i) }
        saindo = 0
        abre.restart()
    }
    function cancelarParte() { abre.stop(); saindo = 0; _clicado = null }
    SequentialAnimation {
        id: abre
        NumberAnimation { target: v; property: "saindo"; from: 0; to: 1; duration: 270; easing.type: Easing.InOutQuad }
        ScriptAction { script: { const c = v._clicado; v._clicado = null; v.saindo = 0; if (c) { trava.restart(); v.abrirParte(c.t, c.u) } } }
    }
    // A slow double click must not open something in the next folder as well.
    Timer { id: trava; interval: 350 }

    // What the racks in sight have inside, read a few at a time.
    signal leu(string caminho)
    QtObject {
        id: leitor
        property var dados: ({})
        property var pedidos: ({})
        property int tarefa: 0
        function esquecer() { if (tarefa) Native.cancel(tarefa); tarefa = 0; dados = {}; pedidos = {} }
        function pedir() { if (!junta.running) junta.start() }
        function proximo() {
            if (tarefa || !v.aba || !v.visible) return
            const l = []
            for (let i = 0; i < pares.count; i++) {
                const t = pares.itemAt(i)
                if (t && t.visible && t.caminho && pedidos[t.caminho] !== t.versao) l.push(t)
            }
            if (!l.length) return
            l.sort((a, b) => a.d - b.d)
            const lote = l.slice(0, 16)
            for (const t of lote) pedidos[t.caminho] = t.versao
            const velhos = Object.keys(dados)
            if (velhos.length > 260) {
                const vistos = new Set()
                for (let i = 0; i < pares.count; i++) { const t = pares.itemAt(i); if (t) vistos.add(t.caminho) }
                for (const c of velhos.slice(0, 130)) if (!vistos.has(c)) { delete dados[c]; delete pedidos[c] }
            }
            tarefa = Native.run("tab.fronts", [lote.map(t => t.caminho), v.aba.mostrarOcultos])
        }
        function chegou(l) {
            for (const [c, d] of l || []) { dados[c] = d; v.leu(c) }
        }
    }
    Timer { id: junta; interval: 30; onTriggered: leitor.proximo() }
    Connections {
        target: Native
        function onPartial(tarefa, l) { if (tarefa === leitor.tarefa) leitor.chegou(l) }
        function onFinished(tarefa, l) { if (tarefa === leitor.tarefa) { leitor.tarefa = 0; leitor.chegou(l); leitor.pedir() } }
    }
    Component.onDestruction: if (leitor.tarefa) Native.cancel(leitor.tarefa)

    // Light runs down the aisle when something arrives.
    property real onda: 0
    NumberAnimation { id: anda; target: v; property: "onda"; from: 0; to: 1; duration: Tema.d(1300); easing.type: Easing.OutQuad }
    Connections {
        target: v.aba
        function onMudou(chegaram) { if (chegaram.length && mov.cheio && Tema.hologram) anda.restart() }
    }

    AlvoSoltar { etiquetaNoTopo: true; anchors.fill: parent; destino: v.aba && !v.aba.ehLixeira && !v.aba.ehRecentes && !v.aba.modoBusca ? v.aba.caminho : "" }
    Flickable {
        id: voo
        anchors.fill: parent
        contentWidth: width
        contentHeight: height + Math.max(0, v.ultima - 1) * scroll.passo
        boundsBehavior: Flickable.StopAtBounds
        AreaVazia { laco: elastico; width: voo.width; height: voo.contentHeight }
    }

    // The rack whose name is shown above it in full.
    property var falante: null
    Item {
        id: fala
        readonly property var t: v.falante
        visible: !!t && t.visible && !t.editando && elastico.ativo === false
        z: 10
        width: Math.min(v.width - 16, textoF.implicitWidth + 20); height: 24
        x: !t ? 0 : Math.max(8, Math.min(v.width - width - 14, t.x - width / 2))
        y: !t ? 0 : Math.max(4, t.y - (t.h + 74 * v.um) * t.scale - height)
        Chanfro { anchors.fill: parent; corte: 6; preenchimento: Tema.alfa(Tema.fundo, 0.94); borda: fala.t ? fala.t.cor : Tema.destaque }
        Text {
            id: textoF
            textFormat: Text.PlainText
            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
            verticalAlignment: Text.AlignVCenter; elide: Text.ElideMiddle
            text: !fala.t ? "" : (fala.t.it.nome || "") + "   " + fala.t.medida
            font.family: Tema.fTexto; font.pixelSize: 12
            color: Tema.texto
        }
    }

    readonly property bool desenha: Tema.efeitos && Tema.hologram
    ShaderEffect {
        anchors.fill: parent
        visible: v.desenha
        property vector2d size: Qt.vector2d(width, height)
        property color accent: Tema.destaque
        property color second: Tema.secundaria
        property real horizon: v.horizonte
        property real eye: v.olho
        property real near: v.perto
        property real street: v.rua
        property real block: v.lote
        property real travel: v.viagem
        property real side: v.lado
        property real wave: anda.running ? v.onda : v.arrival < 1 ? v.arrival : 0
        property real depth: v.alcance
        fragmentShader: "qrc:/assets/shaders/corredor.frag.qsb"
    }
    // A plain floor for Hologram off and for drawing without a GPU.
    Item {
        anchors.fill: parent
        visible: !v.desenha
        Rectangle { y: v.horizonte; width: parent.width; height: 1; color: Tema.alfa(Tema.destaque, 0.45) }
        Repeater {
            model: v.desenha ? 0 : v.alcance
            Rectangle {
                required property int index
                readonly property real d: index + 0.7 - (v.viagem - Math.floor(v.viagem))
                y: v.horizonte + v.olho * v.perto / (v.perto + d * v.rua)
                width: v.width; height: 1
                color: Tema.alfa(Tema.destaque, 0.22 * Math.exp(-d / 5))
            }
        }
    }

    readonly property int primeira: { revisao; return Math.max(0, filaEm(viagem - 0.95)) }
    readonly property int visiveis: Math.min(filas.length, alcance + 2)
    // A layer of their own. Rows further away have a lower z, and without it
    // they would lie behind the empty floor, out of reach of the pointer.
    Item {
        anchors.fill: parent
        Repeater {
            model: v.agrupada ? v.placas : []
            // A group's name painted on the floor in front of its first row.
            Item {
                id: placa
                required property var modelData
                readonly property real d: modelData.z - v.viagem - 0.56
                readonly property real z0: v.perto + d * v.rua
                visible: z0 > v.perto * 0.45 && d < 7
                opacity: Math.max(0, Math.min(0.9, 1.4 - d / 5)) * Math.max(0, Math.min(1, 1 + d * 2.4))
                x: v.width / 2; y: v.horizonte
                z: -modelData.z - 0.5
                Text {
                    id: nomeP
                    textFormat: Text.PlainText
                    text: (placa.modelData.texto || "").toUpperCase() + "  //  " + placa.modelData.n
                    font.family: Tema.fRotulo; font.pixelSize: 38 * v.zm; font.weight: Font.DemiBold; font.letterSpacing: 5
                    color: Tema.secundaria
                    transform: Matrix4x4 {
                        readonly property real k: 1 / placa.z0
                        readonly property real tall: 2.4
                        matrix: Qt.matrix4x4(v.perto * k, 0, 0, v.perto * k * (-nomeP.width / 2 - v.lado),
                                             0, 0, 0, v.perto * k * v.olho,
                                             0, 0, 1, 0,
                                             0, -tall * k, 0, 1 + tall * nomeP.height * k)
                    }
                }
            }
        }

        // Racks in sight. Each slot keeps its row until that is out of sight.
        Repeater {
            id: pares
            model: v.visiveis * v.colunas
            Rack {
                required property int index
                readonly property int slot: Math.floor(index / v.colunas)
                readonly property int fila: slot + Math.ceil((Math.min(v.primeira, v.filas.length - v.visiveis) - slot) / v.visiveis) * v.visiveis
                readonly property var f: v.filas[fila] || null
                readonly property int col: index % v.colunas
                k: f && col < f.n ? f.ini + col : -1
                readonly property var linha: { v.revisao; return k >= 0 && v.aba ? v.aba.item(k) : null }
                it: linha || ({})
                readonly property point casa: { v.revisao; return v.lugar(k) || Qt.point(0, 0) }
                desvio: mov.desvio(caminho)
                px: casa.x + desvio.x; pz: casa.y + desvio.y
            }
        }
        Repeater {
            model: mov.fantasmas
            Rack {
                required property string chave
                required property var model
                px: model.px; pz: model.py
                enabled: false
                fantasma: true
                parte: mov.resto(chave)
                it: mov.mortos[chave] ? mov.mortos[chave].row : ({})
            }
        }
    }
    Movimento {
        id: mov
        aba: v.aba
        // Places are on the ground here, so nothing depends on the flight.
        faixa: () => {
            if (!v.filas.length) return [0, -1]
            const a = Math.min(v.primeira, v.filas.length - 1), b = Math.min(v.filas.length - 1, a + v.visiveis - 1)
            return [v.filas[a].ini, v.filas[b].ini + v.filas[b].n - 1]
        }
        lugar: v.lugar
        assentar: v.montar
    }

    component Rack: Item {
        id: t
        property int k: -1
        property var it: ({})
        property bool fantasma: false
        property real px: 0
        property real pz: 0
        property point desvio: Qt.point(0, 0)
        property real parte: mov.dado(caminho)
        readonly property string caminho: it.caminho || ""
        readonly property bool ehPasta: !!it.ehPasta
        readonly property bool sel: !fantasma && (!!it.selecionado || elastico.marcados.has(k))
        readonly property bool atual: !fantasma && k >= 0 && !!v.aba && v.aba.atual === k && Ds.janela.focoNaArea
        readonly property bool editando: !fantasma && caminho !== "" && Ds.janela.renomeando === caminho
        readonly property color cor: ehPasta ? Tema.destaque : Tema.secundaria
        readonly property bool aceso: sel || alvo.sobre
        readonly property string medida: ehPasta ? ((it.filhos ?? -1) < 0 ? "…" : (it.filhosLimite ? "999+" : it.filhos) + " it.") : it.tamanhoTexto || ""
        readonly property bool diz: visible && (apontado || atual && d > 0.35)
        onDizChanged: if (diz) v.falante = t; else if (v.falante === t) v.falante = null
        Component.onDestruction: if (v.falante === t) v.falante = null

        readonly property real d: pz / v.rua - v.viagem
        readonly property bool ali: visible && !fantasma && d > -0.35
        // Of the front: what it shows, and how many slots or lines fit.
        property var frente: null
        readonly property string versao: caminho + "|" + (it.modificado || 0) + "|" + (ehPasta ? "" : it.tamanho) + "|" + (!!v.aba && v.aba.mostrarOcultos)
        readonly property int dentro: frente && frente.itens ? frente.total : it.filhos ?? -1
        readonly property int cabem: Math.max(1, Math.min(32, Math.floor((h - 12) / 9)))
        readonly property int gavetas: ehPasta ? Math.max(0, Math.min(cabem, dentro)) : 0
        readonly property int linhas: Math.max(2, Math.min(32, Math.round((h - 12) / 8.2)))
        readonly property int lidas: frente && frente.linhas ? frente.linhas.length : 0
        // Lights go on when the first data comes in.
        property real ligado: 0
        NumberAnimation { id: liga; target: t; property: "ligado"; from: 0; to: 1; duration: Tema.d(620); easing.type: Easing.OutCubic }
        function ler(nova) {
            const f = caminho ? leitor.dados[caminho] || null : null
            if (f === frente && !nova) return
            const apagado = !frente || nova
            frente = f
            if (!f) { liga.stop(); ligado = 0 }
            else if (apagado) { liga.stop(); if (Tema.full && !nova && !fantasma) liga.start(); else ligado = 1 }
        }
        onCaminhoChanged: { ler(true); voltarJa() }
        onVersaoChanged: leitor.pedir()
        onVisibleChanged: if (visible) leitor.pedir()
        Component.onCompleted: { ler(true); leitor.pedir() }
        Connections { target: v; function onLeu(c) { if (c === t.caminho) t.ler(false) } }
        function item(i) {
            if (!ehPasta || i < 0 || i >= gavetas || !frente || !frente.itens) return null
            if (i === gavetas - 1 && dentro > gavetas) return { mais: dentro - gavetas + 1 }
            return frente.itens[i] || null
        }
        // One number for each slot or line, for the shader and the plain look.
        readonly property var valores: {
            if (!frente) return []
            if (!ehPasta) return frente.niveis || []
            const l = []
            for (let i = 0; i < gavetas; i++) {
                const u = item(i)
                l.push(!u ? 0 : u.mais ? 3 : u.ehPasta ? 1 + 0.9 * Math.min(1, Math.log(1 + Math.max(0, u.filhos)) / Math.log(200))
                                                      : 0.9 * Math.min(1, Math.log(1 + Math.max(0, u.tamanho) / 400) / Math.log(4e6)))
            }
            return l
        }
        function matriz(de) { const l = []; for (let i = 0; i < 16; i++) l.push(valores[de + i] || 0); return Qt.matrix4x4(...l) }
        readonly property var baixa: matriz(0)
        readonly property var alta: matriz(16)

        // The pointer on the front, measured from the middle of its foot.
        property real pontoX: 0
        property real pontoY: 0
        readonly property bool apontado: ali && (ia.containsMouse || alvo.containsDrag)
        onApontadoChanged: if (apontado) v.sob = t; else if (v.sob === t) v.sob = null
        function apontar(x, y) { pontoX = x; pontoY = y; if (v.sob !== t && apontado) v.sob = t; if (!erguido) olhar.restart() }
        function gavetaEm(x, y) {
            const de = h - 6 + y
            return !gavetas || !frente || Math.abs(x) > v.largo / 2 || de < 0 || de >= h - 12 ? -1 : Math.floor(de / ((h - 12) / gavetas))
        }
        property bool erguido: false
        readonly property int gaveta: !erguido ? -1 : apontado ? gavetaEm(pontoX, pontoY) : v.focado === k ? v.subFoco : -1
        // The line and cell of a file that the pointer is on.
        readonly property var celula: {
            if (!erguido || !apontado || ehPasta || !lidas) return null
            const w = (v.largo - 14) / 8, a = (h - 12) / linhas
            const c = Math.floor((pontoX + v.largo / 2 - 7) / w), l = Math.floor((h - 6 + pontoY) / a)
            if (c < 0 || c > 7 || l < 0 || l >= linhas) return null
            const r = lidas >= linhas ? Math.floor((l + 0.5) * lidas / linhas) : l
            return r < lidas && c * 8 < frente.linhas[r][1].length ? { c: c, l: l, r: r, w: w, a: a } : null
        }
        // Come closer around the point that was pointed at, so that it stays
        // under the pointer.
        property point ancora: Qt.point(0, 0)
        property real ganho: 1
        property real lupa: erguido ? ganho : 1
        Behavior on lupa { enabled: Tema.full; NumberAnimation { duration: Tema.d(190); easing.type: Easing.OutCubic } }
        property real puxa: erguido ? 1 : 0
        Behavior on puxa { enabled: Tema.full; NumberAnimation { duration: Tema.d(170); easing.type: Easing.OutCubic } }
        function vir(x, y) {
            const p = Qt.point(casaX + x * escala, casaY + y * escala)
            if (lupa < 1.02) ancora = p
            const alto = ancora.y - (casaY - (h + 60 * v.um) * escala), baixo = casaY + 6 - ancora.y
            // Close enough to read the names on narrow slots.
            const quer = gavetas ? Math.max(1, Math.min(1.6, 14 * gavetas / (h - 12))) : 1.15
            ganho = Math.max(1, Math.min(quer / escala, alto > 1 ? (ancora.y - 6) / alto : 9, baixo > 1 ? (v.height - 6 - ancora.y) / baixo : 9))
            erguido = true
        }
        function voltar() { erguido = false }
        function voltarJa() { if (v.proximo_ === t) v.proximo_ = null; erguido = false }
        readonly property real dist: Math.max(v.perto * 0.25, v.perto + d * v.rua)
        readonly property real escala: v.perto / dist
        readonly property real casaX: v.width / 2 + xw * escala
        readonly property real casaY: v.horizonte + v.olho * escala
        readonly property real xw: px - v.lado
        readonly property real h: v.altura(it) * (fantasma ? 1 : Tema.full ? Math.min(1, Tema.arrive(v.arrival, Math.max(0, k))) : 1)
        width: v.largo
        visible: caminho !== "" && d > -0.95 && d < v.alcance
        opacity: Math.max(0, Math.min(1, (v.alcance - d) / 3)) * Math.max(0, Math.min(1, 1 + d * 1.25))
        // Nearer rows cover the ones behind.
        z: lupa > 1.001 || erguido ? (erguido ? 6 : 5) : -Math.round(pz / v.rua * 8) / 8
        x: ancora.x + (casaX - ancora.x) * lupa
        y: ancora.y + (casaY - ancora.y) * lupa
        scale: escala * lupa
        transformOrigin: Item.TopLeft

        // The lot, on the ground.
        Rectangle {
            readonly property real m: v.largo * 0.17
            visible: t.sel || t.atual || t.apontado
            width: v.largo + 2 * m; height: v.fundo + 2 * m
            color: Tema.alfa(t.cor, t.sel ? 0.30 : 0.10)
            border.color: t.atual ? Tema.secundaria : Tema.alfa(t.cor, 0.9)
            border.width: t.atual ? 3 : 1
            antialiasing: true
            transform: Matrix4x4 {
                readonly property real m: v.largo * 0.17
                matrix: Qt.matrix4x4(1, -t.xw / t.dist, 0, -v.largo / 2 - m + m * t.xw / t.dist,
                                     0, -v.olho / t.dist, 0, m * v.olho / t.dist,
                                     0, 0, 1, 0,
                                     0, 1 / t.dist, 0, 1 - m / t.dist)
            }
        }
        Digital {
            id: dig
            x: corpo.x; y: corpo.y; width: corpo.width; height: corpo.height
            progresso: t.parte; tempo: mov.agora; nome: t.it.nome || ""
            apagar: t.fantasma || mov.some(t.caminho)
            celula: Math.max(5, Math.round(8 * Math.sqrt(v.zm)))
        }
        // Everything that is written in and broken up as one picture.
        Item {
            id: corpo
            readonly property real cabeca: 62 * v.um
            width: v.lote * 0.86; height: t.h + cabeca
            x: -width / 2; y: -height
            layer.enabled: dig.camada
            layer.effect: dig.efeito
            Item {
                x: corpo.width / 2; y: corpo.height
                // The wall that faces the aisle.
                Parede {
                    rack: t; luz: t.apontado ? 1 : 0; semente: dig.semente
                    readonly property int s: t.xw > 0 ? -1 : 1
                    visible: Math.abs(t.xw) > v.largo / 2
                    width: v.fundo; height: t.h; lado: true
                    transform: Matrix4x4 {
                        readonly property int s: t.xw > 0 ? -1 : 1
                        matrix: Qt.matrix4x4(-t.xw / t.dist, 0, 0, s * v.largo / 2,
                                             -v.olho / t.dist, 1, 0, -t.h,
                                             0, 0, 1, 0,
                                             1 / t.dist, 0, 0, 1)
                    }
                }
                // The roof. Its light is what one sees of far racks.
                Rectangle {
                    width: v.largo; height: v.fundo
                    color: Tema.mistura(Tema.fundo, t.cor, t.sel ? 0.85 : t.ehPasta ? 0.42 : 0.26)
                    border.color: t.cor; border.width: 2
                    antialiasing: true
                    Rectangle { anchors.fill: parent; anchors.margins: v.largo * 0.16; color: "transparent"; border.color: Tema.alfa(t.sel ? Tema.escuro : t.cor, 0.55); antialiasing: true }
                    transform: Matrix4x4 {
                        matrix: Qt.matrix4x4(1, -t.xw / t.dist, 0, -v.largo / 2,
                                             0, -v.olho / t.dist, 0, -t.h,
                                             0, 0, 1, 0,
                                             0, 1 / t.dist, 0, 1)
                    }
                }
                Parede { id: rosto; rack: t; luz: t.apontado ? 1 : 0; semente: dig.semente; x: -v.largo / 2; y: -t.h; width: v.largo; height: t.h; oculta: t.puxa > 0 && !!gaveteiro.item }
                // The slots as real drawers while the rack is close.
                Loader {
                    id: gaveteiro
                    active: t.gavetas > 0 && !!t.frente && (t.erguido || t.puxa > 0)
                    sourceComponent: Item {
                        Repeater {
                            model: t.gavetas
                            Gaveta { rack: t }
                        }
                    }
                }
                // The cell under the pointer stands out of the wall.
                Saliente {
                    id: pino
                    readonly property var c: t.celula
                    visible: !!c
                    rack: t
                    largura: c ? c.w - 1 : 0; altura: c ? c.a - 1 : 0
                    esquerda: c ? 7 - v.largo / 2 + c.c * c.w : 0; topo: c ? 6 - t.h + c.l * c.a : 0
                    fora: c ? 30 * v.um * t.puxa : 0
                    cor: Tema.mistura(t.cor, Tema.texto, 0.65)
                }
                // Light from the roof carries the picture of the file.
                Rectangle {
                    readonly property real meio: t.h + v.fundo * 0.42 * (v.olho - t.h) / (t.dist + v.fundo * 0.42)
                    width: v.largo * 0.5; height: 34 * v.um
                    x: -width / 2 - t.xw * v.fundo * 0.42 / t.dist; y: -meio - height
                    opacity: t.sel || t.apontado ? 0.75 : 0.35
                    gradient: Gradient {
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 1; color: Tema.alfa(t.cor, 0.75) }
                    }
                }
                Item {
                    id: emblema
                    readonly property real meio: t.h + v.fundo * 0.42 * (v.olho - t.h) / (t.dist + v.fundo * 0.42)
                    property real sobe: Tema.full && (t.apontado || t.sel) ? 7 * v.um : 0
                    Behavior on sobe { enabled: Tema.full; NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutQuad } }
                    width: (mini.ok ? 74 : 38) * v.um; height: (mini.ok ? 50 : 38) * v.um
                    x: -width / 2 - t.xw * v.fundo * 0.42 / t.dist
                    y: -meio - height - (mini.ok ? 2 : 6) * v.um - sobe
                    Image {
                        id: mini
                        readonly property bool ok: status === Image.Ready && implicitWidth > 1
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectFit
                        source: arquivos.thumbnail(t.it.miniatura || "")
                        sourceSize.width: Math.round(150 * v.zm)
                        asynchronous: true
                        visible: ok
                        opacity: t.it.oculto ? 0.5 : 1
                    }
                    Icone {
                        anchors.fill: parent
                        visible: !mini.ok
                        fonte: t.it.iconeUrl || ""; path: t.caminho; folder: t.ehPasta
                        cor: t.cor
                        nitidez: t.it.oculto ? 0.5 : 1
                    }
                }
            }
        }
        // Names shrink less than racks do and stay sharp.
        Item {
            id: rotulo
            readonly property real letra: Math.max(0.62, Math.min(1.1, Math.pow(t.escala, 0.55))) * (1 + (t.lupa - 1) * 0.4)
            visible: !t.editando && (t.d < 6 || t.lupa > 1.01)
            // No room below: the sign above the rack has the name as well.
                opacity: y < -4 && t.lupa > 1.01 ? 0 : Math.max(t.lupa > 1.01 ? 1 : 0, Math.min(1, (6 - t.d) / 2))
            // Kept inside the pane when the rack is close.
            y: Math.min(5, (v.height - 4 - t.y - (nome.height + 14) * letra) / t.scale); scale: letra / t.scale; transformOrigin: Item.TopLeft
            readonly property real vao: v.lote * 0.94 * t.scale / letra
            Text {
                id: nome
                textFormat: Text.PlainText
                x: -width / 2; width: rotulo.vao
                horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle; maximumLineCount: 1
                text: Ds.decifrar(t.it.nome || "", t.parte)
                font.family: Tema.fTexto; font.pixelSize: 13; font.weight: t.sel ? Font.DemiBold : Font.Normal
                style: Text.Outline; styleColor: Tema.fundo
                color: t.sel ? Tema.destaque : t.it.oculto ? Tema.texto3 : Tema.texto
            }
            Text {
                visible: t.d < 2.4
                textFormat: Text.PlainText
                x: -width / 2; y: nome.height; width: rotulo.vao
                horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                text: t.medida
                font.family: Tema.fMono; font.pixelSize: 10
                style: Text.Outline; styleColor: Tema.fundo
                color: Tema.texto2
            }
        }
        CampoRenomear {
            z: 6; x: -width / 2 * scale; y: 3
            scale: 1 / t.scale; transformOrigin: Item.TopLeft
            width: Math.max(150, v.lote * 0.9 * t.scale); height: 26
            ativo: t.editando; alinhamento: TextInput.AlignHCenter
        }
        // Only what can be seen of a rack takes the pointer: its front, its roof,
        // the picture above it and its name, not the air beside them.
        QtObject {
            id: forma
            readonly property real telhado: t.h + v.fundo * (v.olho - t.h) / (t.dist + v.fundo)
            function contains(p: point): bool {
                const x = Math.abs(p.x + ia.x), y = -(p.y + ia.y)
                if (x > ia.width / 2 || y > t.h + 50 * v.um || y < -ia.pe) return false
                if (y > telhado) return x <= emblema.width / 2 + 3
                return y >= 0 || !rotulo.visible || x <= Math.max(v.largo / 2, nome.contentWidth / 2 * rotulo.letra / t.escala + 4)
            }
        }
        AlvoSoltar {
            id: alvo
            x: ia.x; y: ia.y; width: ia.width; height: ia.height
            enabled: t.ali
            containmentMask: forma
            readonly property var sub: t.item(t.gaveta)
            destino: !t.ehPasta ? "" : sub && sub.ehPasta ? sub.caminho : t.caminho
            onMoveu: (x, y) => { if (y >= 0) t.apontar(x + ia.x, y + ia.y) }
        }
        Interacao {
            id: ia
            // Its name belongs to it, and far racks are easier to hit.
            readonly property real pe: rotulo.visible ? 6 + (nome.height + (t.d < 2.4 ? 14 : 0)) * rotulo.letra / t.escala : 22
            x: -width / 2; y: -t.h - 50 * v.um
            width: Math.max(v.largo, 28 / t.escala); height: t.h + 50 * v.um + pe
            enabled: !t.editando && t.ali && !trava.running
            containmentMask: forma
            indice: t.k; caminho: t.caminho; ehPasta: t.ehPasta; selecionado: t.sel; laco: elastico
            parteEm: (x, y) => !t.erguido || !v.aba || v.aba.ehLixeira ? null : t.item(t.gavetaEm(x + ia.x, y + ia.y))
            onPositionChanged: (e) => t.apontar(e.x + ia.x, e.y + ia.y)
            onEntered: t.apontar(mouseX + ia.x, mouseY + ia.y)
            onPressed: v.subFoco = -1
            aoClicar: (e) => {
                rosto.tocar(e.x + ia.x + v.largo / 2, e.y + ia.y + t.h)
                if (!parteEm(e.x, e.y) || abre.running) return false
                v.clicarParte(t, t.gavetaEm(e.x + ia.x, e.y + ia.y))
                return true
            }
            onDoubleClicked: v.cancelarParte()
        }
    }
    // A box that sticks out of the front of a rack, toward the viewer.
    component Saliente: Item {
        id: sa
        property var rack
        property real esquerda: 0
        property real topo: 0
        property real largura: 0
        property real altura: 0
        property real fora: 0
        property color cor: Tema.destaque
        default property alias dentro: face.data
        readonly property real q: rack.dist / (rack.dist - fora)
        Item {
            visible: sa.fora > 0.5
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -sa.rack.xw / sa.rack.dist, 0, sa.esquerda,
                                     0, -v.olho / sa.rack.dist, 0, sa.topo,
                                     0, 0, 1, 0,
                                     0, 1 / sa.rack.dist, 0, 1)
            }
            Rectangle {
                y: -sa.fora; width: sa.largura; height: sa.fora
                color: Tema.mistura(Tema.fundo, sa.cor, 0.55)
                antialiasing: true
            }
        }
        Rectangle {
            visible: sa.fora > 0.5
            width: sa.fora; height: sa.altura
            color: Tema.mistura(Tema.fundo, sa.cor, 0.35)
            antialiasing: true
            transform: Matrix4x4 {
                // From the wall outward, on the side that can be seen.
                matrix: Qt.matrix4x4(sa.rack.xw / sa.rack.dist, 0, 0, sa.esquerda + (sa.rack.xw > 0 ? 0 : sa.largura),
                                     v.olho / sa.rack.dist, 1, 0, sa.topo,
                                     0, 0, 1, 0,
                                     -1 / sa.rack.dist, 0, 0, 1)
            }
        }
        Rectangle {
            id: face
            width: sa.largura; height: sa.altura
            color: sa.cor
            antialiasing: true
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(sa.q, 0, 0, (sa.esquerda + sa.rack.xw) * sa.q - sa.rack.xw,
                                     0, sa.q, 0, (sa.topo + v.olho) * sa.q - v.olho,
                                     0, 0, 1, 0,
                                     0, 0, 0, 1)
            }
        }
    }
    component Gaveta: Saliente {
        id: g
        required property int index
        readonly property var it: rack.item(index)
        readonly property bool escolhida: rack.gaveta === index
        readonly property bool pasta: !!it && !!it.ehPasta
        readonly property real passo: (rack.h - 12) / Math.max(1, rack.gavetas)
        readonly property real sai: v._clicado && v._clicado.t === rack && escolhida ? v.saindo : 0
        // The neighbours lean out a little, like a wave under the pointer.
        property real sobe: escolhida ? 1 : rack.gaveta < 0 ? 0.10 : 0.10 + 0.34 * Math.exp(-Math.abs(index - rack.gaveta) * 0.9)
        Behavior on sobe { enabled: Tema.full; NumberAnimation { duration: Tema.d(130); easing.type: Easing.OutCubic } }
        fora: (sobe * 46 + sai * 150) * v.um * rack.puxa
        z: sobe
        altura: Math.max(escolhida ? Math.min(17 / Math.min(1, rack.scale), 24) : 0, passo * 0.84)
        esquerda: 4 - v.largo / 2; largura: v.largo - 8
        topo: 6 - rack.h + index * passo + (passo * 0.84 - altura) / 2
        cor: escolhida ? (pasta ? Tema.secundaria : Tema.texto)
            : Tema.mistura(Tema.fundo, pasta ? Tema.destaque : Tema.secundaria, rack.sel ? 0.62 : pasta ? 0.34 : 0.20)
        Rectangle { width: 3; height: parent.height; color: g.escolhida ? Tema.escuro : g.pasta ? Tema.destaque : Tema.secundaria }
        Rectangle {
            // How big it is, as on the wall.
            readonly property real v_: g.rack.valores[g.index] || 0
            x: 3; anchors.bottom: parent.bottom; height: 1.5
            width: (parent.width - 3) * (0.26 + 0.7 * (v_ >= 3 ? 0 : v_ >= 1 ? v_ - 1 : v_) / 0.9)
            color: Tema.alfa(g.escolhida || g.rack.sel ? Tema.escuro : g.pasta ? Tema.destaque : Tema.secundaria, 0.6)
        }
        Text {
            x: 7; width: parent.width - 10; height: parent.height - 1
            visible: font.pixelSize * g.rack.scale > 6.4
            textFormat: Text.PlainText
            text: !g.it ? "" : g.it.mais ? Ds.t("dica.maisItens", { n: g.it.mais }) : g.it.nome || ""
            font.family: Tema.fTexto; font.pixelSize: Math.max(1, Math.min(g.escolhida ? 13 : 11, parent.height - 2)); font.weight: g.escolhida ? Font.DemiBold : Font.Normal
            verticalAlignment: Text.AlignVCenter; elide: Text.ElideMiddle
            color: g.escolhida || g.rack.sel ? Tema.escuro : Tema.texto
        }
    }
    component Parede: Item {
        id: w
        required property var rack
        property real luz: 0
        // Its slots are drawn as drawers now.
        property bool oculta: false
        property real anel: 0
        property point toque: Qt.point(0, 0)
        function tocar(x, y) { if (!Tema.full || rack.ehPasta) return; toque = Qt.point(x, y); bate.restart() }
        NumberAnimation { id: bate; target: w; property: "anel"; from: 0; to: 1; duration: Tema.d(620); easing.type: Easing.OutQuad }
        property bool lado: false
        property int semente: 0
        ShaderEffect {
            anchors.fill: parent
            visible: v.desenha
            property vector2d size: Qt.vector2d(w.width, w.height)
            property color tone: w.rack.cor
            property color light: w.rack.ehPasta ? Tema.secundaria : Tema.texto
            property matrix4x4 low: w.rack.baixa
            property matrix4x4 high: w.rack.alta
            property real slots: !w.rack.ehPasta ? 0 : w.oculta || !w.rack.gavetas ? -1 : w.rack.gavetas
            property real lines: w.rack.linhas
            property real rows: w.rack.lidas
            property real power: w.rack.ligado
            property real seed: w.semente % 89 + (w.lado ? 7 : 0)
            property real lit: w.rack.aceso ? 1 : w.luz > 0 ? 0.4 : 0
            Behavior on lit { enabled: Tema.full; NumberAnimation { duration: Tema.rapido } }
            property real gaze: w.lado || !w.rack.celula ? 0 : w.rack.puxa
            property vector2d pointer: Qt.vector2d(w.rack.pontoX + v.largo / 2, w.rack.pontoY + w.rack.h)
            property vector2d origin: Qt.vector2d(w.toque.x, w.toque.y)
            property real ring: w.anel < 1 ? w.anel : 0
            property real front: w.rack.puxa
            property real shade: w.lado ? 0.55 : 1
            fragmentShader: "qrc:/assets/shaders/rack.frag.qsb"
        }
        Rectangle {
            anchors.fill: parent
            visible: !v.desenha
            color: Tema.mistura(Tema.fundo, w.rack.cor, (w.rack.aceso ? 0.7 : w.luz > 0 ? 0.32 : 0.18) * (w.lado ? 0.6 : 1))
            border.color: Tema.alfa(w.rack.cor, w.lado ? 0.6 : 1)
            antialiasing: true
            Repeater {
                model: v.desenha || w.lado || w.oculta ? 0 : w.rack.ehPasta ? w.rack.gavetas : Math.min(w.rack.linhas, w.rack.lidas)
                Rectangle {
                    required property int index
                    readonly property real passo: (w.height - 12) / (w.rack.ehPasta ? w.rack.gavetas : w.rack.linhas)
                    readonly property real valor: w.rack.valores[index] || 0
                    x: 7; y: 6 + index * passo
                    height: Math.max(1, passo * (w.rack.ehPasta ? 0.62 : 0.4))
                    width: (w.width - 14) * (w.rack.ehPasta ? valor >= 3 ? 1 : 0.26 + 0.7 * (valor >= 1 ? valor - 1 : valor) / 0.9
                                                            : 0.3 + 0.7 * (valor % 512) / 512)
                    color: Tema.alfa(w.rack.aceso ? Tema.escuro : valor >= 1 && w.rack.ehPasta || !w.rack.ehPasta ? w.rack.cor : Tema.secundaria, 0.55)
                }
            }
        }
    }

    // What the pointer or the keyboard is on, written out next to its rack.
    Item {
        id: dica
        readonly property var t: v.proximo_
        readonly property var u: t ? t.item(t.gaveta) : null
        readonly property var c: t ? t.celula : null
        readonly property bool mostra: !!t && t.erguido && (!!u || !!c)
        property var _u: null
        property var _c: null
        property var _t: null
        onUChanged: if (u) { _u = u; _c = null; _t = t }
        onCChanged: if (c) { _c = c; _u = null; _t = t }
        readonly property var linha: _c && _t && _t.frente && _t.frente.linhas ? _t.frente.linhas[_c.r] || null : null
        function letras(de, ate) {
            let o = ""
            for (let i = de * 2; linha && i < Math.min(ate * 2, linha[1].length); i += 2) {
                const n = parseInt(linha[1].substr(i, 2), 16)
                o += n > 32 && n < 127 ? String.fromCharCode(n) : n === 32 ? " " : "·"
            }
            return o
        }
        z: 20
        opacity: mostra ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { enabled: Tema.full; NumberAnimation { duration: Tema.d(110) } }
        width: Math.min(v.width * 0.6, Math.max(l1.implicitWidth, l2.implicitWidth) + 46); height: 44
        readonly property real meio: !_t ? 0 : _u ? 6 - _t.h + (_t.gaveta + 0.5) * (_t.h - 12) / Math.max(1, _t.gavetas) : _c ? 6 - _t.h + (_c.l + 0.5) * _c.a : 0
        readonly property real saida: _t ? _t.dist / (_t.dist - 40 * v.um) : 1
        readonly property real alvoY: _t ? _t.y + ((meio + v.olho) * saida - v.olho) * _t.scale : 0
        readonly property real beira: v.largo / 2 + 4
        readonly property real direita: _t ? _t.x + ((beira + _t.xw) * saida - _t.xw) * _t.scale : 0
        readonly property real esquerda: _t ? _t.x + ((-beira + _t.xw) * saida - _t.xw) * _t.scale : 0
        readonly property bool aDireita: direita + 26 + width < v.width - 14 || esquerda - 26 - width < 4 && direita < v.width - esquerda
        x: Math.max(4, Math.min(v.width - width - 14, aDireita ? direita + 22 : esquerda - 22 - width))
        y: Math.max(4, Math.min(v.height - height - 4, alvoY - height / 2))
        Rectangle {
            x: dica.aDireita ? -20 : dica.width; y: Math.max(1, Math.min(dica.height - 1, dica.alvoY - dica.y)); width: 20; height: 1
            color: Tema.secundaria
        }
        Chanfro { anchors.fill: parent; corte: 7; preenchimento: Tema.alfa(Tema.fundo, 0.95); borda: Tema.secundaria }
        Icone {
            x: 9; width: 22; height: 22; anchors.verticalCenter: parent.verticalCenter
            visible: !!dica._u && !dica._u.mais
            fonte: dica._u ? dica._u.iconeUrl || "" : ""; path: dica._u ? dica._u.caminho || "" : ""; folder: !!dica._u && !!dica._u.ehPasta
            cor: dica._u && dica._u.ehPasta ? Tema.destaque : Tema.secundaria
        }
        Icone {
            x: 9; width: 22; height: 22; anchors.verticalCenter: parent.verticalCenter
            visible: !!dica._c && !!dica._t
            fonte: dica._t ? dica._t.it.iconeUrl || "" : ""; path: dica._t ? dica._t.caminho : ""; cor: Tema.secundaria
        }
        Row {
            id: l1
            x: 38; y: 6
            Text {
                visible: !!dica._u
                width: Math.min(implicitWidth, v.width * 0.6 - 50)
                textFormat: Text.PlainText; elide: Text.ElideMiddle
                text: !dica._u ? "" : dica._u.mais ? Ds.t("dica.maisItens", { n: dica._u.mais }) : dica._u.nome || ""
                font.family: Tema.fTexto; font.pixelSize: 13; color: Tema.texto
            }
            Repeater {
                model: dica._c ? 3 : 0
                Text {
                    required property int index
                    readonly property int de: dica._c ? dica._c.c * 4 : 0
                    textFormat: Text.PlainText
                    text: index === 0 ? dica.letras(0, de) : index === 1 ? dica.letras(de, de + 4) : dica.letras(de + 4, 32)
                    font.family: Tema.fMono; font.pixelSize: 12; font.bold: index === 1
                    color: index === 1 ? Tema.destaque : Tema.texto2
                }
            }
        }
        Codigo {
            id: l2
            x: 38; y: 25; tamanho: 9; color: Tema.secundaria
            text: {
                const u = dica._u, c = dica._c
                if (u) return u.mais ? Ds.t("dica.abreMae")
                    : (u.ehPasta ? Ds.t("dica.itens", { n: u.filhos > 999 ? "999+" : u.filhos }) : u.tamanhoTexto || "") + " · " + (v.aba && v.aba.ehLixeira ? u.codigo : Ds.t(u.ehPasta ? "dica.abre" : "dica.previa"))
                if (!c || !dica.linha) return ""
                const at = dica.linha[0] + c.c * 4
                return "0x" + at.toString(16).toUpperCase().padStart(8, "0") + " · " + (dica.linha[1].substr(c.c * 8, 8).match(/../g) || []).join(" ")
                    + " · " + Math.floor(100 * at / Math.max(1, dica._t.it.tamanho)) + "%"
            }
        }
    }

    Laco {
        id: elastico
        anchors.fill: parent
        alvo: voo
        rolagem: scroll
        property real partida: 0
        onArmou: partida = v.viagem
        indicesNo: (r) => {
            const l = [], y = r.y - voo.contentY, [a, b] = mov.faixa()
            // Racks flown past since the drag began stay in the band.
            for (let f = v.filaEm(partida - 0.5); f < v.filas.length && v.filas[f].z < v.viagem - 0.5; f++) {
                for (let k = v.filas[f].ini; k < v.filas[f].ini + v.filas[f].n; k++) {
                    const x = v.width / 2 + v.lugar(k).x - v.lado
                    if (k < a && x + v.largo / 2 > r.x && x - v.largo / 2 < r.x + r.width) l.push(k)
                }
            }
            for (let k = a; k <= b; k++) {
                const q = v.retDe(k)
                if (q && q.x < r.x + r.width && q.x + q.width > r.x && q.y < y + r.height && q.y + q.height > y) l.push(k)
            }
            return l
        }
    }
    Rolagem {
        id: scroll
        anchors.fill: parent; anchors.rightMargin: 2
        alvo: voo; passo: 130; zoomEnabled: true
    }
}
