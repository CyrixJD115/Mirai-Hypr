import QtQuick

// Shared click, selection, context menu and URI drag behavior across views.
MouseArea {
    id: m
    property int indice: -1
    property string caminho: ""
    property bool ehPasta: false
    property bool selecionado: false
    property var aoClicar: null
    // A part of the item with a file of its own, such as a slot of a rack:
    // the row of that file at a point, or null.
    property var parteEm: (x, y) => null
    property var _parte: null
    // A drag that starts where pega is false draws a selection around items.
    property var laco: null
    property var pega: (x, y) => true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    preventStealing: true
    property point _ini
    property bool _arrastando: false
    // The file under the press. Saving a name can sort the folder again before
    // the button is released, and this area may show another file by then.
    property string _caminho
    function _indice() { return arquivos.aba.indiceDe(_caminho) }
    onPressed: (e) => {
        _caminho = m.caminho
        _parte = parteEm(e.x, e.y)
        _ini = Qt.point(e.x, e.y); _arrastando = false
        Ds.janela.guardarNome()
        if (e.button !== Qt.LeftButton) return
        if (laco) { if (pega(e.x, e.y)) laco.desarmar(); else laco.armar(m, e) }
        const i = _indice()
        Ds.janela.pressionar(i, e.modifiers, i >= 0 && !!arquivos.aba.item(i).selecionado)
    }
    onPositionChanged: (e) => {
        if (!(e.buttons & Qt.LeftButton) || _arrastando || m.indice < 0 || (laco && laco.armado)) return
        if (Math.abs(e.x - _ini.x) + Math.abs(e.y - _ini.y) < 10) return
        const parte = _parte && _parte.caminho ? _parte : null
        const sel = parte ? [parte.caminho] : arquivos.aba.selecionados
        if (!sel || !sel.length) return
        _arrastando = true
        const it = parte || arquivos.aba.item(_indice())
        proxy.x = e.x; proxy.y = e.y
        proxy.Drag.imageSource = it.miniatura || it.iconeUrl || ""
        proxy.Drag.mimeData = { "text/uri-list": arquivos.urisDe(sel), "text/plain": sel.join("\n") }
        Ds.janela.arrastando = sel.length
        proxy.Drag.active = true
    }
    onClicked: (e) => {
        if (e.button === Qt.RightButton && _parte && _parte.caminho) Ds.janela.menuParte(_parte, m.mapToItem(null, e.x, e.y))
        else if (e.button === Qt.MiddleButton && _parte && _parte.ehPasta) arquivos.novaAba(_parte.caminho)
        else if (e.button === Qt.RightButton) Ds.janela.menuItem(_indice(), m.mapToItem(null, e.x, e.y))
        else if (e.button === Qt.MiddleButton) { if (arquivos.aba.item(_indice()).ehPasta) arquivos.novaAba(_caminho) }
        else if (laco && laco.usado) return
        else if (!(m.aoClicar && m.caminho === _caminho && !(e.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) && m.aoClicar(e))) Ds.janela.clicar(_indice(), e.modifiers)
    }
    onDoubleClicked: (e) => { if (e.button === Qt.LeftButton) Ds.janela.ativar(_indice()) }

    Item {
        id: proxy
        width: 1; height: 1
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction | Qt.LinkAction
        Drag.proposedAction: Qt.MoveAction
        Drag.hotSpot: Qt.point(-12, -12)
        Drag.onDragFinished: (acao) => { proxy.Drag.active = false; m._arrastando = false; Ds.janela.arrastando = 0 }
    }
}
