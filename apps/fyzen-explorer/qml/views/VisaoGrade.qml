import QtQuick
import "../components"

// Grid view. The sectioned layout shares the same tile and keyboard
// navigation as the virtual Qt grid.
Item {
    id: v
    function detachModel() { grade.model = null }
    property var aba: arquivos.aba
    property real arrival: 1
    readonly property real zm: Math.max(0.5, Math.min(3, (arquivos.zoom || 100) / 100))
    readonly property int cw: Math.round(140 * zm)
    readonly property int ch: Math.round(128 * zm)
    readonly property int colunas: Math.max(1, Math.floor((width - 24) / cw))
    readonly property bool agrupada: !!aba && aba.agrupar && !aba.modoBusca
    readonly property int cab: 36

    property var secoes: []
    property var ordemAgr: []
    property var posDe: ({})
    property int revisao: 0
    function montar() {
        if (!agrupada) { secoes = []; ordemAgr = []; posDe = ({}); return }
        let out = [], n = aba.modelo.rowCount(), atual = null, ordem = [], pos = {}
        for (let i = 0; i < n; i++) {
            const s = aba.item(i).secao || ""
            if (s !== atual || !out.length) { out.push({ rotulo: s, indices: [] }); atual = s }
            const sec = out[out.length - 1]
            pos[i] = { s: out.length - 1, j: sec.indices.length }
            sec.indices.push(i); ordem.push(i)
        }
        let y = 4
        for (const sec of out) { sec.n = sec.indices.length; sec.y = y; y += cab + Math.ceil(sec.n / colunas) * ch + 6 }
        secoes = out; ordemAgr = ordem; posDe = pos
    }
    function montarDepois() { Qt.callLater(montar) }
    function updateTiles() { if (agrupada) revisao++ }
    onAgrupadaChanged: montarDepois()
    onColunasChanged: if (agrupada) montarDepois()
    Connections { target: v.aba; function onCarregou() { v.montarDepois() } function onSelecaoMudou() { v.revisao++ } function onOpcoesMudou() { v.montarDepois() } }
    Connections {
        target: v.aba ? v.aba.modelo : null; ignoreUnknownSignals: true
        function onModelReset() { v.montarDepois() } function onLayoutChanged() { v.montarDepois() }
        function onRowsInserted() { v.montarDepois() } function onRowsRemoved() { v.montarDepois() }
        function onDataChanged() { if (v.agrupada) Qt.callLater(v.updateTiles) }
    }
    Component.onCompleted: montar()
    function retDe(i) {
        const p = posDe[i]; if (!p) return null
        const sec = secoes[p.s]
        return Qt.rect((p.j % colunas) * cw, sec.y + cab + Math.floor(p.j / colunas) * ch, cw, ch)
    }

    function moverFoco(dx, dy, shift) {
        if (!aba || aba.modelo.rowCount() === 0) return
        let novo
        if (agrupada) {
            const p = posDe[aba.atual] || { s: 0, j: 0 }
            if (dx) {
                const k = Math.max(0, Math.min(ordemAgr.length - 1, ordemAgr.indexOf(aba.atual) + dx))
                novo = ordemAgr[k]
            } else {
                const col = p.j % colunas
                let s2 = p.s, j2 = p.j + dy * colunas
                if (j2 >= secoes[p.s].n) { if (p.s + 1 >= secoes.length) return; s2 = p.s + 1; j2 = Math.min(col, secoes[s2].n - 1) }
                else if (j2 < 0) { if (p.s === 0) return; s2 = p.s - 1; const n2 = secoes[s2].n; j2 = Math.min(Math.floor((n2 - 1) / colunas) * colunas + col, n2 - 1) }
                novo = secoes[s2].indices[j2]
            }
        } else novo = Math.max(0, Math.min(grade.count - 1, aba.atual + dx + dy * colunas))
        if (novo === undefined) return
        aba.selecionar(novo, shift ? "intervalo" : "unico")
        if (!shift) aba.atual = novo
        mostrar(novo)
    }
    function paginar(d) { moverFoco(0, d * Math.max(1, Math.floor(grade.height / ch) - 1), false) }
    function indiceAtual() { return aba ? aba.atual : -1 }
    function mostrar(i) {
        scroll.stop()
        if (!agrupada) { grade.positionViewAtIndex(i, GridView.Contain); return }
        const r = retDe(i); if (!r) return
        if (r.y - cab < agr.contentY) agr.contentY = Math.max(0, r.y - cab)
        else if (r.y + r.height > agr.contentY + agr.height) agr.contentY = r.y + r.height - agr.height
    }
    function nomeMeio(n) { return n.length > 36 ? n.slice(0, 17) + "…" + n.slice(-17) : n }

    component Tile: Item {
        id: d
        property int idx: -1
        property string nome: ""
        property string caminho: ""
        property string codigo: ""
        property string miniatura: ""
        property string iconeUrl: ""
        property bool ehPasta: false
        property bool oculto: false
        property bool sel: false
        property int filhos: -1
        property bool limite: false
        readonly property bool atual: v.aba && v.aba.atual === idx && Ds.janela.focoNaArea
        readonly property bool editando: Ds.janela.renomeando === caminho
        width: v.cw; height: v.ch
        Item {
            id: tile
            width: v.cw - 12; height: v.ch - 16
            readonly property real progress: Tema.arrive(v.arrival, d.idx)
            property real lift: Tema.full ? ia.pressed ? -0.6 : ia.containsMouse || d.sel ? 1 : 0 : 0
            Behavior on lift { NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutQuad } }
            opacity: 0.15 + 0.85 * progress
            scale: 0.9 + 0.10 * progress + 0.024 * lift
            y: 16 * (1 - progress) - 2 * lift
            Chanfro {
                anchors.fill: parent
                corte: 8
                preenchimento: d.sel ? Tema.destaque : (ia.containsMouse ? Tema.alfa(Tema.destaque, 0.10) : Tema.alfa(Tema.painel, 0.85))
                borda: alvo.sobre ? Tema.destaque : d.atual ? Tema.secundaria : (d.sel || ia.containsMouse ? Tema.destaque : Tema.alfa(Tema.destaque, 0.4))
                espessura: d.atual || alvo.sobre ? 2 : 1
                Behavior on borda { ColorAnimation { duration: Tema.rapido } }
                Behavior on preenchimento { ColorAnimation { duration: Tema.micro } }
            }
            Rectangle { anchors.fill: parent; anchors.margins: 2; color: Tema.alfa(Tema.secundaria, 0.15); visible: (laco.ativo && laco.marcados.indexOf(d.idx) >= 0) || (lacoAgr.ativo && lacoAgr.marcados.indexOf(d.idx) >= 0) }
            CodigoBarras { x: 10; y: 8; width: d.ehPasta && d.filhos >= 0 ? Math.min(44, parent.width * 0.36) : Math.min(70, parent.width * 0.55); height: 10; texto: d.codigo; cor: d.sel ? Tema.escuro : Tema.alfa(Tema.destaque, 0.85) }
            Text {
                textFormat: Text.PlainText
                anchors.right: parent.right; anchors.rightMargin: 8; y: d.ehPasta && d.filhos >= 0 ? 5 : 7
                text: d.ehPasta && d.filhos >= 0 ? (d.limite || d.filhos >= 999 ? "999+" : d.filhos) + " it." : d.codigo.slice(2)
                font.family: Tema.fMono; font.pixelSize: d.ehPasta && d.filhos >= 0 ? 11 : 8
                color: d.sel ? Tema.escuro : d.ehPasta && d.filhos >= 0 ? Tema.texto2 : Tema.texto3
            }
            Item {
                x: 10; y: 22; width: parent.width - 20; height: parent.height - 60
                Image {
                    id: mini
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    source: arquivos.thumbnail(d.miniatura)
                    sourceSize: Qt.size(Math.round(216 * v.zm), Math.round(104 * v.zm))
                    asynchronous: true
                    readonly property bool ok: status === Image.Ready && implicitWidth > 1
                    visible: ok
                    opacity: d.oculto ? 0.5 : 1
                }
                Icone {
                    anchors.centerIn: parent
                    width: Math.round(36 * v.zm); height: width
                    visible: !mini.ok
                    fonte: d.iconeUrl
                    path: d.caminho
                    folder: d.ehPasta
                    cor: d.sel ? Tema.escuro : (d.ehPasta ? Tema.destaque : Tema.texto2)
                    nitidez: d.oculto ? 0.5 : original ? 1 : 0.95
                }
            }
            NomeLongo {
                visible: !d.editando
                x: 6; y: parent.height - 35; width: parent.width - 12
                texto: d.nome; linhas: 2
                tamanho: Math.round(11 * Math.sqrt(v.zm))
                cor: d.sel ? Tema.escuro : (d.oculto ? Tema.texto3 : Tema.texto)
            }
            CampoRenomear { visible: d.editando; x: 4; y: parent.height - 32; width: parent.width - 8; height: 22; ativo: d.editando; nome: d.nome; caminho: d.caminho }
            Rectangle {
                visible: d.sel && d.atual
                anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 4
                width: ent.implicitWidth + 6; height: 11
                color: Tema.escuro
                Text { textFormat: Text.PlainText; id: ent; anchors.centerIn: parent; text: "ENTER"; font.family: Tema.fMono; font.pixelSize: 7; font.bold: true; color: Tema.destaque }
            }
        }
        AlvoSoltar { id: alvo; anchors.fill: tile; destino: d.ehPasta ? d.caminho : "" }
        Interacao {
            id: ia
            anchors.fill: tile
            enabled: !d.editando
            indice: d.idx; caminho: d.caminho; ehPasta: d.ehPasta; selecionado: d.sel
        }
    }

    AlvoSoltar { etiquetaNoTopo: true; anchors.fill: parent; destino: v.aba && !v.aba.ehLixeira && !v.aba.ehRecentes && !v.aba.modoBusca ? v.aba.caminho : "" }
    GridView {
        id: grade
        x: 12; y: 12
        width: parent.width - 24; height: parent.height - 12
        cellWidth: v.cw; cellHeight: v.ch
        clip: true
        visible: !v.agrupada
        model: v.agrupada ? null : (v.aba ? v.aba.modelo : null)
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        cacheBuffer: 600

        Laco {
            id: laco
            parent: grade.contentItem
            z: -1
            width: grade.width
            height: Math.max(grade.height, grade.contentHeight + 60)
            indicesNo: (r) => {
                let l = []
                for (let k = 0; k < grade.count; k++) {
                    const cx = (k % v.colunas) * v.cw, cy = Math.floor(k / v.colunas) * v.ch
                    if (cx < r.x + r.width && cx + v.cw - 12 > r.x && cy < r.y + r.height && cy + v.ch - 16 > r.y) l.push(k)
                }
                return l
            }
        }

        delegate: Tile {
            required property var model
            idx: model.index; nome: model.nome; caminho: model.caminho; codigo: model.codigo
            miniatura: model.miniatura; iconeUrl: model.iconeUrl; ehPasta: model.ehPasta
            oculto: model.oculto; sel: model.selecionado
            filhos: model.filhos ?? -1; limite: !!model.filhosLimite
        }
    }
    Flickable {
        id: agr
        visible: v.agrupada
        x: 12; y: 12
        width: parent.width - 24; height: parent.height - 12
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: v.secoes.length ? v.secoes[v.secoes.length - 1].y + v.cab + Math.ceil(v.secoes[v.secoes.length - 1].n / v.colunas) * v.ch + 20 : 0
        Laco {
            id: lacoAgr
            width: agr.width
            height: Math.max(agr.height, agr.contentHeight + 60)
            indicesNo: (r) => v.ordemAgr.filter(i => { const t = v.retDe(i); return t && t.x < r.x + r.width && t.x + v.cw - 12 > r.x && t.y < r.y + r.height && t.y + v.ch - 16 > r.y })
        }
        Repeater {
            model: v.secoes
            Item {
                id: bloco
                required property var modelData
                y: modelData.y
                width: agr.width; height: v.cab + Math.ceil(modelData.n / v.colunas) * v.ch
                Row {
                    y: 8; spacing: 10
                    Rotulo { text: bloco.modelData.rotulo; tamanho: 15; color: Tema.secundaria }
                    Codigo { anchors.verticalCenter: parent.verticalCenter; text: "// " + bloco.modelData.n; tamanho: 9 }
                }
                Rectangle { y: v.cab - 8; width: parent.width - 12; height: 1; color: Tema.alfa(Tema.secundaria, 0.5) }
                // Keep a fixed pool for the viewport, one partial row and two
                // buffer rows on either side. Only entering tiles change files.
                readonly property bool inRange: y <= agr.contentY + agr.height + 2 * v.ch
                                                && y + height >= agr.contentY - 2 * v.ch
                readonly property int capacity: Math.min(modelData.n, (Math.ceil(agr.height / v.ch) + 5) * v.colunas)
                readonly property int first: Math.min(modelData.n - capacity,
                    Math.max(0, Math.floor((agr.contentY - y - v.cab) / v.ch) - 2) * v.colunas)
                Repeater {
                    model: bloco.inRange ? bloco.capacity : 0
                    Tile {
                        required property int index
                        // Each slot always owns offsets congruent to its index.
                        readonly property int offset: index + Math.ceil((bloco.first - index) / bloco.capacity) * bloco.capacity
                        readonly property var it: { v.revisao; return v.aba ? v.aba.item(idx) : ({}) }
                        x: (offset % v.colunas) * v.cw; y: v.cab + Math.floor(offset / v.colunas) * v.ch
                        idx: bloco.modelData.indices[offset] ?? -1
                        nome: it.nome || ""; caminho: it.caminho || ""; codigo: it.codigo || ""
                        miniatura: it.miniatura || ""; iconeUrl: it.iconeUrl || ""; ehPasta: !!it.ehPasta; oculto: !!it.oculto
                        filhos: it.filhos ?? -1; limite: !!it.filhosLimite
                        sel: !!it.selecionado
                    }
                }
            }
        }
    }
    Rolagem {
        id: scroll
        x: 0; y: grade.y; width: v.width - 2; height: grade.height
        alvo: v.agrupada ? agr : grade; passo: v.ch; zoomEnabled: true
    }
}
