import QtQuick
import "../components"

FocusScope {
    id: pv
    property var aba: null
    property string lado: "esquerdo"
    property bool ativo: true
    property bool dividido: false
    readonly property var visao: carregador.item
    readonly property bool focado: areaFoco.activeFocus
    function focar() { areaFoco.forceActiveFocus() }
    property int _rev: 0
    readonly property int nItens: (_rev, aba ? aba.modelo.rowCount() : 0)
    Connections { target: pv.aba; function onCarregou() { pv._rev++ } }

    Item {
        id: areaFoco
        anchors.fill: parent
        focus: true
        Keys.onPressed: (e) => { if (pv.ativo && pv.visao && Ds.janela.tecla(e)) e.accepted = true }
    }
    // Everything done here is done as root, so the whole pane says so.
    readonly property color tom: arquivos.admin ? Tema.alerta : dividido && !ativo ? Tema.secundaria : Tema.destaque
    property color moldura: tom
    Behavior on moldura { ColorAnimation { duration: Tema.padrao } }
    DenFrame {
        tone: pv.moldura
        focusLight: pv.ativo ? (pv.dividido ? 1 : 0.55) : 0
    }
    Chanfro {
        visible: !Tema.desktop
        anchors.fill: parent
        corte: Tema.chanfroG
        preenchimento: Tema.alfa(Tema.painel, 0.35)
        borda: Tema.alfa(arquivos.admin ? pv.moldura : pv.dividido && pv.ativo ? Tema.secundaria : Tema.destaque, areaFoco.activeFocus || (pv.dividido && pv.ativo) ? 0.65 : 0.3)
        espessura: pv.dividido && pv.ativo ? 2 : 1
    }
    Row {
        x: 16; y: 8
        width: Math.max(0, pv.width - 32 - (help.visible ? help.width + 10 : 0))
        height: 15
        clip: Tema.desktop
        spacing: 12
        Codigo { visible: pv.dividido; text: (pv.lado === "esquerdo" ? "◧ " : "◨ ") + Ds.t("div." + pv.lado); tamanho: 9; color: pv.ativo ? Tema.secundaria : Tema.texto3 }
        Codigo { text: arquivos.admin ? "ADMIN MODE // ROOT" : "MODEL LINE"; tamanho: 9; color: arquivos.admin ? pv.moldura : Tema.destaque }
        Codigo { text: pv.aba ? pv.aba.codigo.slice(2) + "A" : ""; tamanho: 9; color: Tema.destaque }
        Codigo { visible: pv.dividido && !!pv.aba; text: pv.aba ? pv.aba.titulo : ""; tamanho: 9; color: Tema.texto2 }
        Codigo { visible: !!pv.aba && pv.aba.filtro !== ""; text: "FILTER // " + (pv.aba ? pv.aba.filtro : ""); tamanho: 9; color: Tema.secundaria }
        Codigo { visible: !!pv.aba && pv.aba.modoBusca; text: Ds.t("busca.resultados", { q: pv.aba ? pv.aba.textoBusca : "", n: pv.aba ? pv.aba.modelo.rowCount() : 0 }) + " · " + Ds.t("busca.sair"); tamanho: 9; color: Tema.secundaria }
        Codigo { visible: arquivos.zoom !== 100; text: "ZOOM " + arquivos.zoom + "%"; tamanho: 9; color: Tema.texto3 }
    }
    Codigo {
        id: help
        anchors.right: parent.right; anchors.rightMargin: 16; y: 7
        visible: !!pv.aba && !pv.aba.modoBusca && pv.width > 760 && pv.ativo
        text: !pv.aba ? "" : pv.aba.qtdSelecionados > 0 && pv.aba.visao !== "pilhas" ? Ds.t("dicas.sel")
              : pv.aba.visao === "pilhas" ? Ds.t("atalhos.pilhas") : pv.aba.visao === "racks" ? Ds.t("dicas.racks") : Ds.t("dicas.lista")
        tamanho: 10; color: Tema.texto2
        elide: Tema.desktop ? Text.ElideRight : Text.ElideLeft
        width: Math.min(implicitWidth, pv.width * (Tema.desktop ? 0.70 : 0.55))
    }
    Rectangle { x: 16; y: 24; width: parent.width - 32; height: 1; color: Tema.alfa(arquivos.admin ? pv.moldura : Tema.destaque, 0.6) }

    Item {
        id: faixaLixo
        visible: !!pv.aba && pv.aba.ehLixeira
        x: 12; y: 30; width: parent.width - 24; height: visible ? 34 : 0
        Chanfro { anchors.fill: parent; corte: 6; preenchimento: Tema.alfa(Tema.alerta, 0.10); borda: Tema.alfa(Tema.alerta, 0.6) }
        Rotulo { x: 12; anchors.verticalCenter: parent.verticalCenter; text: Ds.t("lix.faixa", { n: pv.nItens }); tamanho: 13; color: Tema.alerta }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Botao { text: Ds.t("lix.restaurar"); tipo: "sutil"; tamanho: 11; habilitado: !!pv.aba && pv.aba.qtdSelecionados > 0; onClicado: arquivos.restaurar(pv.aba.selecionados) }
            Botao { text: Ds.t("lix.esvaziar"); tipo: "primario"; cor: Tema.alerta; tamanho: 11; habilitado: pv.nItens > 0; onClicado: Ds.janela.esvaziar() }
        }
    }

    Item {
        id: palco
        x: 4; y: 28 + (faixaLixo.visible ? faixaLixo.height + 6 : 0)
        width: parent.width - 8; height: parent.height - y - 4
        clip: true
        opacity: 0.25 + 0.75 * pv.arrival
        scale: Tema.reveal === "unfold" && pv.switching ? 0.965 + 0.035 * pv.arrival : 1
        transform: Translate {
            x: !Tema.full || Tema.reveal === "scan" || Tema.reveal === "fade" ? 0 : pv._sentido * 25 * (1 - pv.arrival)
            y: Tema.reveal === "scan" ? -22 * (1 - pv.arrival) : 0
        }
        Loader {
            id: carregador
            anchors.fill: parent
            readonly property Component requestedView: !pv.aba ? null
                : pv.aba.visao === "lista" ? cLista : pv.aba.visao === "grade" ? cGrade : pv.aba.visao === "racks" ? cRacks : cPilhas
            onRequestedViewChanged: {
                // Cancel pending offscreen delegates before Loader drops their
                // creation context. The tab and its selection stay alive.
                const replace = !!item && !!requestedView
                if (item) item.detachModel()
                sourceComponent = requestedView
                if (replace) pv.animate(true)
            }
        }
        Component { id: cPilhas; VisaoPilhas { aba: pv.aba } }
        Component { id: cLista; VisaoLista { aba: pv.aba; arrival: pv.cascade } }
        Component { id: cRacks; VisaoRacks { aba: pv.aba; arrival: pv.cascade } }
        Component { id: cGrade; VisaoGrade { aba: pv.aba; arrival: pv.cascade } }

        Column {
            anchors.centerIn: parent
            spacing: 10
            visible: !!pv.aba && !pv.aba.carregando && pv.aba.modelo.rowCount() === 0 && !(pv.visao && pv.visao.leque) && pv.aba.grupos.length === 0
            CelulaLosango { width: 90; height: 90; anchors.horizontalCenter: parent.horizontalCenter; cor: pv.aba && pv.aba.erro ? Tema.alerta : Tema.destaque }
            Rotulo {
                anchors.horizontalCenter: parent.horizontalCenter; tamanho: 18
                color: pv.aba && pv.aba.erro ? Tema.alerta : Tema.texto2
                text: pv.aba && pv.aba.erro ? Ds.t("erro.leitura") : pv.aba && pv.aba.filtro ? Ds.t("vazio.filtro", { f: pv.aba.filtro }) : Ds.t("vazio.pasta")
            }
            Text { textFormat: Text.PlainText; visible: !!pv.aba && !!pv.aba.erro; anchors.horizontalCenter: parent.horizontalCenter; text: pv.aba ? pv.aba.erro : ""; font.family: Tema.fTexto; font.pixelSize: 13; color: Tema.texto2 }
            Botao {
                visible: !!pv.aba && pv.aba.negado && !arquivos.admin
                anchors.horizontalCenter: parent.horizontalCenter
                text: Ds.t("admin.abrir"); cor: Tema.alerta; tamanho: 12
                onClicado: arquivos.setAdmin(true)
            }
            Text { textFormat: Text.PlainText; visible: !!pv.aba && !pv.aba.erro && !pv.aba.filtro && !pv.aba.ehLixeira && !pv.aba.ehRecentes; anchors.horizontalCenter: parent.horizontalCenter; text: Ds.t("vazio.acoes"); font.family: Tema.fTexto; font.pixelSize: 13; color: Tema.texto2 }
        }
    }
    QuadradosMontagem { visible: !Tema.desktop; progresso: pv.arrival; n: 7 }
    // Trace the active pane once on each view change. This is clipped to the
    // header and stays independent of scrolling and the file model.
    Item {
        visible: Tema.hologram && Tema.full && wave.running && Tema.reveal !== "fade"
        x: 16; y: 21; width: parent.width - 32; height: 7; clip: true
        Rectangle {
            y: 2; height: 3; width: parent.width * 0.3
            x: (parent.width + width) * pv.progress - width
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.8; color: Tema.secundaria }
                GradientStop { position: 0.94; color: Tema.texto }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }

    Item {
        anchors.fill: parent
        z: 100
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.BackButton | Qt.ForwardButton
            onClicked: e => {
                if (!pv.aba || Ds.janela.modalAberto || Ds.janela.renomeando) return
                if (pv.dividido) arquivos.ladoAtivo = pv.lado
                if (e.button === Qt.BackButton) pv.aba.voltar()
                else pv.aba.avancar()
                pv.focar()
            }
        }
        PointHandler {
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onActiveChanged: if (active && pv.dividido && !pv.ativo) arquivos.ladoAtivo = pv.lado
        }
    }

    property int _sentido: 1
    property real progress: 1
    property bool switching: false
    property bool navigating: false
    readonly property real arrival: Tema.reduzir ? 1 : 1 - Math.pow(1 - progress, 3)
    readonly property real cascade: Tema.full && Tema.reveal !== "fade" ? progress : 1

    // Keep view creation synchronous for shortcuts and drag/drop. Drive all
    // visible rows from a single timeline rather than one timer per file.
    function animate(view) {
        wave.stop()
        switching = view
        if (!aba || Tema.reduzir) { progress = 1; return }
        wave.start()
    }
    NumberAnimation {
        id: wave
        target: pv; property: "progress"; from: 0; to: 1
        duration: pv.switching ? Tema.panelTime : Tema.padrao
    }
    onAbaChanged: { navigating = false; animate(false) }
    Connections {
        target: pv.aba
        function onNavegou(direcao) {
            pv._sentido = (direcao === "voltar" || direcao === "subir") ? -1 : 1
            Ds.janela.fecharNome()
            pv.navigating = true
            if (Tema.full) Ds.janela.passarVarredura()
        }
        function onCarregou() {
            // File watcher refreshes should not move a list under the cursor.
            if (!pv.navigating) return
            pv.navigating = false
            pv.animate(false)
        }
    }
}
