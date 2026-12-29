import QtQuick

Item {
    id: m
    property string titulo: ""
    property string codigo: ""
    property color cor: Tema.destaque
    property real largura: 520
    property bool aberto: false
    property string focoInicial: ""
    property bool tituloNatural: false
    default property alias corpo: corpo.data
    property alias acoes: acoes.data
    signal cancelado()

    anchors.fill: parent
    // Animate one progress value so reversing a popup never restarts the
    // entrance or leaves its content hidden behind a paused animation.
    property real progress: aberto ? 1 : 0
    Behavior on progress {
        enabled: !Tema.reduzir
        NumberAnimation { duration: m.aberto ? Tema.panelTime : Tema.fechar; easing.type: Easing.OutCubic }
    }
    visible: aberto || progress > 0
    enabled: aberto
    opacity: progress
    z: 50

    function abrir() { aberto = true }
    onAbertoChanged: {
        if (!aberto) return
        foco.forceActiveFocus()
        if (focoInicial) focarDepois.restart()
        montagem.stop()
        if (Tema.desktop || Tema.reduzir) { caixa.traco = 1; caixa.superficie = 1; caixa.acender = 1; caixa.realce = 0; return }
        caixa.traco = 0; caixa.superficie = 0; caixa.acender = 0; caixa.realce = 0
        montagem.start()
    }
    SequentialAnimation {
        id: montagem
        PauseAnimation { duration: 60 }
        ParallelAnimation {
            NumberAnimation { target: caixa; property: "traco"; from: 0; to: 1; duration: 280; easing.type: Easing.Linear }
            SequentialAnimation {
                PauseAnimation { duration: 140 }
                NumberAnimation { target: caixa; property: "superficie"; from: 0; to: 1; duration: 140; easing.type: Easing.OutCubic }
            }
            SequentialAnimation {
                PauseAnimation { duration: 240 }
                PropertyAction { target: caixa; property: "acender"; value: 0.75 }
                PauseAnimation { duration: 33 }
                PropertyAction { target: caixa; property: "acender"; value: 0.1 }
                PauseAnimation { duration: 33 }
                PropertyAction { target: caixa; property: "acender"; value: 0.9 }
                PauseAnimation { duration: 33 }
                PropertyAction { target: caixa; property: "acender"; value: 0.35 }
                PauseAnimation { duration: 33 }
                PropertyAction { target: caixa; property: "acender"; value: 1 }
            }
            SequentialAnimation {
                PauseAnimation { duration: 280 }
                PropertyAction { target: caixa; property: "realce"; value: 1 }
                PauseAnimation { duration: 33 }
                PropertyAction { target: caixa; property: "realce"; value: 0.2 }
                PauseAnimation { duration: 33 }
                PropertyAction { target: caixa; property: "realce"; value: 0.8 }
                NumberAnimation { target: caixa; property: "realce"; to: 0; duration: 200; easing.type: Easing.OutCubic }
            }
        }
    }
    function fechar() { aberto = false }
    // Keeps Escape working when no field has the keys.
    function focar() { foco.forceActiveFocus() }
    Timer { id: focarDepois; interval: 60; onTriggered: m._focarBotao() }
    function _focarBotao() {
        const bs = Array.prototype.filter.call(acoes.children, b => b.visible && b.activeFocusOnTab)
        const b = focoInicial === "cancelar" ? bs[0] : bs[bs.length - 1]
        if (b && m.aberto) b.forceActiveFocus()
    }

    Rectangle { anchors.fill: parent; color: Tema.escurecer; opacity: 0.72 }
    MouseArea { anchors.fill: parent; onClicked: m.cancelado(); hoverEnabled: true; onWheel: (w) => w.accepted = true }

    Item {
        id: foco
        focus: m.aberto
        Keys.onEscapePressed: m.cancelado()
    }

    Item {
        id: caixa
        scale: Tema.full && Tema.reveal === "unfold" ? 0.9 + 0.1 * m.progress : 1
        transform: Translate {
            x: Tema.reveal === "sweep" ? -40 * (1 - m.progress) : 0
            y: Tema.reveal === "scan" ? -38 * (1 - m.progress) : Tema.reveal === "unfold" ? 14 * (1 - m.progress) : 0
        }
        width: Math.min(m.largura, m.width - 48)
        height: col.implicitHeight + 40
        anchors.centerIn: parent
        property real offsetX: 0
        property real offsetY: 0
        function bound(offset, space) {
            const edge = Math.max(0, space / 2 - 8)
            return Math.round(Math.max(-edge, Math.min(edge, offset)))
        }
        anchors.horizontalCenterOffset: bound(offsetX, m.width - width)
        anchors.verticalCenterOffset: bound(offsetY, m.height - height)
        property real traco: 1
        property real superficie: 1
        property real acender: 1
        property real realce: 0
        MouseArea { anchors.fill: parent }
        // Measure in the stationary overlay so the title follows the pointer
        // exactly, even if the user drags while the popup is still opening.
        MouseArea {
            visible: Tema.desktop
            width: parent.width; height: col.y + corpo.y - 6
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property point origin
            onPressed: e => {
                const pos = mapToItem(m, e.x, e.y)
                origin = Qt.point(pos.x - caixa.anchors.horizontalCenterOffset, pos.y - caixa.anchors.verticalCenterOffset)
            }
            onPositionChanged: e => {
                if (!pressed) return
                const pos = mapToItem(m, e.x, e.y)
                caixa.offsetX = pos.x - origin.x
                caixa.offsetY = pos.y - origin.y
            }
            onDoubleClicked: { caixa.offsetX = 0; caixa.offsetY = 0 }
        }
        Keys.onEscapePressed: (e) => { if (m.aberto) { m.cancelado(); e.accepted = true } }

        DenFrame {
            tone: m.cor
            progress: Tema.full ? m.progress : 1
            travel: Tema.reveal === "fade" ? 1 : m.progress
            centered: Tema.reveal === "unfold"
            vertical: Tema.reveal === "scan"
            focusLight: 0.76 + 0.24 * Math.sin(m.progress * Math.PI)
            opacity: caixa.superficie
        }
        Chanfro {
            visible: !Tema.desktop
            anchors.fill: parent
            corte: Tema.chanfroG
            preenchimento: Tema.elevado
            borda: Tema.alfa(m.cor, 0.7)
            traco: caixa.traco; superficie: caixa.superficie; realce: caixa.realce
        }
        QuadradosMontagem { visible: !Tema.desktop; progresso: caixa.traco; n: 6 }
        Rectangle {
            x: 0; y: Tema.chanfroG + 6; width: Tema.marcador
            height: 40 * Math.max(0, Math.min(1, (caixa.traco - 0.55) / 0.45))
            color: m.cor
        }
        Cantoneiras { visible: !Tema.desktop; cor: Tema.alfa(m.cor, 0.5); tamanho: 8; recuo: 5; opacity: caixa.superficie }

        Column {
            id: col
            opacity: caixa.acender * (Tema.full ? Math.max(0, (m.progress - 0.40) / 0.60) : 1)
            x: 24; y: 20
            width: parent.width - 48
            spacing: 14
            Row {
                spacing: 10
                Codigo { text: m.codigo; color: m.cor; anchors.verticalCenter: parent.verticalCenter }
                Rectangle { width: 30; height: 1; color: Tema.alfa(m.cor, 0.5); anchors.verticalCenter: parent.verticalCenter }
            }
            Text {
                textFormat: Text.PlainText
                visible: m.tituloNatural
                width: parent.width
                text: m.titulo
                elide: Text.ElideMiddle
                font.family: Tema.fTexto; font.pixelSize: 21; font.weight: Font.DemiBold
                color: Tema.texto
            }
            TextoGlitch {
                visible: !m.tituloNatural
                text: ((Tema.desktop && m.visible) || (m.aberto && caixa.traco >= 1)) ? m.titulo : ""
                ocioso: false
                font.family: Tema.fRotulo; font.pixelSize: 26; font.weight: Font.Bold
                font.capitalization: Font.AllUppercase; font.letterSpacing: 1.5
                color: Tema.texto
            }
            Column { id: corpo; width: parent.width; spacing: 10 }
            Item { width: 1; height: 4 }
            Row { id: acoes; spacing: 10; anchors.right: parent.right }
        }
    }
}
