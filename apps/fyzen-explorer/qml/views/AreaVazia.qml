import QtQuick

// The empty space behind the items of a view.
MouseArea {
    id: a
    property var laco: null
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    preventStealing: true
    onPressed: (e) => {
        Ds.janela.guardarNome()
        Ds.janela.focarArea()
        if (e.button === Qt.LeftButton) laco.armar(a, e)
    }
    onClicked: (e) => {
        if (e.button === Qt.RightButton) Ds.janela.menuItem(-1, mapToItem(null, e.x, e.y))
        else if (!laco.usado && !(e.modifiers & Qt.ControlModifier)) arquivos.aba.limparSelecao()
    }
}
