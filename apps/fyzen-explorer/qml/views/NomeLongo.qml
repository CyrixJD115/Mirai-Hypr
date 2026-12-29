import QtQuick
import "../components"

// Elide from the middle so the version and extension remain visible.
Item {
    id: n
    property string texto: ""
    property int linhas: 2
    property int tamanho: 12
    property string familia: Tema.fTexto
    property int peso: Font.Normal
    property real espaco: 0
    property color cor: Tema.texto
    property int alinhamento: Text.AlignHCenter
    readonly property alias largura: linha.contentWidth
    readonly property bool cortado: mostrado !== texto
    readonly property bool sobre: hh.hovered
    property string mostrado: texto
    // Less than 1 while the file is being written on screen.
    property real parte: 1
    implicitHeight: Math.ceil(tamanho * 1.35) * linhas
    z: cheio.visible ? 10 : 0

    function ajustar() {
        med.text = texto
        if (width <= 0 || med.lineCount <= linhas) { mostrado = texto; return }
        let lo = 4, hi = texto.length - 1, melhor = texto.slice(0, 2) + "…" + texto.slice(-2)
        while (lo <= hi) {
            const k = Math.floor((lo + hi) / 2), ini = Math.ceil(k * 0.55), fim = k - ini
            const t = texto.slice(0, ini).replace(/\s+$/, "") + "…" + texto.slice(texto.length - fim).replace(/^\s+/, "")
            med.text = t
            if (med.lineCount <= linhas) { melhor = t; lo = k + 1 } else hi = k - 1
        }
        mostrado = melhor
    }
    onTextoChanged: ajustar()
    onWidthChanged: ajustar()
    onLinhasChanged: ajustar()
    Component.onCompleted: ajustar()

    Text {
        textFormat: Text.PlainText
        id: med
        visible: false
        width: n.width
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        font.family: n.familia; font.pixelSize: n.tamanho; font.weight: n.peso; font.letterSpacing: n.espaco
    }
    Text {
        id: linha
        textFormat: Text.PlainText
        width: n.width
        horizontalAlignment: n.alinhamento
        text: Ds.decifrar(n.mostrado, n.parte)
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere; maximumLineCount: n.linhas; elide: Text.ElideRight
        font.family: n.familia; font.pixelSize: n.tamanho; font.weight: n.peso; font.letterSpacing: n.espaco
        color: n.cor
    }
    HoverHandler { id: hh }

    Item {
        id: cheio
        visible: n.cortado && hh.hovered
        z: 100
        x: -8; y: -4
        width: n.width + 16; height: tc.implicitHeight + 12
        Chanfro { anchors.fill: parent; corte: 6; preenchimento: Tema.alfa(Tema.fundo, 0.96); borda: Tema.destaque }
        Text {
            textFormat: Text.PlainText
            id: tc
            x: 8; y: 6; width: parent.width - 16
            horizontalAlignment: n.alinhamento
            text: n.texto
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            font.family: n.familia; font.pixelSize: n.tamanho; font.weight: n.peso
            color: Tema.texto
        }
    }
}
