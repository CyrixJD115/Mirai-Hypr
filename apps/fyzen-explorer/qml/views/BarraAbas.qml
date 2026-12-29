import QtQuick
import "../components"

// Middle click closes a tab. A drop targets the folder of the tab under the pointer.

Item {
    id: b
    height: 30
    property int arrastandoDe: -1
    property real desloc: 0
    property int alvo: -1
    readonly property int overflow: Math.max(0, Math.ceil(fila.implicitWidth + 24 - width))
    property real scrollOffset: 0
    property bool preciseScroll: false
    clip: overflow > 0
    function scrollTo(offset, precise) {
        preciseScroll = !!precise
        scrollOffset = Math.max(0, Math.min(overflow, offset))
    }
    function revealCurrent() {
        const item = rep.itemAt(arquivos.abaAtual)
        if (!item) return
        const right = item.x + item.width + (item.index === rep.count - 1 ? 30 : 0)
        scrollTo(Math.min(item.x, Math.max(scrollOffset, right + 24 - width)))
    }
    onOverflowChanged: Qt.callLater(revealCurrent)
    Connections {
        target: arquivos
        function onAbasMudou() { Qt.callLater(b.revealCurrent) }
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        enabled: b.overflow > 0
        onWheel: (e) => {
            const precise = Ds.usePixelDelta(e)
            const delta = precise ? e.pixelDelta : e.angleDelta
            const distance = Math.abs(delta.x) > Math.abs(delta.y) ? delta.x : delta.y
            const speed = Math.max(0.5, Math.min(3, Number(arquivos.profile.scrollSpeed) || 1))
            b.scrollTo(b.scrollOffset - distance * speed, precise)
        }
    }
    function tabMenu(i, point) {
        const tab = arquivos.abas[i]
        const state = arquivos.tabState(i)
        const path = state.right && state.side === "direito" ? state.right.path : state.left.path
        Ds.janela.abrirMenu([
            { texto: "Duplicate tab", acao: () => arquivos.restoreTab(state) },
            { texto: "Open in new window", acao: () => arquivos.novaJanela(path) },
            { texto: "Copy folder path", acao: () => arquivos.copiarCaminhos([path]) },
            { sep: true },
            { texto: "Reopen closed tab", atalho: arquivos.atalhos.reopenTab,
              desabilitado: !arquivos.closedTabs.length, acao: arquivos.reopenTab },
            { texto: "Close tab", atalho: arquivos.atalhos.fecharAba,
              desabilitado: arquivos.abas.length === 1, acao: () => arquivos.fecharAba(arquivos.abas.indexOf(tab)) }
        ], point)
    }
    function alvoEm(xRow) {
        let k = 0
        for (let i = 0; i < rep.count; i++) { const t = rep.itemAt(i); if (t && xRow > t.x + t.width / 2) k = i + 1 }
        return k
    }
    Row {
        id: fila
        x: 12 - b.scrollOffset; height: parent.height
        Behavior on x { enabled: !b.preciseScroll; NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutCubic } }
        spacing: 4
        Repeater {
            id: rep
            model: arquivos.abas
            Item {
                id: a
                required property int index
                required property var modelData
                readonly property bool ativa: arquivos.abaAtual === index
                width: Math.max(Tema.desktop ? 90 : 46, Math.min(220, tit.implicitWidth + 58, (b.width - 62) / Math.max(1, rep.count) - 4)); height: 26
                Behavior on width { enabled: Tema.desktop && b.arrastandoDe < 0; NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutCubic } }
                anchors.bottom: parent.bottom
                z: b.arrastandoDe === index ? 5 : 0
                opacity: b.arrastandoDe === index ? 0.85 : 1
                transform: Translate { x: b.arrastandoDe === a.index ? b.desloc : 0 }
                scale: Tema.full && ma.pressed && !ma.arrastou ? 0.96 : 1
                Behavior on scale { NumberAnimation { duration: Tema.micro } }
                Chanfro {
                    anchors.fill: parent
                    corte: 6
                    preenchimento: alvo.sobre ? Tema.alfa(Tema.destaque, 0.3) : a.ativa ? Tema.alfa(Tema.destaque, 0.14) : (ma.containsMouse ? Tema.hover : Tema.alfa(Tema.painel, 0.8))
                    borda: a.ativa ? Tema.destaque : Tema.alfa(Tema.destaque, 0.35)
                    Behavior on preenchimento { ColorAnimation { duration: Tema.rapido } }
                    Behavior on borda { ColorAnimation { duration: Tema.rapido } }
                }
                Rectangle { visible: a.ativa; x: 0; y: 6; width: 3; height: parent.height - 12; color: Tema.destaque }
                Text { textFormat: Text.PlainText; x: 10; anchors.verticalCenter: parent.verticalCenter; text: "◆"; font.pixelSize: 8; color: a.ativa ? Tema.destaque : Tema.texto3 }
                Text {
                    textFormat: Text.PlainText
                    id: tit
                    x: 24; anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, Math.max(0, a.width - 47))
                    readonly property var fonte: a.ativa && arquivos.dividido && arquivos.aba ? arquivos.aba : a.modelData
                    text: fonte.titulo + (fonte.carregando && !fonte.atualizacao ? " …" : "")
                    elide: Text.ElideMiddle
                    font.family: Tema.fTexto; font.pixelSize: 12
                    color: a.ativa ? Tema.texto : Tema.texto2
                }
                MouseArea {
                    id: ma
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    preventStealing: true
                    property real x0: 0
                    property bool arrastou: false
                    onPressed: (e) => { x0 = e.x; arrastou = false }
                    onPositionChanged: (e) => {
                        if (!(e.buttons & Qt.LeftButton) || arquivos.abas.length < 2) return
                        if (b.arrastandoDe < 0 && Math.abs(e.x - x0) > 8) { b.arrastandoDe = a.index; arrastou = true }
                        if (b.arrastandoDe === a.index) { b.desloc = e.x - x0; b.alvo = b.alvoEm(mapToItem(fila, e.x, 0).x) }
                    }
                    onReleased: {
                        if (b.arrastandoDe !== a.index) return
                        const de = a.index, para = b.alvo > de ? b.alvo - 1 : b.alvo
                        b.arrastandoDe = -1; b.desloc = 0; b.alvo = -1
                        if (para >= 0 && para !== de) arquivos.moverAba(de, para)
                    }
                    onClicked: e => {
                        if (arrastou) return
                        if (e.button === Qt.RightButton) b.tabMenu(a.index, mapToItem(null, e.x, e.y))
                        else if (e.button === Qt.MiddleButton) arquivos.fecharAba(a.index)
                        else arquivos.abaAtual = a.index
                    }
                }
                Text {
                    textFormat: Text.PlainText
                    anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter
                    text: "×"; font.pixelSize: 14
                    color: fx.containsMouse ? Tema.alerta : Tema.texto3
                    visible: arquivos.abas.length > 1
                    MouseArea { id: fx; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: arquivos.fecharAba(a.index) }
                    DicaTexto { texto: Ds.t("aba.fechar"); sobre: fx.containsMouse }
                }
                AlvoSoltar { id: alvo; anchors.fill: parent; destino: a.modelData.ehLixeira || a.modelData.ehRecentes ? "" : a.modelData.caminho }
            }
        }
        Item {
            width: 26; height: 26
            anchors.bottom: parent.bottom
            z: -1
            Chanfro { anchors.fill: parent; corte: 5; preenchimento: mn.containsMouse ? Tema.hover : "transparent"; borda: Tema.alfa(Tema.destaque, 0.4) }
            Text { textFormat: Text.PlainText; anchors.centerIn: parent; text: "+"; font.pixelSize: 15; color: Tema.destaque }
            MouseArea { id: mn; anchors.fill: parent; hoverEnabled: true; onClicked: arquivos.novaAba("") }
            DicaTexto { texto: Ds.t("aba.nova") + " · " + ((arquivos.atalhos || {}).novaAba || ""); sobre: mn.containsMouse }
        }
    }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Tema.alfa(Tema.destaque, 0.5) }
    Rectangle {
        readonly property var current: rep.count > arquivos.abaAtual ? rep.itemAt(arquivos.abaAtual) : null
        visible: Tema.desktop && !!current
        x: fila.x + (current ? current.x : 0)
        width: current ? current.width : 0; height: 2; y: b.height - 2
        color: Tema.destaque
        Behavior on x { NumberAnimation { duration: Tema.padrao; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutCubic } }
    }
    Rectangle {
        visible: b.arrastandoDe >= 0 && b.alvo >= 0
        readonly property var ref: rep.itemAt(Math.min(b.alvo, rep.count - 1))
        x: fila.x + (ref ? (b.alvo >= rep.count ? ref.x + ref.width + 2 : ref.x - 3) : 0)
        y: 2; width: 2; height: parent.height - 4
        color: Tema.secundaria
    }
}
