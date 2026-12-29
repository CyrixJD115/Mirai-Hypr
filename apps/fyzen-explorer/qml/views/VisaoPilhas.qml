import QtQuick
import "../components"

// Folders form stacks. Opening a type group spreads its files into a fan.
Item {
    id: v
    function detachModel() { grade.model = null; fileira.model = null }
    property var aba: arquivos.aba
    property int cursor: 0
    property int subFoco: -1
    onCursorChanged: subFoco = -1
    property var leque: null
    property int paginaLeque: 0
    readonly property var grupos: aba ? aba.grupos : []
    readonly property var gPastas: grupos.find(g => g.id === "pastas") || null
    readonly property var gArquivos: grupos.filter(g => g.id !== "pastas")
    readonly property bool agruparTipos: Ds.janela.agruparTiposDe(aba)
    readonly property var entradas: {
        const pastas = gPastas ? gPastas.indices : []
        if (agruparTipos) return pastas.map(i => ({ tipo: "pasta", indice: i })).concat(gArquivos.map(g => ({ tipo: "grupo", grupo: g })))
        const ehP = {}
        for (const i of pastas) ehP[i] = true
        let todos = pastas.slice()
        for (const g of gArquivos) todos = todos.concat(g.indices)
        todos.sort((a, b) => a - b)
        return todos.map(i => ({ tipo: ehP[i] ? "pasta" : "arquivo", indice: i }))
    }
    Vagas { id: vagas }
    Vagas { id: vagasLeque }
    function acertarVagas() { vagas.acertar(entradas.map(e => e.grupo ? "grupo:" + e.grupo.id : aba.item(e.indice).caminho)) }
    function acertarLeque() { vagasLeque.acertar(indicesLeque.map(i => aba.item(i).caminho)) }
    onEntradasChanged: acertarVagas()
    onIndicesLequeChanged: acertarLeque()
    readonly property var entradaAtual: entradas[cursor] || null
    readonly property var grupoAtual: entradaAtual && entradaAtual.tipo === "grupo" ? entradaAtual.grupo : null
    readonly property real zoom: Math.max(0.5, Math.min(3, (arquivos.zoom || 100) / 100))
    readonly property real celW: Math.round(168 * zoom)
    readonly property real celH: Math.round(190 * zoom)
    readonly property int colunasW: Math.max(1, Math.floor((width - 24) / celW))

    property int geracao: 0
    readonly property int maxMontagem: 60
    Connections { target: v.aba; function onCarregou() { v.carregar() } }
    // Counts every reading of the folder; geracao only those that open it.
    property int leituras: 0
    function carregar() {
        atualizarLeque()
        cursor = Math.max(0, Math.min(cursor, entradas.length - 1))
        leituras++
        if (aba.atualizacao) return
        subFoco = -1
        tGeracao = Date.now()
        geracao++
        aoCarregar()
    }
    Connections { target: v.aba; function onCaminhoMudou() { v.leque = null; v.cursor = 0; v.aoMudarCaminho() } }

    property var origem: null
    property string _caminho: ""
    Component.onCompleted: { _caminho = aba ? aba.caminho : ""; acertarVagas() }
    onAbaChanged: { _caminho = aba ? aba.caminho : ""; origem = null; _voltarPara = "" }
    property string _voltarPara: ""
    function marcarOrigem(pl) {
        if (!pl) return
        origem = { caixa: pl.mapToItem(v, 0, 0, pl.width, pl.height), n: pl.n, cor: pl.cor, escala: pl.escala, quando: Date.now() }
    }
    function dentroDe(filho, pai) { return pai !== "" && filho !== pai && filho.startsWith(pai === "/" ? "/" : pai + "/") }
    function caixaPadrao() { return Qt.rect(v.width / 2 - celW / 2, 40, celW, celH * 0.7) }
    function aoMudarCaminho() {
        const novo = aba ? aba.caminho : "", ant = _caminho
        _caminho = novo
        _voltarPara = ""
        if (dentroDe(novo, ant)) {
            const o = origem && Date.now() - origem.quando < 2500 ? origem : null
            lequeT.entrar(o ? o.caixa : caixaPadrao(), o ? o.n : 5, o ? o.cor : Tema.destaque, o ? o.escala : zoom)
        } else if (dentroDe(ant, novo)) {
            _voltarPara = (novo === "/" ? "/" : novo + "/") + ant.slice(novo === "/" ? 1 : novo.length + 1).split("/")[0]
        }
        origem = null
    }
    function aoCarregar() {
        fundo.passar()
        if (!_voltarPara) return
        const alvo = _voltarPara
        _voltarPara = ""
        const ind = aba.indiceDe(alvo), k = entradas.findIndex(e => e.tipo === "pasta" && e.indice === ind)
        if (k >= 0) {
            cursor = k
            grade.forceLayout()
            rolarAte(k)
            const c = grade.itemAtIndex(k)
            if (c) { const pl = c.pilha; lequeT.voltar(pl.mapToItem(v, 0, 0, pl.width, pl.height), pl.n, pl.cor, pl.escala); return }
        }
        lequeT.voltar(caixaPadrao(), 5, Tema.destaque, zoom)
    }
    Connections { target: v.aba; function onSelecaoMudou() { v.sincronizarCursor() } }

    function sincronizarCursor() {
        if (!aba) return
        const k = entradas.findIndex(e => e.tipo !== "grupo" && e.indice === aba.atual)
        if (k >= 0) cursor = k
    }
    function pilhaAtual() {
        const e = entradaAtual
        if (!e || e.tipo !== "pasta") return null
        const c = grade.itemAtIndex(cursor)
        return c ? c.pilha : null
    }
    function ciclarSub(d) {
        const pl = pilhaAtual()
        if (!pl || !pl.modoSub) return false
        const m = pl.n - 1
        if (m < 1) return false
        subFoco = subFoco < 1 ? (d > 0 ? 1 : m) : ((subFoco - 1 + d + m) % m) + 1
        return true
    }
    function sairSub() { if (subFoco < 0) return false; subFoco = -1; return true }
    function abrirPainel(pl, i, indicePasta) {
        const d = pl ? pl.painel(i) : null
        if (!d) return false
        if (d.mais || d.raiz) aba.ativar(indicePasta)
        else aba.irPara(d.caminho)
        return true
    }
    function moverFoco(dx, dy, shift) {
        if (leque) { moverLeque(dx + dy * fileira.colunas); return }
        if (subFoco >= 0 && dy !== 0 && !shift) { ciclarSub(dy); return }
        subFoco = -1
        if (entradas.length === 0) return
        const novo = Math.max(0, Math.min(entradas.length - 1, cursor + dx + dy * colunasW))
        focar(novo, shift ? "intervalo" : "unico")
    }
    function focar(k, modo) {
        cursor = k
        const e = entradas[k]
        if (!e) return
        if (e.tipo !== "grupo") aba.selecionar(e.indice, modo || "unico")
        else aba.limparSelecao()
        rolarAte(k)
    }
    function ativarAtual() {
        const e = entradaAtual
        if (!e) return
        if (e.tipo === "pasta") marcarOrigem(pilhaAtual())
        if (subFoco >= 0 && e.tipo === "pasta" && abrirPainel(pilhaAtual(), subFoco, e.indice)) return
        if (e.tipo === "pasta" || e.tipo === "arquivo") aba.ativar(e.indice)
        else abrirLeque(e.grupo)
    }
    function abrirLeque(g) {
        const c = celulaDoGrupo(g)
        if (c) lequeT.entrar(c.pilha.mapToItem(v, 0, 0, c.pilha.width, c.pilha.height), c.pilha.n, c.pilha.cor, c.pilha.escala)
        leque = g; paginaLeque = 0; posLeque = 0; if (g.indices.length) aba.selecionar(g.indices[0], "unico")
    }
    function fecharLeque() {
        const g = leque
        leque = null; aba.limparSelecao()
        const c = g ? celulaDoGrupo(g) : null
        if (c) Qt.callLater(() => lequeT.voltar(c.pilha.mapToItem(v, 0, 0, c.pilha.width, c.pilha.height), c.pilha.n, c.pilha.cor, c.pilha.escala))
    }
    // Stay in an open group when its folder is read again.
    function atualizarLeque() {
        if (!leque) return
        leque = gArquivos.find(g => g.id === leque.id) || null
        if (leque && !mostrarNoLeque(aba.atual)) {
            paginaLeque = Math.min(paginaLeque, Math.floor((leque.indices.length - 1) / 60))
            posLeque = Math.min(posLeque, indicesLeque.length - 1)
        }
    }
    function mostrarNoLeque(i) {
        const p = leque ? leque.indices.indexOf(i) : -1
        if (p < 0) return false
        paginaLeque = Math.floor(p / 60)
        posLeque = p % 60
        fanScroll.stop()
        fileira.positionViewAtIndex(posLeque, GridView.Contain)
        return true
    }
    function mostrar(i) {
        if (mostrarNoLeque(i)) return
        const k = entradas.findIndex(e => e.tipo !== "grupo" && e.indice === i)
        if (k < 0) return
        cursor = k
        rolarAte(k)
    }
    // Also open the group a file is in, so that its name can be edited.
    function revelar(i) {
        const g = agruparTipos && gArquivos.find(g => g.indices.includes(i))
        if (g && leque !== g) { abrirLeque(g); aba.selecionar(i, "unico") }
        else if (!g) leque = null
        mostrar(i)
    }
    function celulaDoGrupo(g) { const k = entradas.findIndex(e => e.tipo === "grupo" && e.grupo === g); return k >= 0 ? grade.itemAtIndex(k) : null }
    property int posLeque: 0
    readonly property var indicesLeque: leque ? leque.indices.slice(paginaLeque * 60, paginaLeque * 60 + 60) : []
    function moverLeque(d) {
        if (!leque) return
        let p = posLeque + d
        if (p < 0 && paginaLeque > 0) { paginaLeque--; p = 59 }
        else if (p >= indicesLeque.length && (paginaLeque + 1) * 60 < leque.indices.length) { paginaLeque++; p = 0 }
        posLeque = Math.max(0, Math.min(indicesLeque.length - 1, p))
        aba.selecionar(indicesLeque[posLeque], "unico")
        fanScroll.stop()
        fileira.positionViewAtIndex(posLeque, GridView.Contain)
    }
    function rolarAte(k) { scroll.stop(); if (k >= 0) grade.positionViewAtIndex(k, GridView.Contain) }
    function indiceAtual() {
        if (leque) return indicesLeque[posLeque] ?? -1
        const pasta = entradaAtual && entradaAtual.tipo !== "grupo" ? entradaAtual.indice : -1
        if (aba && aba.atual >= 0 && aba.atual !== pasta && aba.qtdSelecionados > 0 && aba.item(aba.atual).selecionado) return aba.atual
        return pasta
    }

    readonly property var dicaPilha: {
        if (pilhaHover && pilhaHover.painelHover >= 0) return pilhaHover
        const pl = subFoco >= 0 ? pilhaAtual() : null
        return pl && pl.destacado >= 0 ? pl : null
    }

    FundoTecnico { id: fundo; anchors.fill: parent; z: -1; cor: Tema.destaque }
    LequeTransicao { id: lequeT; anchors.fill: parent }

    property int revModelo: 0
    property int revLeque: 0
    Connections {
        target: v.aba ? v.aba.modelo : null
        function onRowsInserted() { v.revModelo++ }
        function onRowsRemoved() { v.revModelo++ }
        function onModelReset() { v.revModelo++ }
        function onLayoutChanged() { v.revModelo++ }
        function onDataChanged() { if (v.leque) v.revLeque++ }
    }
    property real tGeracao: 0
    property var pilhaHover: null
    AlvoSoltar { etiquetaNoTopo: true; anchors.fill: parent; visible: !v.leque; destino: v.aba && !v.aba.ehLixeira && !v.aba.ehRecentes ? v.aba.caminho : "" }
    AreaVazia { anchors.fill: parent; visible: !v.leque; laco: elastico }
    GridView {
        id: grade
        x: Math.max(0, (v.width - width) / 2)
        width: Math.min(v.width, v.colunasW * v.celW)
        height: v.height
        visible: !v.leque
        cellWidth: v.celW; cellHeight: v.celH
        topMargin: 16; bottomMargin: 16
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: Math.round(v.celH * 2)
        reuseItems: true
        model: vagas.linhas
        property real _y: 0
        property string _pasta: ""
        onContentYChanged: if (count > 0) _y = contentY
        onCountChanged: {
            const pasta = v.aba ? v.aba.caminho : ""
            if (pasta === _pasta && _y > 0) { const y = _y; Qt.callLater(() => { grade.contentY = Math.min(y, Math.max(grade.originY - grade.topMargin, grade.contentHeight - grade.height + grade.originY + grade.bottomMargin)) }) }
            _pasta = pasta
        }
        AreaVazia {
            parent: grade.contentItem
            z: -1
            laco: elastico
            y: grade.originY - grade.topMargin
            width: grade.width; height: Math.max(grade.height, grade.contentHeight + grade.topMargin + grade.bottomMargin)
        }
        DicaPainel { parent: grade.contentItem; z: 10; pilha: v.dicaPilha; area: grade.contentItem; topo: grade.contentY }

        delegate: Item {
            id: vaga
            required property int index
            property alias pilha: celula.pilha
            width: v.celW; height: v.celH
            z: celula.z
            GridView.onPooled: celula.guardar()
            GridView.onReused: celula.voltar()
            Celula { id: celula; k: vaga.index }
        }
    }
    Movimento {
        id: mov
        aba: v.aba
        visible: !v.leque
        faixa: () => {
            const l = Math.floor((grade.contentY - grade.originY) / v.celH)
            return [Math.max(0, (l - 1) * v.colunasW), Math.min(v.entradas.length, (l + Math.ceil(grade.height / v.celH) + 2) * v.colunasW) - 1]
        }
        chave: (k) => { const e = v.entradas[k]; return !e ? "" : e.grupo ? "grupo:" + e.grupo.id : v.aba.item(e.indice).caminho || "" }
        lugar: (k) => Qt.point((k % v.colunasW) * v.celW, Math.floor(k / v.colunasW) * v.celH + grade.originY - grade.contentY)
        passo: (k, d) => v.agruparTipos ? null : Qt.point(((k + d) % v.colunasW - k % v.colunasW) * v.celW, (Math.floor((k + d) / v.colunasW) - Math.floor(k / v.colunasW)) * v.celH)
        canto: () => Qt.point(0, grade.contentY)
        extras: () => {
            const l = {}
            for (const e of v.entradas) if (e.grupo) l["grupo:" + e.grupo.id] = [e.grupo.quantidade, { grupo: e.grupo }]
            return l
        }
        assentar: () => grade.forceLayout()
    }
    Item {
        parent: grade.contentItem
        z: 4
        Repeater {
            model: mov.fantasmas
            Celula {
                required property string chave
                required property real px
                required property real py
                x: px; y: py
                enabled: false
                morto: mov.mortos[chave] ? mov.mortos[chave].row : ({})
                parte: mov.resto(chave)
            }
        }
    }

    component Celula: Item {
        id: dp
        property int k: -1
        // The row of a file that is gone and still breaking up.
        property var morto: null
        readonly property var e: morto ? morto.grupo && morto.caminho === undefined ? { tipo: "grupo", grupo: morto.grupo } : null : v.entradas[k] || null
        readonly property var g: e && e.tipo === "grupo" ? e.grupo : null
        readonly property bool grupo: !!g
        readonly property int ind: e ? (e.indice ?? -1) : -1
        property int rev: 0
        readonly property var m: { dp.rev; v.revModelo; return morto && !g ? morto : ind >= 0 && v.aba ? v.aba.item(ind) : ({}) }
        Connections {
            target: dp.ind >= 0 && v.aba ? v.aba.modelo : null
            function onDataChanged(a, b) { if (dp.ind >= a.row && dp.ind <= b.row) dp.rev++ }
        }
        readonly property bool arq: !grupo && !m.ehPasta
        readonly property bool sel: morto ? false : grupo ? v.cursor === k : !!m.selecionado || elastico.marcados.has(ind)
        readonly property bool editando: !morto && caminho !== "" && Ds.janela.renomeando === caminho
        function pega(x, y) {
            const corpo = arq ? cartaoArq : pilha
            return (x >= corpo.x && x <= corpo.x + corpo.width && y >= corpo.y && y <= corpo.y + corpo.height)
                || (y >= rotulo.y && y <= rotulo.y + rotulo.height && Math.abs(x - width / 2) <= rotulo.larguraNome / 2 + 6)
        }
        readonly property string caminho: m.caminho || ""
        readonly property string chave: grupo ? "grupo:" + g.id : caminho
        property real parte: mov.dado(chave)
        readonly property point desvio: morto ? Qt.point(0, 0) : mov.desvio(chave)
        transform: Translate { x: dp.desvio.x; y: dp.desvio.y }
        property alias pilha: pilha
        z: editando ? 3 : pilha.destacado >= 0 ? 2 : 0
        width: v.celW; height: v.celH

        function guardar() { pilha.quieta = true; pilha.painelHover = -1 }
        function voltar() { pilha.assentar(); pilha.quieta = false; dp.pedir() }
        function pedir() { if (dp.ind >= 0 && m.ehPasta && v.aba && v.aba.pedirSubpastas) v.aba.pedirSubpastas([dp.ind]) }
        Component.onCompleted: {
            pedir()
            pilha.animarMontagem = !morto && k < v.maxMontagem && Date.now() - v.tGeracao < 500
            pilha.iniciarMontagem()
        }
        Component.onDestruction: if (v.pilhaHover === pilha) v.pilhaHover = null
        Connections { target: v; function onLeiturasChanged() { dp.pedir() } function onGeracaoChanged() { pilha.animarMontagem = dp.k < v.maxMontagem; pilha.iniciarMontagem() } }
        Connections {
            target: pilha
            function onPainelHoverChanged() { if (pilha.painelHover >= 0) v.pilhaHover = pilha; else if (v.pilhaHover === pilha) v.pilhaHover = null }
        }

        Digital {
            id: dig
            x: 4; width: parent.width - 8; height: rotulo.y + 34
            progresso: dp.parte; tempo: mov.agora; nome: dp.caminho || dp.chave
            apagar: !!dp.morto || mov.some(dp.chave)
            celula: Math.max(5, Math.round(8 * Math.sqrt(v.zoom)))
        }
        // Everything that is written in and broken up as one picture.
        Item {
            id: corpo
            anchors.fill: parent
            layer.enabled: dig.camada
            layer.effect: dig.efeito
            Pilha {
                id: pilha
                visible: !dp.arq
                anchors.horizontalCenter: parent.horizontalCenter
                y: 6
                escala: v.zoom
                itens: dp.grupo ? dp.g.quantidade : (dp.m.filhos ?? -1)
                itensLimite: !dp.grupo && !!dp.m.filhosLimite
                subpastas: dp.grupo ? [] : (dp.m.subpastas || [])
                subpastasTotal: dp.grupo ? -1 : (dp.m.subpastasTotal ?? -1)
                arquivosTotal: dp.grupo ? -1 : (dp.m.arquivosTotal ?? -1)
                raizNome: dp.grupo ? "" : (dp.m.nome || ""); raizCaminho: dp.grupo ? "" : dp.caminho; raizCodigo: dp.grupo ? "" : (dp.m.codigo || "")
                painelFoco: !dp.grupo && v.cursor === dp.k ? v.subFoco : -1
                acesa: dp.sel
                parada: !!v.aba && v.aba.carregando && v.aba.atualizacao
                foco: v.cursor === dp.k && Ds.janela.focoNaArea
                hover: dp.grupo ? mg.containsMouse : ia.containsMouse
                alvoSoltar: !dp.grupo && alvo.sobre
                cor: dp.grupo ? Tema.secundaria : Tema.destaque
                atraso: Math.min(180, dp.k * 12)
            }
            // Keep stack hit targets intact when a themed folder is shown.
            Icone {
                visible: !dp.grupo && !dp.arq && (arquivos.profile.folderStyle === "native" || !!assigned)
                path: !dp.grupo && !dp.arq ? dp.caminho : ""
                folder: true
                fonte: visible ? (dp.m.iconeUrl || "") : ""
                width: Math.round(44 * v.zoom); height: width
                anchors.right: pilha.right; anchors.bottom: pilha.bottom
                scale: Tema.full && ia.containsMouse ? 1.10 : 1
                opacity: pilha.monta * (pilha.painelHover >= 0 ? 0.30 : 1)
                Behavior on scale { NumberAnimation { duration: Tema.rapido } }
            }
            Item {
                id: cartaoArq
                visible: dp.arq
                width: Math.round(124 * v.zoom); height: pilha.height - 6
                anchors.horizontalCenter: parent.horizontalCenter
                y: 9 + (dp.sel ? -4 : Tema.full && ia.containsMouse ? -3 : 0)
                scale: Tema.full && ia.pressed ? 0.96 : Tema.full && ia.containsMouse ? 1.04 : 1
                Behavior on scale { NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutQuad } }
                Behavior on y { enabled: !Tema.reduzir && !pilha.quieta; NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutCubic } }
                Chanfro {
                    x: 5; y: -5; width: parent.width; height: parent.height; corte: 9
                    preenchimento: Tema.alfa(Tema.secundaria, 0.03); borda: Tema.alfa(dp.sel ? Tema.destaque : Tema.secundaria, dp.sel ? 0.5 : 0.22)
                }
                Chanfro {
                    anchors.fill: parent; corte: 9
                    preenchimento: dp.sel ? Tema.alfa(Tema.destaque, 0.85) : Tema.alfa(Tema.secundaria, ia.containsMouse ? 0.12 : 0.06)
                    borda: dp.sel ? Tema.destaque : Tema.alfa(Tema.secundaria, ia.containsMouse ? 1 : 0.55)
                    espessura: dp.sel || (dp.k === v.cursor && Ds.janela.focoNaArea) ? 2 : 1
                    Behavior on preenchimento { ColorAnimation { duration: Tema.rapido } }
                    Behavior on borda { ColorAnimation { duration: Tema.rapido } }
                }
                Image {
                    id: miniA
                    readonly property bool ok: status === Image.Ready && implicitWidth > 1
                    anchors.fill: parent; anchors.margins: 8; anchors.topMargin: 18
                    fillMode: Image.PreserveAspectFit
                    source: dp.arq ? arquivos.thumbnail(dp.m.miniatura) : ""
                    sourceSize.width: 260
                    asynchronous: true
                    visible: ok
                    opacity: dp.m.oculto ? 0.5 : 1
                }
                Icone {
                    anchors.centerIn: parent; anchors.verticalCenterOffset: 5
                    width: Math.round(46 * v.zoom); height: width
                    visible: dp.arq && !miniA.ok
                    fonte: dp.arq ? (dp.m.iconeUrl || "") : ""
                    path: dp.arq ? dp.caminho : ""
                    cor: dp.sel ? Tema.escuro : Tema.secundaria
                }
                Codigo { x: 9; y: 5; text: dp.m.codigo || ""; tamanho: 8; color: dp.sel ? Tema.escuro : Tema.texto3 }
            }
            Rectangle {
                visible: dp.sel
                x: 3; y: rotulo.y + 2; width: 3; height: 14
                color: dp.grupo ? Tema.secundaria : Tema.destaque
            }
            RotuloPilha {
                id: rotulo
                visible: !dp.editando
                y: pilha.y + pilha.height + 6; x: 8; width: parent.width - 16
                aceso: dp.sel; titulo: dp.grupo; parte: dp.parte
                nome: dp.grupo ? dp.g.rotulo : (dp.m.nome || "")
                codigo: dp.grupo ? dp.g.codigo + " · " + dp.g.quantidade + " · " + dp.g.tamanhoTexto
                      : dp.arq ? Ds.tipoDe({ ehPasta: false, grupo: dp.m.grupo, nome: dp.m.nome }).replace(/^.* · /, "") + " · " + (dp.m.tamanhoTexto || "")
                      : (dp.m.codigo || "") + " · " + (dp.m.filhos === undefined || dp.m.filhos < 0 ? "…" : (dp.m.filhosLimite ? "999+" : dp.m.filhos))
            }
        }
        CampoRenomear {
            z: 6; x: 2; y: rotulo.y - 3; width: parent.width - 4; height: 26
            ativo: dp.editando; alinhamento: TextInput.AlignHCenter
        }
        AlvoSoltar {
            id: alvo; anchors.fill: parent; etiquetaEmbaixo: true
            enabled: !dp.grupo
            readonly property var sub: pilha.painel(pilha.painelHover)
            destino: dp.grupo || dp.arq ? "" : sub && !sub.mais ? sub.caminho : dp.caminho
            onMoveu: (x, y) => pilha.painelHover = x < 0 ? -1 : pilha.painelEm(x - pilha.x, y - pilha.y)
        }
        Interacao {
            id: ia
            anchors.fill: parent
            z: -1
            visible: !dp.grupo; enabled: !dp.grupo && !dp.editando
            indice: dp.ind; caminho: dp.caminho; ehPasta: !dp.arq; selecionado: dp.sel
            laco: elastico; pega: dp.pega
            onPressed: { v.cursor = dp.k; if (!dp.arq) v.marcarOrigem(pilha) }
            function sondar() { pilha.painelHover = containsMouse && !dp.arq ? pilha.painelEm(mouseX - pilha.x, mouseY - pilha.y) : -1 }
            onPositionChanged: sondar()
            onContainsMouseChanged: sondar()
            aoClicar: (e) => { if (dp.arq) return false; const i = pilha.painelEm(e.x - pilha.x, e.y - pilha.y); return i > 0 && v.abrirPainel(pilha, i, dp.ind) }
        }
        MouseArea {
            id: mg
            anchors.fill: parent
            visible: dp.grupo; enabled: dp.grupo
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            onPressed: (e) => {
                Ds.janela.guardarNome()
                if (e.button === Qt.LeftButton && !dp.pega(e.x, e.y)) elastico.armar(mg, e)
                else elastico.desarmar()
            }
            onClicked: (e) => { if (e.button === Qt.LeftButton && elastico.usado) return; v.cursor = dp.k; v.aba.limparSelecao(); Ds.janela.focarArea(); if (e.button === Qt.RightButton) Ds.janela.menuItem(-1, mapToItem(null, e.x, e.y)) }
            onDoubleClicked: v.abrirLeque(dp.g)
        }
    }
    Laco {
        id: elastico
        anchors.fill: parent
        visible: !v.leque
        alvo: grade
        rolagem: scroll
        readonly property rect caixa: Qt.rect(v.celW * 0.13, 6, v.celW * 0.74, v.celH - 30 * v.zoom)
        // A pile stands for a whole type, so leave those out.
        indicesNo: (r) => celulas(Qt.rect(r.x, r.y - grade.originY, r.width, r.height), v.celW, v.celH, v.colunasW, v.entradas.length, caixa)
            .map(k => v.entradas[k]).filter(e => e.tipo !== "grupo").map(e => e.indice)
    }
    Rolagem {
        id: scroll
        visible: !v.leque; anchors.fill: parent
        alvo: grade; passo: v.celH; zoomEnabled: true
    }

    Item {
        id: caixaLeque
        anchors.fill: parent
        visible: !!v.leque
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Tema.rapido } }
        Row {
            x: 16; y: 14
            spacing: 12
            Rotulo { text: v.leque ? v.leque.rotulo : ""; tamanho: 18; color: Tema.secundaria }
            Codigo { anchors.verticalCenter: parent.verticalCenter; tamanho: 10; text: v.leque ? v.leque.codigo + " // " + v.leque.quantidade + " · " + v.leque.tamanhoTexto : "" }
            Codigo {
                visible: !!v.leque && v.leque.indices.length > 60
                anchors.verticalCenter: parent.verticalCenter; tamanho: 10; color: Tema.destaque
                text: v.leque ? Ds.t("leque.pagina", { a: v.paginaLeque * 60 + 1, b: Math.min(v.leque.indices.length, v.paginaLeque * 60 + 60), n: v.leque.indices.length }) : ""
            }
        }
        Codigo { anchors.right: parent.right; anchors.rightMargin: 16; y: 18; tamanho: 9; text: Ds.t("leque.fechar") }
        Rectangle { x: 16; y: 44; width: parent.width - 32; height: 1; color: Tema.alfa(Tema.secundaria, 0.5) }
        GridView {
            id: fileira
            x: 16; y: 56
            width: parent.width - 32; height: parent.height - 64
            readonly property int colunas: Math.max(1, Math.floor(width / cellWidth))
            cellWidth: 212; cellHeight: 236
            clip: true
            model: vagasLeque.linhas
            boundsBehavior: Flickable.StopAtBounds
            AreaVazia {
                parent: fileira.contentItem
                z: -1
                laco: lacoLeque
                y: fileira.originY
                width: fileira.width; height: Math.max(fileira.height, fileira.contentHeight)
            }
            delegate: Item {
                id: vagaL
                required property int index
                width: fileira.cellWidth; height: fileira.cellHeight
                Carta { index: vagaL.index }
            }
        }
        Movimento {
            id: movLeque
            aba: v.aba
            visible: !!v.leque
            faixa: () => {
                const l = Math.floor(fileira.contentY / fileira.cellHeight)
                return [Math.max(0, (l - 1) * fileira.colunas), Math.min(v.indicesLeque.length, (l + Math.ceil(fileira.height / fileira.cellHeight) + 2) * fileira.colunas) - 1]
            }
            chave: (k) => v.aba.item(v.indicesLeque[k]).caminho || ""
            lugar: (k) => Qt.point((k % fileira.colunas) * fileira.cellWidth, Math.floor(k / fileira.colunas) * fileira.cellHeight + fileira.originY - fileira.contentY)
            canto: () => Qt.point(0, fileira.contentY)
            assentar: () => { v.atualizarLeque(); fileira.forceLayout() }
        }
        Item {
            parent: fileira.contentItem
            z: 4
            Repeater {
                model: movLeque.fantasmas
                Carta {
                    required property string chave
                    required property real px
                    required property real py
                    x: px; y: py
                    enabled: false
                    morto: movLeque.mortos[chave] ? movLeque.mortos[chave].row : ({})
                    parte: movLeque.resto(chave)
                }
            }
        }
        Laco {
            id: lacoLeque
            anchors.fill: parent
            alvo: fileira
            rolagem: fanScroll
            indicesNo: (r) => celulas(Qt.rect(r.x, r.y - fileira.originY, r.width, r.height), fileira.cellWidth, fileira.cellHeight,
                                      fileira.colunas, v.indicesLeque.length, Qt.rect(10, 14, fileira.cellWidth - 20, 170)).map(k => v.indicesLeque[k])
        }
        Rolagem {
            id: fanScroll
            x: 0; y: fileira.y; width: fileira.width + 26; height: fileira.height
            alvo: fileira; passo: fileira.cellHeight; zoomEnabled: true
        }
    }
    component Carta: Item {
        id: dl
        property int index: -1
        property var morto: null
        readonly property int ind: morto ? -1 : v.indicesLeque[index] ?? -1
        readonly property var it: { v.revModelo; v.revLeque; return morto ? morto : v.aba ? v.aba.item(ind) : ({}) }
        readonly property bool sel: !morto && (lacoLeque.marcados.has(ind) || (!!v.aba && v.aba.selecionados.includes(it.caminho)))
        readonly property bool editando: !morto && !!it.caminho && Ds.janela.renomeando === it.caminho
        readonly property string ext: { const nm = it.nome || "", p = nm.lastIndexOf("."); return p > 0 && nm.length - p <= 8 ? nm.slice(p + 1).toUpperCase() : Ds.tipoDe(it) }
        property real parte: movLeque.dado(it.caminho)
        readonly property point desvio: morto ? Qt.point(0, 0) : movLeque.desvio(it.caminho)
        transform: Translate { x: dl.desvio.x; y: dl.desvio.y }
        width: fileira.cellWidth; height: fileira.cellHeight
        Digital {
            id: digL
            x: 6; y: 2; width: parent.width - 12; height: nomeL.y + 40
            progresso: dl.parte; tempo: movLeque.agora; nome: dl.it.caminho || ""
            apagar: !!dl.morto || movLeque.some(dl.it.caminho)
            celula: 8
        }
        Item {
            id: corpoL
            anchors.fill: parent
            layer.enabled: digL.camada
            layer.effect: digL.efeito
            Item {
                id: cartao
                x: 10; y: 14 + (dl.sel ? -6 : 0)
                Behavior on y { enabled: !Tema.reduzir; NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutCubic } }
                width: parent.width - 20; height: 128
                Repeater {
                    model: 2
                    Chanfro {
                        required property int index
                        x: (2 - index) * 5; y: -(2 - index) * 5
                        width: cartao.width; height: cartao.height
                        corte: 10
                        preenchimento: Tema.alfa(Tema.secundaria, 0.03)
                        borda: Tema.alfa(dl.sel ? Tema.destaque : Tema.secundaria, dl.sel ? 0.5 : 0.22)
                    }
                }
                Chanfro {
                    anchors.fill: parent
                    corte: 10
                    preenchimento: dl.sel ? Tema.alfa(Tema.destaque, 0.85) : Tema.alfa(Tema.secundaria, ml.containsMouse ? 0.12 : 0.06)
                    borda: dl.sel ? Tema.destaque : Tema.alfa(Tema.secundaria, ml.containsMouse ? 1 : 0.55)
                    espessura: dl.sel || v.posLeque === dl.index ? 2 : 1
                }
                Image {
                    id: miniL
                    readonly property bool ok: status === Image.Ready && implicitWidth > 1
                    anchors.fill: parent; anchors.margins: 8
                    fillMode: Image.PreserveAspectFit
                    source: arquivos.thumbnail(dl.it.miniatura)
                    sourceSize.width: 360
                    asynchronous: true
                    visible: ok
                }
                Icone {
                    anchors.centerIn: parent
                    width: 64; height: 64
                    visible: !miniL.ok
                    fonte: dl.it.iconeUrl || ""
                    path: dl.it.caminho || ""
                    cor: dl.sel ? Tema.escuro : Tema.secundaria
                }
                Codigo { x: 10; y: 6; text: dl.it.codigo || ""; tamanho: 8; color: dl.sel ? Tema.escuro : Tema.texto3 }
            }
            NomeLongo {
                id: nomeL
                visible: !dl.editando
                x: 8; y: cartao.y + cartao.height + 8
                width: parent.width - 16
                texto: dl.it.nome || ""; linhas: 3; tamanho: 12; parte: dl.parte
                cor: dl.sel ? Tema.texto : Tema.texto2
            }
            Codigo {
                x: 8; y: nomeL.y + nomeL.height + 2; width: parent.width - 16
                horizontalAlignment: Text.AlignHCenter
                text: dl.ext + (dl.it.tamanhoTexto ? " · " + dl.it.tamanhoTexto : "")
                tamanho: 9; color: dl.sel ? Tema.secundaria : Tema.texto3
            }
        }
        CampoRenomear {
            z: 6; x: 4; y: nomeL.y - 4; width: parent.width - 8; height: 26
            ativo: dl.editando; alinhamento: TextInput.AlignHCenter
        }
        Interacao {
            id: ml
            anchors.fill: parent
            z: -1
            indice: dl.ind; caminho: dl.it.caminho || ""; selecionado: dl.sel
            enabled: !dl.editando
            laco: lacoLeque
            pega: (x, y) => (x >= cartao.x && x <= cartao.x + cartao.width && y >= cartao.y && y <= cartao.y + cartao.height)
                || (y >= nomeL.y && y <= nomeL.y + nomeL.height && Math.abs(x - width / 2) <= nomeL.largura / 2 + 6)
            onPressed: v.posLeque = dl.index
        }
    }
}
