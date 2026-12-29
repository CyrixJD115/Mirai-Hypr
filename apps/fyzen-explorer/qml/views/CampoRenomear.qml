import QtQuick
import "../components"

// Edits a name where it is shown. The text lives in the window, because a
// refresh of the folder can replace the item while someone is typing.
Loader {
    id: c
    property bool ativo: false
    property int tamanho: 13
    property int alinhamento: TextInput.AlignLeft
    active: ativo
    visible: ativo
    sourceComponent: Rectangle {
        color: Tema.entrada
        border.color: Tema.secundaria; border.width: 1
        TextInput {
            id: campo
            objectName: "renameField"
            anchors.fill: parent; anchors.leftMargin: 4; anchors.rightMargin: 4
            verticalAlignment: TextInput.AlignVCenter
            horizontalAlignment: contentWidth < width ? c.alinhamento : TextInput.AlignLeft
            font.family: Tema.fTexto; font.pixelSize: c.tamanho
            color: Tema.texto
            selectionColor: Tema.alfa(Tema.destaque, 0.5)
            selectedTextColor: Tema.texto
            selectByMouse: true
            clip: true
            Accessible.name: Ds.t("menu.renomear")
            onTextEdited: Ds.janela.rascunho = text
            onAccepted: Ds.janela.confirmarRenomear(Ds.janela.renomeando, text)
            Keys.onEscapePressed: Ds.janela.fimRenomear()
            Keys.onTabPressed: accepted()
            // The view behind would move its own cursor.
            Keys.onUpPressed: cursorPosition = 0
            Keys.onDownPressed: cursorPosition = length
            HoverHandler { cursorShape: Qt.IBeamCursor }
            // A menu gives the focus back to the view first.
            Component.onCompleted: Qt.callLater(comecar)
            function comecar() {
                const caminho = Ds.janela.renomeando, nome = caminho.slice(caminho.lastIndexOf("/") + 1)
                text = Ds.janela.rascunho || nome
                forceActiveFocus()
                if (Ds.janela.rascunho) { cursorPosition = length; return }
                const p = Ds.janela.aba.item(Ds.janela.aba.indiceDe(caminho)).ehPasta ? -1 : nome.lastIndexOf(".")
                select(0, p > 0 ? p : nome.length)
            }
        }
    }
}
