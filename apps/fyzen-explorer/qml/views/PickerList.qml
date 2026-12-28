import QtQuick
import "../components"

// Selection is local to one portal request. Folder activation always navigates,
// while the Select button can choose a highlighted folder or the current one.
Item {
    id: pane
    required property var dialog
    readonly property var rows: dialog.rows
    readonly property bool multi: dialog.options.multiple
    property int anchor: -1
    property var selected: []
    property string order: "nome"
    property bool reverse: false
    readonly property int nameWidth: width - 277

    function focusList() { list.forceActiveFocus() }
    function reset() {
        scroll.stop()
        selected = []
        list.currentIndex = anchor = -1
        list.positionViewAtBeginning()
    }
    function choose(i, mods) {
        if (i < 0 || i >= rows.length) return
        const row = rows[i]
        list.currentIndex = i
        dialog.message = ""
        if (multi && (mods & Qt.ShiftModifier) && anchor >= 0) {
            selected = rows.slice(Math.min(anchor, i), Math.max(anchor, i) + 1)
                .filter(it => it.ehPasta === dialog.options.directory).map(it => it.caminho)
        } else {
            anchor = i
            const path = row.caminho
            if (multi && (mods & Qt.ControlModifier) && row.ehPasta === dialog.options.directory)
                selected = selected.includes(path) ? selected.filter(p => p !== path) : selected.concat(path)
            else selected = row.ehPasta === dialog.options.directory ? [path] : []
        }
        if (!row.ehPasta && dialog.saving) dialog.setName(row.nome)
    }
    function activate() {
        const row = rows[list.currentIndex]
        if (row && row.ehPasta && selected.length <= 1) dialog.navigate(row.caminho)
        else dialog.submit()
    }
    function highlightedFolder() {
        const row = rows[list.currentIndex]
        return row && row.ehPasta ? row.caminho : ""
    }
    Row {
        width: parent.width
        Repeater {
            model: [{label:"Name", key:"nome", w:pane.nameWidth}, {label:"Size", key:"tamanho", w:100},
                    {label:"Modified", key:"data", w:177}]
            delegate: Rectangle {
                required property var modelData
                width: modelData.w; height: 32
                color: head.containsMouse ? Tema.hover : Tema.painel
                Rotulo {
                    x: 12; anchors.verticalCenter: parent.verticalCenter; tamanho: 12
                    color: pane.order === modelData.key ? Tema.destaque : Tema.texto2
                    text: modelData.label + (pane.order === modelData.key ? (pane.reverse ? "  ↓" : "  ↑") : "")
                }
                MouseArea {
                    id: head; anchors.fill: parent; hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        pane.reverse = pane.order === modelData.key && !pane.reverse
                        pane.order = modelData.key
                        pane.dialog.reload()
                    }
                }
            }
        }
    }
    ListView {
        id: list
        y: 33; width: parent.width; height: parent.height - y
        clip: true; boundsBehavior: Flickable.StopAtBounds
        reuseItems: true; model: pane.rows
        currentIndex: -1; keyNavigationEnabled: false; activeFocusOnTab: true
        Keys.onPressed: e => {
            const ctrl = !!(e.modifiers & Qt.ControlModifier)
            const page = Math.max(1, Math.floor(height / 34) - 1)
            let next = currentIndex
            if (ctrl && e.key === Qt.Key_A && pane.multi) {
                pane.selected = pane.rows.filter(r => r.ehPasta === pane.dialog.options.directory).map(r => r.caminho)
                currentIndex = -1
            } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) pane.activate()
            else if (e.key === Qt.Key_Backspace) pane.dialog.navigate("..")
            else if (e.key === Qt.Key_Space) pane.choose(currentIndex, Qt.ControlModifier)
            else {
                if (e.key === Qt.Key_Down) ++next
                else if (e.key === Qt.Key_Up) --next
                else if (e.key === Qt.Key_Home) next = 0
                else if (e.key === Qt.Key_End) next = count - 1
                else if (e.key === Qt.Key_PageUp) next -= page
                else if (e.key === Qt.Key_PageDown) next += page
                else {
                    if (!ctrl && !(e.modifiers & Qt.AltModifier) && e.text && e.text.length === 1)
                        pane.dialog.find(e.text)
                    else return
                    e.accepted = true
                    return
                }
                scroll.stop()
                pane.choose(Math.min(count - 1, Math.max(0, next)), e.modifiers)
                if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
            }
            e.accepted = true
        }
        delegate: Rectangle {
            id: row
            required property int index
            required property var modelData
            readonly property bool chosen: pane.selected.includes(modelData.caminho)
            readonly property bool highlighted: ListView.isCurrentItem
            width: list.width; height: 34
            color: chosen ? Tema.selecao : hit.containsMouse || highlighted ? Tema.hover
                : index % 2 ? Tema.alfa(Tema.linha, 0.12) : "transparent"
            Accessible.role: Accessible.ListItem
            Accessible.name: modelData.nome
            Accessible.selected: chosen
            Rectangle { width: 2; height: parent.height; visible: row.chosen || row.highlighted; color: Tema.destaque }
            Icone {
                x: 11; y: 6; width: 22; height: 22
                path: row.modelData.caminho; fonte: row.modelData.iconeUrl
                folder: row.modelData.ehPasta
                cor: folder ? Tema.destaque : Tema.secundaria
                visible: preview.status !== Image.Ready
            }
            Image {
                id: preview; x: 9; y: 4; width: 26; height: 26
                asynchronous: true; fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(52, 52)
                source: row.modelData.miniatura ? arquivos.thumbnail(row.modelData.miniatura) : ""
            }
            Text {
                x: 42; width: pane.nameWidth - 50; anchors.verticalCenter: parent.verticalCenter
                font.family: Tema.fTexto; font.pixelSize: 13; color: row.chosen ? Tema.destaque : Tema.texto
                text: row.modelData.nome; textFormat: Text.PlainText; elide: Text.ElideMiddle
            }
            Text {
                x: pane.nameWidth + 12; width: 91; anchors.verticalCenter: parent.verticalCenter
                font.family: Tema.fMono; font.pixelSize: 11; color: Tema.texto2
                text: row.modelData.tamanhoTexto; textFormat: Text.PlainText; elide: Text.ElideRight
            }
            Text {
                x: pane.nameWidth + 112; width: 150; anchors.verticalCenter: parent.verticalCenter
                font.family: Tema.fMono; font.pixelSize: 11; color: Tema.texto2
                text: row.modelData.modificadoTexto; textFormat: Text.PlainText; elide: Text.ElideRight
            }
            MouseArea {
                id: hit; anchors.fill: parent; hoverEnabled: true
                onClicked: e => { pane.focusList(); pane.choose(row.index, e.modifiers) }
                onDoubleClicked: { pane.choose(row.index, 0); pane.activate() }
            }
        }
    }
    Rolagem { id: scroll; anchors.fill: list; alvo: list; passo: 136 }
    Text {
        anchors.centerIn: parent; color: Tema.texto2
        font.family: Tema.fTexto; font.pixelSize: 14
        visible: !list.count
        text: pane.dialog.loading ? "Reading folder…" : "No matching items"
    }
    Rectangle {
        anchors.fill: parent; color: "transparent"
        border.color: list.activeFocus ? Tema.linhaMarca : Tema.linha
    }
    NumberAnimation {
        id: reveal; target: list; property: "opacity"
        from: 0.55; to: 1; duration: Tema.rapido; easing.type: Easing.OutCubic
    }
    onRowsChanged: { reset(); if (!Tema.reduzir) reveal.restart() }
}
