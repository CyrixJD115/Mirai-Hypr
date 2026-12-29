import QtQuick
import "../components"

// Rubber-band selection. It lies over a view and only watches the pointer, so
// clicks and file drags still reach the items, and a drag outlives delegates
// that scroll away. Interacao and AreaVazia arm it when a press grabs no item.
Item {
    id: l
    required property Flickable alvo
    required property var rolagem
    // Item indices touched by a rectangle in content coordinates.
    property var indicesNo: (r) => []
    signal armou()

    property bool armado: false
    property bool ativo: false
    property bool usado: false
    property var marcados: new Set()
    property rect r: Qt.rect(0, 0, 0, 0)
    // The pointer in content coordinates, kept inside the visible height.
    property real yAtual: 0
    property bool _somar: false
    property point _inicio
    property point _ponto
    property real _x0: 0
    property real _y0: 0

    function armar(item, e) {
        _ponto = _inicio = item.mapToItem(l, e.x, e.y)
        _somar = (e.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0
        _x0 = _ponto.x - alvo.x + alvo.contentX
        yAtual = _y0 = _altura()
        ativo = usado = false
        armado = true
        armou()
    }
    function desarmar() { armado = ativo = usado = false }
    function _altura() { return Math.max(1, Math.min(alvo.height - 1, _ponto.y - alvo.y)) + alvo.contentY }
    function _mover() {
        if (!armado) return
        if (!ativo) {
            if (Math.abs(_ponto.x - _inicio.x) + Math.abs(_ponto.y - _inicio.y) < 8) return
            rolagem.stop()
            ativo = usado = true
            if (!_somar) arquivos.aba.limparSelecao()
        }
        const x = _ponto.x - alvo.x + alvo.contentX
        yAtual = _altura()
        r = Qt.rect(Math.min(_x0, x), Math.min(_y0, yAtual), Math.abs(x - _x0), Math.abs(yAtual - _y0))
        const novos = indicesNo(r)
        if (novos.length !== marcados.size || novos.some(i => !marcados.has(i))) marcados = new Set(novos)
    }
    function _terminar() {
        const lista = Array.from(marcados).sort((a, b) => a - b), selecionar = ativo
        armado = ativo = false
        // Select before the live highlight goes, or every file would go dark
        // for a moment and light up again.
        if (selecionar) _selecionar(lista)
        marcados = new Set()
    }
    function _selecionar(lista) {
        // Move the keyboard cursor along, so F2 and Shift start from here.
        if (lista.length) arquivos.aba.atual = lista[lista.length - 1]
        arquivos.aba.selecionarIndices(lista, _somar)
    }
    // Tiles of a uniform grid that a rectangle touches. caixa is the visible
    // part of a cell, so the gaps between tiles do not count.
    function celulas(r, cw, ch, colunas, n, caixa) {
        const c0 = Math.max(0, Math.ceil((r.x - caixa.x - caixa.width) / cw))
        const c1 = Math.min(colunas - 1, Math.floor((r.x + r.width - caixa.x) / cw))
        const l0 = Math.max(0, Math.ceil((r.y - caixa.y - caixa.height) / ch))
        const l1 = Math.min(Math.ceil(n / colunas) - 1, Math.floor((r.y + r.height - caixa.y) / ch))
        const out = []
        for (let i = l0; i <= l1; i++)
            for (let c = c0; c <= c1; c++) if (i * colunas + c < n) out.push(i * colunas + c)
        return out
    }
    onVisibleChanged: if (!visible) { desarmar(); marcados = new Set() }

    PointHandler {
        id: ponteiro
        acceptedButtons: Qt.LeftButton
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
        onPointChanged: if (active && l.armado) { l._ponto = point.position; l._mover() }
        onActiveChanged: if (!active && l.armado) l._terminar()
    }
    Connections {
        target: l.alvo
        enabled: l.ativo
        function onContentYChanged() { l._mover() }
    }
    // Scroll while the pointer is held near or past the top or bottom edge.
    FrameAnimation {
        readonly property real y: l._ponto.y - l.alvo.y
        readonly property real fundo: y < 24 ? y - 24 : Math.max(0, y - l.alvo.height + 24)
        running: l.ativo && fundo !== 0 && !l.rolagem.cabe
        onTriggered: l.rolagem.irPara(l.alvo.contentY + Math.max(-2400, Math.min(2400, fundo * 20)) * Math.min(0.05, frameTime), false)
    }
    Item {
        visible: l.ativo
        y: l.alvo.y
        width: parent.width; height: l.alvo.height
        clip: true
        Rectangle {
            x: l.r.x - l.alvo.contentX + l.alvo.x; y: l.r.y - l.alvo.contentY
            width: l.r.width; height: l.r.height
            objectName: "selectionBand"
            color: Tema.alfa(Tema.secundaria, 0.2)
            border { width: 2; color: Tema.secundaria }
            // A dark edge on both sides keeps the outline clear over lit files.
            Rectangle { anchors { fill: parent; margins: -1 } color: "transparent"; border.color: Tema.fundo }
            Rectangle { anchors { fill: parent; margins: 2 } color: "transparent"; border.color: Tema.alfa(Tema.fundo, 0.7) }
        }
    }
}
