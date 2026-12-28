import QtQuick
import "../components"

// Show the control name and shortcut after a short hover delay.
Item {
    id: d
    property string texto: ""
    property bool sobre: false
    property bool acima: false
    readonly property bool mostrando: sobre && texto !== "" && espera.pronto
    z: 90
    anchors.horizontalCenter: parent.horizontalCenter
    y: acima ? -height - 6 : parent.height + 6
    width: tx.implicitWidth + 18; height: 24
    visible: mostrando || opacity > 0
    opacity: mostrando ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Tema.micro; easing.type: Easing.OutCubic } }
    transform: Translate { y: Tema.full ? (1 - d.opacity) * (d.acima ? 4 : -4) : 0 }
    onSobreChanged: { espera.pronto = false; if (sobre) espera.restart(); else espera.stop() }
    Timer { id: espera; property bool pronto: false; interval: 600; onTriggered: pronto = true }
    Chanfro { anchors.fill: parent; corte: 5; preenchimento: Tema.elevado; borda: Tema.alfa(Tema.secundaria, 0.9) }
    Text { textFormat: Text.PlainText; id: tx; anchors.centerIn: parent; text: d.texto; font.family: Tema.fTexto; font.pixelSize: 12; color: Tema.texto }
}
