import QtQuick
import "../components"

// Shows an item as data while it is being written or erased. Lay it over the
// item and give the item layer.enabled: x.camada and layer.effect: x.efeito.
// Without a GPU, blocks cover the item instead.
Item {
    id: g
    property real progresso: 1
    property bool apagar: false
    property bool deitado: false
    property real celula: 7
    property real tempo: 0
    property string nome: ""
    readonly property bool ligado: progresso < 1
    // Motion or Hologram turned down leaves a plain fade.
    readonly property bool cheio: !Tema.subtle && !Tema.reduzir && Tema.hologram
    readonly property bool camada: ligado && Tema.efeitos && width > 0 && height > 0
    readonly property color cor: apagar ? Tema.alerta : Tema.destaque
    readonly property color cor2: apagar ? Tema.destaque : Tema.secundaria
    readonly property real semente: {
        let h = 7
        for (let i = 0; i < nome.length; i++) h = (h * 31 + nome.charCodeAt(i)) % 997
        return h
    }
    readonly property Component efeito: cheio ? digital : simples
    property bool leitura: true
    z: 5
    Component {
        id: digital
        ShaderEffect {
            property variant source
            property vector2d size: Qt.vector2d(width, height)
            property color accent: g.cor
            property color second: g.cor2
            property real progress: g.progresso
            property real time: g.tempo % 6000
            property real cell: g.celula
            property real seed: g.semente
            property real along: g.deitado ? 1 : 0
            property real erase: g.apagar ? 1 : 0
            fragmentShader: "qrc:/assets/shaders/digital.frag.qsb"
        }
    }
    Component { id: simples; ShaderEffect { property variant source; opacity: g.progresso } }

    Loader {
        active: g.leitura && g.ligado && g.cheio && g.progresso > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: g.deitado ? (g.height - height) / 2 : g.height * (1 - Math.min(1, g.progresso * 1.22)) - height - 3
        opacity: Math.min(1, (1 - g.progresso) * 6)
        sourceComponent: Rectangle {
            width: conta.implicitWidth + 8; height: conta.implicitHeight + 2
            color: Tema.alfa(Tema.fundo, 0.8)
            Text {
                id: conta
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: Ds.t(g.apagar ? "mov.apagar" : "mov.escrever") + " " + Math.floor(g.progresso * 100).toString().padStart(2, "0") + "%"
                font.family: Tema.fMono; font.pixelSize: 9; font.bold: true
                color: g.cor
            }
        }
    }
    Loader {
        anchors.fill: parent
        active: g.ligado && !Tema.efeitos
        sourceComponent: Item {
            id: blocos
            readonly property int colunas: !g.cheio ? 1 : g.deitado ? 24 : 7
            readonly property int linhas: !g.cheio || g.deitado ? 1 : 7
            Repeater {
                model: blocos.colunas * blocos.linhas
                Rectangle {
                    required property int index
                    readonly property int c: index % blocos.colunas
                    readonly property int l: Math.floor(index / blocos.colunas)
                    readonly property real quando: !g.cheio ? 0 : (g.deitado ? c / blocos.colunas : 1 - (l + 1) / blocos.linhas) * 0.7
                                                   + ((index * 37 + g.semente) % 11) / 11 * 0.2
                    readonly property real k: Math.max(0, Math.min(1, (g.progresso - quando) / (g.cheio ? 0.1 : 1)))
                    x: Math.floor(c * g.width / blocos.colunas); y: Math.floor(l * g.height / blocos.linhas)
                    width: Math.floor((c + 1) * g.width / blocos.colunas) - x; height: Math.floor((l + 1) * g.height / blocos.linhas) - y
                    visible: k < 1
                    opacity: g.cheio && k > 0 ? 0.75 * (1 - k) + 0.25 : 1 - (g.cheio ? 0 : k)
                    color: g.cheio && k > 0 ? (index % 3 ? g.cor : g.cor2) : Tema.base
                }
            }
            Rectangle {
                visible: g.cheio && g.progresso > 0
                x: g.deitado ? g.width * Math.min(1, g.progresso * 1.2) : 0
                y: g.deitado ? 0 : g.height * (1 - Math.min(1, g.progresso * 1.2))
                width: g.deitado ? 2 : g.width; height: g.deitado ? g.height : 2
                color: g.cor
                opacity: 1 - g.progresso
            }
        }
    }
}
