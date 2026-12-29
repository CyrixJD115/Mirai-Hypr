import QtQuick
import "../components"

// Right click the header to choose visible columns.
Item {
    id: v
    function detachModel() { lista.model = null }
    property var aba: arquivos.aba
    property real arrival: 1
    readonly property bool busca: !!aba && aba.modoBusca
    readonly property bool lixeira: !!aba && aba.ehLixeira
    readonly property var pc: Ds.janela.prefsLista
    readonly property bool estreito: width < 820
    readonly property bool vHex: pc.hex && !estreito
    readonly property bool vPerm: pc.permissions && !estreito
    readonly property bool vTipo: (pc.fileType || lixeira) && (!Tema.desktop || width > (busca ? 755 : 610))
    readonly property bool vTam: pc.size && (!Tema.desktop || width > (busca ? 420 : 280))
    readonly property bool vData: pc.modified && (!Tema.desktop || width > (busca ? 590 : 450))
    property real wCod: 78
    property real wTipo: busca ? 110 : 150
    property real wTam: 90
    property real wData: 128
    property real wPerm: 92
    readonly property real _resto: width - 24 - 20 - (vHex ? wCod : 0) - (vTipo ? wTipo : 0) - (vTam ? wTam : 0) - (vData ? wData : 0) - (vPerm ? wPerm : 0)
    readonly property real wPasta: busca && width > 330 ? Math.max(120, _resto * 0.42) : 0
    readonly property real wNome: Math.max(140, _resto - wPasta)
    readonly property real zm: Math.max(0.5, Math.min(3, (arquivos.zoom || 100) / 100))
    readonly property int alturaLinha: Math.round(22 * zm)
    function px(n) { return Math.round(n * Math.sqrt(zm)) }

    function moverFoco(dx, dy, shift) {
        if (!aba || lista.count === 0) return
        const novo = Math.max(0, Math.min(lista.count - 1, aba.atual + dy + dx))
        aba.selecionar(novo, shift ? "intervalo" : "unico")
        if (!shift) aba.atual = novo
        mostrar(novo)
    }
    function paginar(d) { moverFoco(0, d * Math.max(1, Math.floor(lista.height / alturaLinha) - 1), false) }
    function indiceAtual() { return aba ? aba.atual : -1 }
    function mostrar(i) { scroll.stop(); lista.positionViewAtIndex(i, ListView.Contain) }

    Item {
        id: cab
        width: parent.width; height: 26
        Rectangle { anchors.fill: parent; color: Tema.alfa(Tema.painel, 0.9) }
        Rectangle { y: parent.height - 1; width: parent.width; height: 1; color: Tema.alfa(Tema.destaque, 0.5) }
        Row {
            x: 12 + 20
            height: parent.height
            Coluna { largura: v.wNome; texto: Ds.t("col.nome"); chave: "nome"; redimensiona: false }
            Coluna { visible: v.busca; largura: v.wPasta; texto: Ds.t("col.pasta"); chave: ""; redimensiona: false }
            Coluna { visible: v.vTipo; largura: v.wTipo; texto: v.lixeira ? Ds.t("col.origem") : Ds.t("col.tipo"); chave: v.lixeira ? "" : "tipo"; onRedimensionado: (w) => v.wTipo = w }
            Coluna { visible: v.vTam; largura: v.wTam; texto: Ds.t("col.tamanho"); chave: "tamanho"; direita: true; onRedimensionado: (w) => v.wTam = w }
            Coluna { visible: v.vData; largura: v.wData; texto: Ds.t("col.modificado"); chave: "data"; direita: true; onRedimensionado: (w) => v.wData = w }
            Coluna { visible: v.vHex; largura: v.wCod; texto: "HEX"; chave: ""; onRedimensionado: (w) => v.wCod = w }
            Coluna { visible: v.vPerm; largura: v.wPerm; texto: v.lixeira ? Ds.t("col.apagadoEm") : Ds.t("col.permissoes"); chave: ""; onRedimensionado: (w) => v.wPerm = w }
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: (e) => {
                const item = (k, rot) => ({ texto: (v.pc[k] ? "✓  " : "     ") + rot, acao: () => v.pc[k] = !v.pc[k] })
                Ds.janela.abrirMenu([item("fileType", Ds.t("col.tipo")), item("size", Ds.t("col.tamanho")), item("modified", Ds.t("col.modificado")),
                                     item("hex", "HEX"), item("permissions", Ds.t("col.permissoes"))], mapToItem(null, e.x, e.y))
            }
        }
    }
    component Coluna: Item {
        id: c
        property real largura: 80
        property string texto: ""
        property string chave: ""
        property bool direita: false
        property bool redimensiona: true
        signal redimensionado(real w)
        width: largura; height: parent.height
        readonly property bool ativa: c.chave !== "" && v.aba && v.aba.ordem === c.chave
        Codigo {
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: c.direita ? parent.right : undefined; anchors.rightMargin: 10
            x: c.direita ? 0 : 4
            text: c.texto + (c.ativa ? (v.aba.decrescente ? " ▾" : " ▴") : "")
            tamanho: 10; font.bold: c.ativa
            color: c.ativa ? Tema.destaque : Tema.texto2
        }
        MouseArea {
            anchors.fill: parent; anchors.rightMargin: 6
            enabled: c.chave !== ""
            cursorShape: Qt.PointingHandCursor
            onClicked: { if (c.ativa) v.aba.decrescente = !v.aba.decrescente; else { v.aba.ordem = c.chave; v.aba.decrescente = false } }
        }
        Rectangle {
            visible: c.redimensiona
            anchors.right: parent.right; width: 1; height: parent.height - 8; y: 4
            color: Tema.alfa(Tema.linha, 0.9)
            MouseArea {
                anchors.fill: parent; anchors.margins: -4
                cursorShape: Qt.SplitHCursor
                property real x0: 0
                onPressed: (e) => x0 = e.x
                onPositionChanged: (e) => { if (pressed) c.redimensionado(Math.max(50, c.width + e.x - x0)) }
            }
        }
    }

    AreaVazia { anchors.fill: parent; anchors.topMargin: cab.height; laco: elastico }
    AlvoSoltar { etiquetaNoTopo: true; anchors.fill: parent; destino: v.aba && !v.aba.ehLixeira && !v.aba.ehRecentes && !v.aba.modoBusca ? v.aba.caminho : "" }
    ListView {
        id: lista
        x: 12; y: cab.height + 4
        width: parent.width - 24; height: parent.height - y
        clip: true
        model: v.aba ? v.aba.modelo : null
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        cacheBuffer: 400
        currentIndex: v.aba ? v.aba.atual : -1
        highlightFollowsCurrentItem: false
        section.property: v.aba && v.aba.agrupar && !v.busca ? "secao" : ""
        section.criteria: ViewSection.FullString
        section.delegate: Item {
            required property string section
            width: lista.width; height: 30
            Row {
                x: 8; y: 9; spacing: 10
                Rotulo { text: parent.parent.section; tamanho: 13; color: Tema.secundaria }
            }
            Rectangle { y: parent.height - 3; x: 8; width: parent.width - 16; height: 1; color: Tema.alfa(Tema.secundaria, 0.5) }
        }

        AreaVazia {
            parent: lista.contentItem
            z: -1
            laco: elastico
            y: lista.originY
            width: lista.width
            height: Math.max(lista.height, lista.contentHeight + 60)
        }

        delegate: Item {
            id: vaga
            required property int index
            required property var model
            width: lista.width; height: v.alturaLinha
            Linha { index: vaga.index; model: vaga.model }
        }
    }
    Movimento {
        id: mov
        aba: v.aba
        faixa: () => [Math.max(0, Math.floor(v.linhaEm(lista.contentY + 1)) - 2), Math.min(lista.count - 1, Math.ceil(v.linhaEm(lista.contentY + lista.height - 1)) + 2)]
        // Ask the row, since section headers push the others down.
        lugar: (k) => { const it = lista.itemAtIndex(k); return it && Qt.point(0, it.y - lista.contentY) }
        passo: (k, d) => Qt.point(0, d * v.alturaLinha)
        canto: () => Qt.point(0, lista.contentY)
        assentar: () => lista.forceLayout()
    }
    Item {
        parent: lista.contentItem
        z: 4
        Repeater {
            model: mov.fantasmas
            Linha {
                required property string chave
                required property real px
                required property real py
                y: py
                enabled: false
                fantasma: true
                parte: mov.resto(chave)
                model: mov.mortos[chave] ? mov.mortos[chave].row : ({})
            }
        }
    }
    component Linha: Item {
        id: d
        property int index: -1
        property var model: ({})
        property bool fantasma: false
        property real parte: mov.dado(model.caminho)
        readonly property point desvio: fantasma ? Qt.point(0, 0) : mov.desvio(model.caminho)
        width: lista.width; height: v.alturaLinha
        readonly property real progress: fantasma ? 1 : Tema.arrive(v.arrival, index)
        opacity: 0.16 + 0.84 * progress
        transform: Translate { x: (d.progress - 1) * 15; y: d.desvio.y }
        readonly property bool atual: !fantasma && v.aba && v.aba.atual === index && Ds.janela.focoNaArea
        readonly property bool editando: !fantasma && Ds.janela.renomeando === model.caminho
        readonly property bool sel: !fantasma && (!!model.selecionado || elastico.marcados.has(index))
        Rectangle {
            anchors.fill: parent
            color: d.sel ? Tema.selecao : (ia.containsMouse ? Tema.hover : (d.index % 2 ? Tema.alfa(Tema.alternado, 0.6) : "transparent"))
            Behavior on color { enabled: Tema.desktop; ColorAnimation { duration: Tema.rapido } }
            border.width: d.atual ? 1 : 0
            border.color: Tema.secundaria
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 3; height: d.sel ? parent.height : 0; color: Tema.destaque
            Behavior on height { NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutCubic } }
        }
        AlvoSoltar { id: alvoL; anchors.fill: parent; destino: d.model.ehPasta ? d.model.caminho : "" }
        Rectangle { anchors.fill: parent; color: "transparent"; border.color: Tema.destaque; visible: alvoL.sobre }
        Row {
            id: colunas
            x: 8; width: parent.width - x; height: parent.height
            layer.enabled: dig.camada
            layer.effect: dig.efeito
            Text { textFormat: Text.PlainText; width: 12; anchors.verticalCenter: parent.verticalCenter; text: d.model.ehPasta ? "▸" : ""; color: Tema.destaque; font.pixelSize: v.px(11) }
            Item {
                width: v.wNome; height: parent.height
                Icone {
                    id: ic
                    scale: Tema.full && ia.containsMouse ? 1.14 : 1
                    Behavior on scale { NumberAnimation { duration: Tema.rapido } }
                    width: v.px(16); height: width; anchors.verticalCenter: parent.verticalCenter
                    fonte: d.model.iconeUrl || ""
                    path: d.model.caminho || ""
                    folder: !!d.model.ehPasta
                    cor: d.model.ehPasta ? Tema.destaque : Tema.texto3
                    nitidez: d.model.oculto ? 0.5 : 1
                }
                Text {
                    id: rotulo
                    textFormat: Text.PlainText
                    visible: !d.editando
                    x: ic.width + 6; width: Math.max(0, parent.width - x - 6); anchors.verticalCenter: parent.verticalCenter
                    text: Ds.decifrar(d.model.nome || "", d.parte) + (d.model.ehLink ? "  →" : ""); elide: Text.ElideMiddle
                    font.family: Tema.fTexto; font.pixelSize: v.px(13)
                    color: d.model.oculto ? Tema.texto3 : (d.sel ? Tema.texto : (d.model.ehPasta ? Tema.texto : Tema.texto2))
                }
            }
            Text {
                textFormat: Text.PlainText
                visible: v.busca; width: v.wPasta; anchors.verticalCenter: parent.verticalCenter
                text: d.model.local || d.model.pastaPai || ""; elide: Text.ElideLeft
                font.family: Tema.fTexto; font.pixelSize: v.px(12); color: Tema.texto2
            }
            Text {
                textFormat: Text.PlainText
                visible: v.vTipo; width: v.wTipo - 8; anchors.verticalCenter: parent.verticalCenter
                text: v.lixeira ? (d.model.origem || "").replace(/^\/home\/[^/]+/, "~") : Ds.tipoDe({ ehPasta: d.model.ehPasta, grupo: d.model.grupo, nome: d.model.nome })
                elide: v.lixeira ? Text.ElideLeft : Text.ElideRight
                font.family: Tema.fTexto; font.pixelSize: v.px(12); color: Tema.texto2
            }
            Item { visible: v.vTipo; width: 8; height: 1 }
            Text {
                textFormat: Text.PlainText
                visible: v.vTam
                width: v.wTam - 10; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight
                text: d.model.ehPasta ? ((d.model.filhos ?? -1) < 0 ? "…" : (d.model.filhosLimite || d.model.filhos >= 999 ? "999+" : d.model.filhos) + " it.") : d.model.tamanhoTexto || ""
                font.family: Tema.fMono; font.pixelSize: v.px(11); color: Tema.texto2
            }
            Item { visible: v.vTam; width: 10; height: 1 }
            Text { textFormat: Text.PlainText; visible: v.vData; width: v.wData - 10; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: d.model.modificadoTexto || ""; font.family: Tema.fMono; font.pixelSize: v.px(11); color: Tema.texto2 }
            Item { visible: v.vData; width: 10; height: 1 }
            Text {
                textFormat: Text.PlainText
                visible: v.vHex; width: v.wCod; anchors.verticalCenter: parent.verticalCenter
                text: d.model.codigo || ""; font.family: Tema.fMono; font.pixelSize: v.px(11)
                color: d.sel ? Tema.texto2 : Tema.texto3
            }
            Text {
                textFormat: Text.PlainText
                visible: v.vPerm; width: v.wPerm; anchors.verticalCenter: parent.verticalCenter
                text: v.lixeira ? (d.model.apagadoEm || "") : (d.model.permissoes || "")
                elide: Text.ElideRight
                font.family: Tema.fMono; font.pixelSize: v.px(11); color: Tema.texto2
            }
        }
        Digital {
            id: dig
            anchors.fill: colunas
            deitado: true; leitura: false
            progresso: d.parte; tempo: mov.agora; nome: d.model.nome || ""
            apagar: d.fantasma || mov.some(d.model.caminho)
            celula: Math.max(3, Math.round(d.height / 6))
        }
        CampoRenomear { z: 6; x: 20 + ic.width + 1; width: Math.max(0, v.wNome - ic.width - 5); height: parent.height; ativo: d.editando; tamanho: v.px(13) }
        Interacao {
            id: ia
            anchors.fill: parent
            enabled: !d.editando
            indice: d.index; caminho: d.model.caminho || ""; ehPasta: !!d.model.ehPasta; selecionado: !!d.model.selecionado
            laco: elastico
            // Drag files by their icon or name, or a selected row anywhere.
            pega: (x, y) => !!d.model.selecionado || x < 20 + rotulo.x + rotulo.contentWidth + 6
        }
    }
    // The row at a visible height, or half a step off between two rows.
    // Rows are counted since section headers make ListView estimate heights.
    function linhaEm(y) {
        const i = lista.indexAt(30, y)
        if (i >= 0) return i
        const k = lista.indexAt(30, y + 31)
        return k >= 0 ? k - 0.5 : y < lista.originY + 1 ? -0.5 : lista.count - 0.5
    }
    Laco {
        id: elastico
        anchors.fill: parent
        alvo: lista
        rolagem: scroll
        property real linha0: 0
        onArmou: linha0 = v.linhaEm(yAtual)
        indicesNo: (r) => {
            const linha = v.linhaEm(yAtual), l = []
            for (let i = Math.ceil(Math.min(linha0, linha)); i <= Math.max(linha0, linha); i++) l.push(i)
            return l
        }
    }
    Rolagem {
        id: scroll
        x: 0; y: lista.y; width: v.width - 2; height: lista.height
        alvo: lista; passo: 5 * v.alturaLinha; zoomEnabled: true
    }
}
