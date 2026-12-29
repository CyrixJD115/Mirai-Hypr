import QtQuick
import "../components"

// Show the name above the file ID and item count.
Column {
    id: r
    property string nome: ""
    property string codigo: ""
    property bool aceso: false
    property bool titulo: false
    property real parte: 1
    readonly property alias larguraNome: nomeL.largura
    spacing: 2
    NomeLongo {
        id: nomeL
        width: r.width
        texto: (r.titulo ? "◇ " : "") + r.nome; linhas: 2; parte: r.parte
        familia: r.titulo ? Tema.fRotulo : Tema.fTexto
        tamanho: r.titulo ? 14 : 13
        peso: r.titulo ? Font.DemiBold : Font.Normal
        espaco: r.titulo ? 1 : 0
        cor: r.aceso ? Tema.destaque : Tema.texto
    }
    Text {
        width: r.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle
        readonly property int corte: r.codigo.indexOf(" · ")
        textFormat: Text.StyledText
        text: corte < 0 ? r.codigo
            : "<font color='" + Tema.texto3 + "' size='1'>" + r.codigo.slice(0, corte) + "</font> · " + r.codigo.slice(corte + 3)
        font.family: Tema.fMono; font.pixelSize: 11; font.letterSpacing: 0.5
        color: Tema.texto2
    }
}
