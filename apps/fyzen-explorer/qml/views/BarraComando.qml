import QtQuick
import QtQuick.Shapes
import "../components"

// Parent breadcrumbs navigate. The current folder and Ctrl+L edit the full path.
Item {
    id: b
    height: 40
    property var aba: arquivos.aba
    property bool editando: false
    property bool modoFiltro: false
    readonly property bool filtrosAbertos: filtros.aberto
    readonly property bool buscaFocada: busca.activeFocus
    readonly property bool buscaAberta: opcoes.classic || busca.focus || filtros.aberto || (!!aba && (aba.modoBusca || aba.filtro !== ""))
    function editarCaminho() {
        if (!aba) return
        fecharFiltros()
        editando = true
        campo.text = aba.caminho
        campo.forceActiveFocus()
        campo.selectAll()
        sug.lista = []
    }
    function focarBusca() { modoFiltro = false; busca.forceActiveFocus(); busca.selectAll() }
    function focarFiltro() { modoFiltro = true; busca.forceActiveFocus(); busca.selectAll() }
    function fecharFiltros() { filtros.aberto = false }
    function fecharBusca() {
        fecharFiltros()
        if (aba && aba.modoBusca) aba.sairBusca()
        else if (aba) aba.filtro = ""
        busca.clear()
        Ds.janela.focarArea()
    }
    function mudouPasta() {
        fecharFiltros()
        modoFiltro = false
        if (Ds.janela && (editando || busca.focus)) Ds.janela.focarArea()
    }
    onAbaChanged: mudouPasta()
    Connections { target: b.aba; function onCaminhoMudou() { b.mudouPasta() } }

    function dicaAtalho(key) {
        return [Ds.t("at." + key), arquivos.atalhos[key]].filter(Boolean).join(" · ")
    }

    // Stroke the small toolbar symbols in the current palette, independent of
    // the available icon theme and text font.
    component NavIcon: Shape {
        id: symbol
        required property string name
        property color ink: Tema.texto
        width: 16; height: 16
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: symbol.ink
            strokeWidth: symbol.name === "more" ? 3 : 1.5
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                path: {
                    switch (symbol.name) {
                    case "search": return "M11.5 6.5a5 5 0 1 1-10 0a5 5 0 1 1 10 0Z M10.2 10.2L14.5 14.5"
                    case "close": return "M3.5 3.5L12.5 12.5 M3.5 12.5L12.5 3.5"
                    case "filter": return "M2 3H14L9.5 8.5V12L6.5 14V8.5Z"
                    case "pilhas": return "M1.5 5L8 1.5L14.5 5L8 8.5Z M1.5 8L8 11.5L14.5 8 M1.5 11L8 14.5L14.5 11"
                    case "lista": return "M2 3H3 M6 3H14 M2 8H3 M6 8H14 M2 13H3 M6 13H14"
                    case "grade": return "M2 2H6V6H2Z M10 2H14V6H10Z M2 10H6V14H2Z M10 10H14V14H10Z"
                    case "racks": return "M3 1.5H13V14.5H3Z M3 5.8H13 M3 10.1H13 M5.5 3.7H8.5 M5.5 8H8.5 M5.5 12.3H8.5 M10.9 3.7V3.8 M10.9 8V8.1 M10.9 12.3V12.4"
                    case "group": return "M6 1.5H10V5.5H6Z M8 5.5V8 M3.5 10.5V8H12.5V10.5 M1.5 10.5H5.5V14.5H1.5Z M10.5 10.5H14.5V14.5H10.5Z"
                    case "more": return "M8 3v0.1 M8 8v0.1 M8 13v0.1"
                    default: return ""
                    }
                }
            }
        }
    }

    component BotaoNav: Item {
        id: bn
        property string glifo: ""
        property string icon: ""
        property bool embedded: false
        property bool dropdown: false
        property bool habilitado: true
        property bool ativo: false
        property string dica: ""
        signal clicado()
        signal direito(point p)
        function openMenu(rows) {
            b.fecharFiltros()
            Ds.janela.abrirMenu(rows, mapToItem(null, 0, height + 4))
        }
        width: dropdown ? 40 : 28; height: 26
        opacity: habilitado ? 1 : 0.35
        scale: Tema.full && mb.pressed ? 0.88 : Tema.full && mb.containsMouse && habilitado ? 1.08 : 1
        Behavior on scale { NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Tema.rapido } }
        Chanfro {
            anchors.fill: parent; anchors.margins: bn.embedded ? 2 : 0; corte: 5
            visible: !bn.embedded || mb.containsMouse || bn.ativo
            preenchimento: bn.ativo ? Tema.selecao : mb.containsMouse && bn.habilitado ? Tema.hover : Tema.alfa(Tema.painel, 0.7)
            borda: bn.ativo || mb.containsMouse ? Tema.destaque : Tema.linhaMarca
        }
        Row {
            anchors.centerIn: parent; spacing: 4
            NavIcon { visible: bn.icon !== ""; name: bn.icon; ink: bn.ativo ? Tema.destaque : Tema.texto }
            Text {
                visible: bn.dropdown || !!bn.glifo
                anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText
                text: bn.dropdown ? "▾" : bn.glifo; font.pixelSize: 13; color: bn.ativo ? Tema.destaque : Tema.texto
            }
        }
        Accessible.role: Accessible.Button
        Accessible.name: bn.dica
        Accessible.onPressAction: if (bn.habilitado) bn.clicado()
        HoverHandler { id: hvB }
        DicaTexto {
            texto: bn.dica; sobre: hvB.hovered
            anchors.horizontalCenterOffset: {
                if (!visible) return 0
                const mid = bn.mapToItem(b, bn.width / 2, 0).x
                const margin = width / 2 + 12
                return Math.max(margin - mid, Math.min(0, b.width - margin - mid))
            }
        }
        MouseArea {
            id: mb; anchors.fill: parent; hoverEnabled: true; enabled: bn.habilitado; cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (e) => { if (e.button === Qt.RightButton) bn.direito(mapToItem(null, e.x, e.y + 8)); else bn.clicado() }
            onPressAndHold: (e) => bn.direito(mapToItem(null, e.x, e.y + 8))
        }
    }

    Row {
        id: nav
        x: 12; anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        BotaoNav { glifo: "◂"; dica: Ds.t("dica.voltar", { a: ((arquivos.atalhos || {}).voltar || "") }); habilitado: !!b.aba && b.aba.podeVoltar; onClicado: b.aba.voltar(); onDireito: (p) => Ds.janela.menuHistorico(-1, p) }
        BotaoNav { glifo: "▸"; dica: Ds.t("dica.avancar", { a: ((arquivos.atalhos || {}).avancar || "") }); habilitado: !!b.aba && b.aba.podeAvancar; onClicado: b.aba.avancar(); onDireito: (p) => Ds.janela.menuHistorico(1, p) }
        BotaoNav { glifo: "▴"; dica: Ds.t("dica.subir", { a: ((arquivos.atalhos || {}).subir || "") }); habilitado: !!b.aba; onClicado: b.aba.subir() }
    }

    Item {
        id: migalha
        objectName: "locationBar"
        anchors.left: nav.right; anchors.leftMargin: 10
        anchors.right: buscaCaixa.left; anchors.rightMargin: 10
        height: 26; anchors.verticalCenter: parent.verticalCenter
        Chanfro { anchors.fill: parent; corte: 5; preenchimento: Tema.alfa(Tema.entrada, 0.9); borda: b.editando ? Tema.secundaria : Tema.alfa(Tema.destaque, 0.3) }
        MouseArea { anchors.fill: parent; visible: !b.editando; cursorShape: Qt.IBeamCursor; onClicked: b.editarCaminho() }
        BotaoNav {
            id: parents
            objectName: "parentFolders"
            x: 4; embedded: true; glifo: "…"; dica: "Parent folders"
            visible: !b.editando && linha.implicitWidth - prefix.width > migalha.width - 16
            onClicado: openMenu(b.aba.migalhas.slice(0, -1).reverse().map(folder => ({
                texto: folder.nome, acao: () => b.aba.irPara(folder.caminho)
            })))
        }
        Item {
            visible: !b.editando
            x: parents.visible ? parents.x + parents.width : 8
            width: parent.width - x - 8; height: parent.height
            clip: true
            Row {
                id: linha
                // Start at a whole breadcrumb, dropping the decorative prefix first.
                x: {
                    const overflow = implicitWidth - parent.width
                    if (overflow <= 0) return 0
                    for (let i = 0; i < segments.count; ++i) {
                        const segment = segments.itemAt(i)
                        if (segment && segment.x >= overflow) return -segment.x
                    }
                    return -overflow
                }
                height: parent.height
                Text { id: prefix; textFormat: Text.PlainText; anchors.verticalCenter: parent.verticalCenter; text: "/FYZEN:"; font.family: Tema.fMono; font.pixelSize: 11; color: Tema.texto3 }
                Repeater {
                    id: segments
                    model: b.aba ? b.aba.migalhas : []
                    Row {
                        id: seg
                        required property int index
                        required property var modelData
                        readonly property bool ultimo: index === (b.aba ? b.aba.migalhas.length - 1 : 0)
                        height: linha.height
                        Text { textFormat: Text.PlainText; visible: seg.index > 0; anchors.verticalCenter: parent.verticalCenter; text: "/"; font.family: Tema.fMono; font.pixelSize: 11; color: Tema.texto3 }
                        Item {
                            width: rs.implicitWidth + 6; height: parent.height
                            Rectangle { anchors.fill: parent; anchors.topMargin: 4; anchors.bottomMargin: 4; color: ms.containsMouse ? Tema.hover : "transparent" }
                            Row {
                                id: rs
                                x: 3; anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Text {
                                    id: nm
                                    textFormat: Text.PlainText; text: seg.modelData.nome
                                    width: Math.min(implicitWidth, Math.max(1, migalha.width - 90))
                                    elide: Text.ElideMiddle
                                    font.family: Tema.fTexto; font.pixelSize: 13; color: seg.ultimo ? Tema.destaque : Tema.texto
                                }
                                Text { textFormat: Text.PlainText; visible: seg.ultimo; text: " 0x" + seg.modelData.codigo; font.family: Tema.fMono; font.pixelSize: 9; color: Tema.texto3; anchors.baseline: nm.baseline }
                            }
                            MouseArea {
                                id: ms
                                anchors.fill: parent; hoverEnabled: true
                                cursorShape: seg.ultimo ? Qt.IBeamCursor : Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                onClicked: e => {
                                    const path = seg.modelData.caminho
                                    if (e.button === Qt.MiddleButton) arquivos.novaAba(path)
                                    else if (e.button === Qt.RightButton) Ds.janela.abrirMenu([
                                        { texto: "Open in new tab", acao: () => arquivos.novaAba(path) },
                                        { texto: "Open in new window", acao: () => arquivos.novaJanela(path) },
                                        ...Ds.janela.terminalItems(path),
                                        { texto: "Copy folder path", acao: () => arquivos.copiarCaminhos([path]) }
                                    ], mapToItem(null, e.x, e.y))
                                    else if (seg.ultimo) b.editarCaminho()
                                    else b.aba.irPara(path)
                                }
                            }
                            AlvoSoltar { anchors.fill: parent; destino: seg.ultimo ? "" : seg.modelData.caminho }
                        }
                    }
                }
            }
        }
        TextInput {
            id: campo
            visible: b.editando
            Accessible.name: Ds.t("at.caminho")
            selectByMouse: true
            x: 8; width: parent.width - 16; height: parent.height
            verticalAlignment: TextInput.AlignVCenter
            font.family: Tema.fTexto; font.pixelSize: 13
            color: Tema.texto
            selectionColor: Tema.alfa(Tema.destaque, 0.5)
            clip: true
            onAccepted: {
                if (sug.sel >= 0 && sug.lista[sug.sel]) text = sug.lista[sug.sel].texto
                const e = b.aba.irPara(text)
                if (e) Ds.janela.avisar("erro", e)
                else { b.editando = false; Ds.janela.focarArea() }
            }
            onTextEdited: sug.atualizar()
            Keys.onTabPressed: (e) => {
                e.accepted = true
                const p = arquivos.prefixoComum ? arquivos.prefixoComum(text) : ""
                if (p && p.length > text.length) text = p
                else if (sug.lista.length === 1) text = sug.lista[0].texto
                else if (sug.sel >= 0) text = sug.lista[sug.sel].texto
                cursorPosition = text.length
                sug.atualizar()
            }
            Keys.onDownPressed: (e) => { if (sug.lista.length) { sug.sel = (sug.sel + 1) % sug.lista.length; e.accepted = true } }
            Keys.onUpPressed: (e) => { if (sug.lista.length) { sug.sel = sug.sel <= 0 ? sug.lista.length - 1 : sug.sel - 1; e.accepted = true } }
            Keys.onEscapePressed: { if (sug.lista.length) sug.lista = []; else { b.editando = false; Ds.janela.focarArea() } }
            onActiveFocusChanged: if (!activeFocus) { b.editando = false; sug.lista = [] }
        }
        Item {
            id: sug
            property var lista: []
            property int sel: -1
            function atualizar() { lista = arquivos.completarCaminho ? (arquivos.completarCaminho(campo.text) || []) : []; sel = -1 }
            visible: b.editando && lista.length > 0
            y: parent.height + 3; width: Math.min(parent.width, 520); height: colS.implicitHeight + 8
            z: 80
            Chanfro { anchors.fill: parent; corte: 6; preenchimento: Tema.elevado; borda: Tema.secundaria }
            Column {
                id: colS
                x: 4; y: 4; width: parent.width - 8
                Repeater {
                    model: sug.lista
                    Item {
                        required property var modelData
                        required property int index
                        width: colS.width; height: 26
                        Rectangle { anchors.fill: parent; color: sug.sel === index ? Tema.selecao : maS.containsMouse ? Tema.hover : "transparent" }
                        Icone { x: 6; width: 16; height: 16; anchors.verticalCenter: parent.verticalCenter; fonte: "image://icone/folder"; cor: Tema.destaque; colorir: 0.9 }
                        Text { textFormat: Text.PlainText; x: 28; width: parent.width - 34; anchors.verticalCenter: parent.verticalCenter; text: modelData.texto; elide: Text.ElideLeft; font.family: Tema.fTexto; font.pixelSize: 13; color: Tema.texto }
                        MouseArea {
                            id: maS; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onPressed: (e) => e.accepted = true
                            onClicked: { const c = modelData.caminho; b.editando = false; sug.lista = []; b.aba.irPara(c); Ds.janela.focarArea() }
                        }
                    }
                }
            }
        }
    }

    Item {
        id: buscaCaixa
        anchors.right: paineis.left; anchors.rightMargin: opcoes.classic ? 10 : 6
        anchors.verticalCenter: parent.verticalCenter
        height: 26
        // Animate the toggle, while resizing the window always takes effect immediately.
        property real expansion: b.buscaAberta ? 1 : 0
        Behavior on expansion { NumberAnimation { duration: Tema.padrao; easing.type: Easing.OutCubic } }
        readonly property int expandedWidth: opcoes.classic ? 260 : Math.min(360, Math.round(b.width * 0.28))
        width: toggle.width + Math.round(expansion * (expandedWidth - toggle.width))
        Chanfro {
            visible: buscaCaixa.expansion > 0
            anchors.fill: parent; corte: 5; preenchimento: Tema.alfa(Tema.entrada, 0.9)
            borda: busca.activeFocus ? Tema.secundaria : b.aba && b.aba.modoBusca ? Tema.destaque : Tema.alfa(Tema.destaque, 0.3)
        }
        Item {
            visible: b.buscaAberta
            anchors.left: parent.left; anchors.right: toggle.left
            height: parent.height; clip: buscaCaixa.expansion < 1
            NavIcon { x: 7; anchors.verticalCenter: parent.verticalCenter; name: "search"; ink: Tema.texto2 }
            TextInput {
                id: busca
                objectName: "searchField"
                Accessible.name: Ds.t(b.modoFiltro ? "at.filtro" : "at.busca")
                x: 30; width: Math.max(0, filterButton.x - x - 4); height: parent.height
                verticalAlignment: TextInput.AlignVCenter
                font.family: Tema.fTexto; font.pixelSize: 13
                color: Tema.texto; selectionColor: Tema.alfa(Tema.destaque, 0.5)
                clip: true; selectByMouse: true
                text: b.aba ? (b.aba.modoBusca ? b.aba.textoBusca : b.aba.filtro) : ""
                onTextEdited: if (b.aba && !b.aba.modoBusca) b.aba.filtro = text
                onAccepted: {
                    if (b.modoFiltro) Ds.janela.focarArea()
                    else filtros.buscar()
                }
                Keys.onEscapePressed: b.fecharBusca()
                Text {
                    visible: !busca.text && !busca.preeditText
                    x: 2; anchors.verticalCenter: parent.verticalCenter
                    text: Ds.t(b.modoFiltro ? "at.filtro" : "at.busca") + "…"
                    font: busca.font; color: Tema.texto3
                }
            }
            BotaoNav {
                id: filterButton
                objectName: "searchFilters"
                anchors.right: parent.right
                embedded: true; icon: "filter"; ativo: filtros.temFiltro || filtros.aberto
                dica: Ds.t("filtro.dica")
                onClicado: filtros.aberto = !filtros.aberto
            }
        }
        BotaoNav {
            id: toggle
            objectName: "toggleSearch"
            visible: !opcoes.classic
            width: visible ? 28 : 0
            anchors.right: parent.right
            embedded: b.buscaAberta
            icon: b.buscaAberta ? "close" : "search"
            dica: b.buscaAberta ? "Close search · Esc" : b.dicaAtalho("busca")
            onClicado: b.buscaAberta ? b.fecharBusca() : b.focarBusca()
        }
    }
    PainelFiltros {
        id: filtros
        x: buscaCaixa.x + buscaCaixa.width - width; y: buscaCaixa.y + buscaCaixa.height + 4
        aba: b.aba
        texto: busca.text
        onBuscou: Ds.janela.focarArea()
    }

    readonly property var views: ["pilhas", "lista", "grade", "racks"]
    Loader {
        id: paineis
        anchors.right: parent.right; anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        sourceComponent: opcoes.classic ? classicButtons : compactButtons
    }
    Component {
        id: compactButtons
        Row {
            spacing: 4
            BotaoNav {
                objectName: "viewMenu"
                dropdown: true
                icon: b.aba ? b.aba.visao : "pilhas"
                dica: "Change view · " + Ds.t("visao." + icon)
                onClicado: openMenu(b.views.map(mode => ({
                    texto: Ds.t("visao." + mode) + (mode === b.aba.visao ? "  ✓" : ""),
                    atalho: Ds.janela.at("visao" + mode[0].toUpperCase() + mode.slice(1)),
                    acao: () => b.aba.visao = mode
                })))
            }
            BotaoNav {
                objectName: "groupTypes"
                visible: !!b.aba && b.aba.visao === "pilhas"
                icon: "group"; ativo: !!Ds.janela && Ds.janela.agruparTiposDe(b.aba)
                Accessible.checkable: true
                Accessible.checked: ativo
                dica: b.dicaAtalho("agruparTipos")
                onClicado: Ds.janela.alternarAgruparTipos()
            }
            BotaoNav {
                objectName: "moreMenu"
                icon: "more"; dica: "More options"
                onClicado: {
                    const w = Ds.janela
                    openMenu([
                        { texto: Ds.t("at.dividir") + (w.dividido ? "  ✓" : ""), atalho: w.at("dividir"),
                          acao: () => arquivos.alternarDivisao() },
                        { texto: Ds.t("menu.agrupar") + (b.aba.agrupar ? "  ✓" : ""),
                          acao: () => b.aba.agrupar = !b.aba.agrupar },
                        { sep: true },
                        { texto: Ds.t("at.locais") + (w.locaisVisiveis ? "  ✓" : ""), atalho: w.at("locais"),
                          acao: () => w.locaisVisiveis = !w.locaisVisiveis },
                        { texto: "Details panel" + (w.logVisivel ? "  ✓" : ""), atalho: w.at("painelLog"),
                          acao: () => w.logVisivel = !w.logVisivel }
                    ])
                }
            }
        }
    }

    // The optional --cyberkde layout keeps its original segmented controls.
    Component {
        id: classicButtons
        Row {
            spacing: 10
            Row {
                Repeater {
                    model: b.views
                    Item {
                        id: vb
                        required property string modelData
                        required property int index
                        readonly property bool ativa: b.aba && b.aba.visao === modelData
                        width: tv.implicitWidth + 20; height: 26
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: tv.text
                        Accessible.checked: ativa
                        Accessible.onPressAction: b.aba.visao = modelData
                        Chanfro {
                            anchors.fill: parent; corte: vb.index === 0 ? 5 : 0
                            preenchimento: vb.ativa ? Tema.destaque : mv.containsMouse ? Tema.hover : Tema.alfa(Tema.painel, 0.7)
                            borda: Tema.alfa(Tema.destaque, vb.ativa ? 1 : 0.4)
                            Behavior on preenchimento { ColorAnimation { duration: Tema.rapido } }
                        }
                        Text { textFormat: Text.PlainText; id: tv; anchors.centerIn: parent; text: Ds.t("visao." + vb.modelData); font.family: Tema.fRotulo; font.pixelSize: 12; font.weight: Font.Bold; font.letterSpacing: 1; color: vb.ativa ? Tema.escuro : Tema.texto }
                        MouseArea { id: mv; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.aba.visao = vb.modelData }
                    }
                }
            }
            Item {
                id: agrupT
                readonly property bool ligado: !!Ds.janela && Ds.janela.agruparTiposDe(b.aba)
                visible: !!b.aba && b.aba.visao === "pilhas"
                width: ta.implicitWidth + 30; height: 26
                Chanfro { anchors.fill: parent; corte: 5; preenchimento: agrupT.ligado ? Tema.secundaria : (mt.containsMouse ? Tema.hover : Tema.alfa(Tema.painel, 0.7)); borda: Tema.alfa(Tema.secundaria, agrupT.ligado || mt.containsMouse ? 1 : 0.45) }
                Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; rotation: 45; color: agrupT.ligado ? Tema.escuro : "transparent"; border.color: agrupT.ligado ? Tema.escuro : Tema.secundaria }
                Text { textFormat: Text.PlainText; id: ta; x: 22; anchors.verticalCenter: parent.verticalCenter; text: Ds.t("pilhas.agruparTipos"); font.family: Tema.fRotulo; font.pixelSize: 12; font.weight: Font.Bold; font.letterSpacing: 1; color: agrupT.ligado ? Tema.escuro : Tema.texto }
                MouseArea { id: mt; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Ds.janela.alternarAgruparTipos() }
            }
            Row {
                spacing: 4
                BotaoNav { glifo: "◫"; ativo: !!arquivos.dividido; dica: b.dicaAtalho("dividir"); onClicado: arquivos.alternarDivisao() }
                BotaoNav { glifo: "§"; ativo: !!b.aba && b.aba.agrupar; dica: Ds.t("menu.agrupar"); onClicado: b.aba.agrupar = !b.aba.agrupar }
                BotaoNav { glifo: "▤"; ativo: !!Ds.janela && Ds.janela.locaisVisiveis; dica: b.dicaAtalho("locais"); onClicado: Ds.janela.locaisVisiveis = !Ds.janela.locaisVisiveis }
                BotaoNav { glifo: "≡"; ativo: !!Ds.janela && Ds.janela.logVisivel; dica: b.dicaAtalho("painelLog"); onClicado: Ds.janela.logVisivel = !Ds.janela.logVisivel }
            }
        }
    }
}
