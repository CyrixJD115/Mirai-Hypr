import QtQuick
import "../components"

// Shared by the file views, places, history, headers and drop menus.
// Only explicitly scoped file-view menus have editable presentation.
Item {
    id: m
    anchors.fill: parent
    visible: aberto
    z: 80
    property var editor: null
    property string scope: ""
    property bool aberto: false
    property var itens: []
    property point pos: Qt.point(0, 0)
    property int foco: -1
    property var sub: null
    property int focoSub: -1
    property bool keyboard: false
    readonly property bool editable: !!editor && editor.kinds.includes(scope)
    readonly property int edge: Tema.desktop ? 6 : 4
    readonly property alias mainPanel: principal
    readonly property alias subPanel: nested

    function abrir(lista, p, kind) {
        keyboard = false
        pos = p
        foco = -1
        sub = null
        focoSub = -1
        scope = kind || ""
        const rows = editable ? editor.prepare(scope, lista) : lista
        // Classic keeps its original layout. The editor is in Settings and
        // remains reachable here if every action has been hidden.
        itens = editable && (Tema.desktop || !rows.length) ? rows.concat([{ key: "customize", texto: "Customize menu…",
                                        acao: () => editor.openFor(kind) }]) : rows
        aberto = true
        principal.reveal()
        teclado.forceActiveFocus()
    }
    function fechar() {
        aberto = false
        sub = null
        Ds.janela.focarArea()
    }
    function executar(e) {
        if (!e || e.sep || e.desabilitado) return
        if (e.sub) { abrirSub(itens.indexOf(e)); return }
        fechar()
        if (e.acao) e.acao()
    }
    function abrirSub(i) {
        const e = itens[i]
        if (!e || !e.sub || !e.sub.length || e.desabilitado) return
        if (sub && sub.parentIndex === i) return
        sub = { itens: e.sub, parentIndex: i, y: principal.rowY(i) }
        focoSub = keyboard || !Tema.desktop ? proximo(e.sub, -1, 1) : -1
        nested.reveal()
    }
    function proximo(lista, f, d) {
        if (!lista.length) return -1
        let k = f < 0 && d < 0 ? 0 : f
        for (let n = 0; n < lista.length; n++) {
            k = (k + d + lista.length) % lista.length
            if (!lista[k].sep && !lista[k].desabilitado) return k
        }
        return f
    }
    function navigate(key) {
        keyboard = true
        if (key === Qt.Key_Escape) { if (sub) sub = null; else fechar(); return }
        if (key === Qt.Key_Left) { sub = null; return }
        if (key === Qt.Key_Right && !sub) { abrirSub(foco); return }
        const entries = sub ? sub.itens : itens
        const panel = sub ? nested : principal
        let index = sub ? focoSub : foco
        if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) {
            executar(entries[index])
            return
        }
        if (key === Qt.Key_Home || key === Qt.Key_End) {
            index = proximo(entries, -1, key === Qt.Key_Home ? 1 : -1)
        } else if ([Qt.Key_Down, Qt.Key_Up, Qt.Key_PageDown, Qt.Key_PageUp].includes(key)) {
            const direction = key === Qt.Key_Down || key === Qt.Key_PageDown ? 1 : -1
            const page = key === Qt.Key_PageDown || key === Qt.Key_PageUp
            const steps = page ? Math.max(1, Math.floor(panel.height / 30) - 1) : 1
            for (let i = 0; i < steps; ++i) {
                const next = proximo(entries, index, direction)
                if (page && index >= 0 && (next-index) * direction < 0) break
                index = next
            }
        } else return
        if (sub) focoSub = index
        else foco = index
        panel.ensureVisible(index)
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: m.fechar()
        onWheel: (event) => event.accepted = true
    }
    Item {
        id: teclado
        focus: m.aberto
        Keys.onPressed: (event) => { m.navigate(event.key); event.accepted = true }
    }

    component Lista: Item {
        id: li
        property var entradas: []
        property int focoL: -1
        property bool ehSub: false
        readonly property int inset: Tema.desktop ? 8 : 6
        readonly property bool footer: !ehSub && m.editable && entradas.length > 0 && entradas[entradas.length - 1].key === "customize"
        readonly property var rows: footer ? entradas.slice(0, -1) : entradas
        readonly property bool scrollable: view.contentHeight > view.height + 1
        readonly property color accent: ehSub && Tema.desktop ? Tema.secundaria : Tema.destaque
        property real progress: 1
        Accessible.role: Accessible.PopupMenu
        Accessible.name: ehSub ? "More actions" : "Context menu"
        FontMetrics { id: fmR; font.family: Tema.fTexto; font.pixelSize: 13 }
        FontMetrics { id: fmA; font.family: Tema.fMono; font.pixelSize: 10 }
        function hint(row) {
            if (row.sub) return "▸"
            const danger = row.perigo && row.original ? row.original : ""
            return [danger, row.atalho].filter(Boolean).join("  ")
        }
        readonly property real preferred: {
            let label = 0, shortcut = 0
            for (const entry of entradas) {
                if (entry.sep) continue
                label = Math.max(label, fmR.advanceWidth(entry.texto || ""))
                shortcut = Math.max(shortcut, fmA.advanceWidth(hint(entry)))
            }
            return label + shortcut + (Tema.desktop ? 68 : 60)
        }
        width: Math.min(m.width - 12, Math.max(250, Math.min(420, preferred)))
        height: Math.min(m.height - 2 * m.edge, col.implicitHeight + 2 * inset + (footer ? 37 : 0))
        opacity: Tema.desktop ? Math.min(1, progress * 1.7) : 1
        transformOrigin: Item.TopLeft
        scale: Tema.desktop ? 0.975 + progress * 0.025 : 1
        function reveal() {
            opening.stop()
            view.contentY = 0
            if (Tema.reduzir || (ehSub && !Tema.desktop)) progress = 1
            else opening.start()
        }
        function rowY(i) {
            const row = repeater.itemAt(i)
            return (Tema.desktop ? view.y : 0) + (row ? row.y : 0) - view.contentY
        }
        function ensureVisible(i) {
            const row = repeater.itemAt(i)
            if (!row) return
            if (row.y < view.contentY) bar.irPara(row.y, false)
            else if (row.y + row.height > view.contentY + view.height)
                bar.irPara(row.y + row.height - view.height, false)
        }
        NumberAnimation {
            id: opening
            target: li; property: "progress"; from: 0; to: 1
            duration: li.ehSub ? Tema.rapido : Tema.d(Tema.desktop ? 180 : 160)
            easing.type: Tema.desktop ? Easing.OutCubic : Easing.Linear
        }
        DenFrame { tone: li.accent; focusLight: 0.72; progress: li.progress; travel: li.progress }
        Chanfro {
            visible: !Tema.desktop
            anchors.fill: parent; corte: 8; preenchimento: Tema.elevado
            borda: Tema.alfa(li.accent, 0.7); traco: li.progress
        }
        Rectangle {
            x: 0; y: Tema.desktop ? 9 : 8; width: 3
            height: Tema.desktop ? Math.min(20, parent.height - 18) * li.progress : 18
            color: li.accent
        }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        Flickable {
            id: view
            x: li.inset; y: li.inset
            width: li.width - 2 * li.inset - (li.scrollable ? 8 : 0)
            height: Math.max(0, li.height - 2 * li.inset - (li.footer ? 37 : 0))
            contentWidth: width; contentHeight: col.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            onContentYChanged: if (!li.ehSub && m.sub) m.sub = null
            Column {
                id: col
                width: view.width
                Repeater {
                    id: repeater
                    model: li.rows
                    Item {
                        id: entry
                        required property int index
                        required property var modelData
                        width: col.width
                        height: modelData.sep ? 9 : Tema.desktop ? 27 : 26
                        readonly property bool chosen: li.focoL === index && !modelData.sep && !modelData.desabilitado
                        readonly property color tone: modelData.perigo ? Tema.alerta : li.accent
                        Accessible.ignored: !!modelData.sep
                        Accessible.role: Accessible.MenuItem
                        Accessible.name: modelData.texto || ""
                        Accessible.description: li.hint(modelData)
                        Accessible.focused: chosen
                        Accessible.onPressAction: m.executar(modelData)
                        Rectangle {
                            visible: !!entry.modelData.sep
                            y: 4; width: parent.width; height: 1; color: Tema.alfa(Tema.linha, 0.9)
                        }
                        Rectangle {
                            anchors.fill: parent
                            color: Tema.desktop || entry.modelData.perigo ? Tema.alfa(entry.tone, 0.18) : Tema.selecao
                            opacity: entry.chosen ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Tema.micro } }
                            Rectangle { visible: Tema.desktop; width: 2; height: parent.height; color: entry.tone }
                        }
                        Text {
                            textFormat: Text.PlainText
                            visible: !entry.modelData.sep
                            x: Tema.desktop && entry.chosen ? 14 : 10
                            Behavior on x { NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutCubic } }
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - hintText.width - (Tema.desktop ? x + 18 : 34)
                            text: entry.modelData.texto || ""; elide: Text.ElideMiddle
                            font.family: Tema.fTexto; font.pixelSize: 13
                            color: entry.modelData.desabilitado ? Tema.texto3 : entry.modelData.perigo ? Tema.alerta : Tema.texto
                        }
                        Text {
                            id: hintText
                            textFormat: Text.PlainText
                            visible: !entry.modelData.sep
                            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, parent.width * 0.57)
                            text: li.hint(entry.modelData); elide: Text.ElideRight
                            font.family: Tema.fMono; font.pixelSize: Tema.desktop && entry.modelData.sub ? 14 : 10
                            color: Tema.desktop && entry.chosen ? entry.tone : Tema.texto3
                            Behavior on color { ColorAnimation { duration: Tema.micro } }
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !entry.modelData.sep
                            hoverEnabled: true
                            cursorShape: entry.modelData.desabilitado ? Qt.ArrowCursor : Qt.PointingHandCursor
                            function choose() {
                                if (li.ehSub) m.focoSub = entry.index
                                else {
                                    m.foco = entry.index
                                    if (entry.modelData.sub) m.abrirSub(entry.index)
                                    else m.sub = null
                                }
                            }
                            onEntered: if (!m.keyboard) choose()
                            onPositionChanged: if (m.keyboard) { m.keyboard = false; choose() }
                            onClicked: m.executar(entry.modelData)
                        }
                    }
                }
            }
        }
        Rolagem {
            id: bar
            x: view.x; y: view.y; width: li.width - 12; height: view.height
            alvo: view; passo: 81
        }
        Item {
            visible: li.footer
            x: 8; width: li.width - 16
            height: 33; anchors.bottom: parent.bottom; anchors.bottomMargin: 8
            readonly property bool active: li.focoL === li.entradas.length - 1
            Accessible.role: Accessible.MenuItem
            Accessible.name: "Customize menu"
            Accessible.onPressAction: m.executar(li.entradas[li.entradas.length - 1])
            Rectangle {
                width: parent.width; height: 1; color: Tema.linha
            }
            Rectangle {
                y: 4; width: parent.width; height: parent.height - 4
                color: parent.active ? Tema.alfa(Tema.secundaria, 0.17) : "transparent"
                Behavior on color { ColorAnimation { duration: Tema.micro } }
            }
            Text {
                anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 2
                text: "Customize menu…"; color: Tema.secundaria; font.family: Tema.fTexto; font.pixelSize: 13
            }
            Codigo {
                anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 2; text: "≡"; color: Tema.secundaria; tamanho: 18
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: if (!m.keyboard) { m.sub = null; m.foco = li.entradas.length - 1 }
                onPositionChanged: if (m.keyboard) { m.keyboard = false; m.sub = null; m.foco = li.entradas.length - 1 }
                onClicked: m.executar(li.entradas[li.entradas.length - 1])
            }
        }
    }

    Lista {
        id: principal
        entradas: m.itens
        focoL: m.foco
        x: Math.max(m.edge, Math.min(m.pos.x, m.width - width - m.edge))
        y: Math.max(m.edge, Math.min(m.pos.y, m.height - height - m.edge))
    }
    Lista {
        id: nested
        visible: !!m.sub
        ehSub: true
        entradas: m.sub ? m.sub.itens : []
        focoL: m.focoSub
        x: Math.max(m.edge, Math.min(m.width - width - m.edge,
               principal.x + principal.width + width + (Tema.desktop ? 8 : 4) <= m.width ? principal.x + principal.width + 2 : principal.x - width - 2))
        y: Math.max(m.edge, Math.min(principal.y + (m.sub ? m.sub.y : 0), m.height - height - m.edge))
    }
}
