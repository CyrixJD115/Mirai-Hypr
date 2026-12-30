import QtQuick
import "../components"

// Only presentation data is saved. The active selection always supplies
// the actual callbacks, submenus, confirmation rules and disabled state.
Modal {
    id: editor
    largura: 790
    titulo: "Customize right-click menus"
    codigo: "FYZEN // CONTEXT"
    onCancelado: fechar()

    property string scope: "file"
    property var draft: ({})
    property var observed: ({ file: [], folder: [], background: [] })
    readonly property var kinds: ["file", "folder", "background"]
    readonly property var templates: ({
        file: ["open", "openWith", "preview", "terminal", "builtinTerminal", "cut", "copy", "paste", "duplicate",
               "copyPath", "copyTo", "moveTo", "copyAcross", "moveAcross", "rename", "link", "trash",
               "delete", "compress", "extractHere", "extractNamed", "extractTo", "email", "services", "undo", "fileIcon", "admin", "properties"],
        folder: ["open", "newTab", "newWindow", "terminal", "builtinTerminal", "cut", "copy", "paste", "duplicate",
                 "copyPath", "copyTo", "moveTo", "copyAcross", "moveAcross", "rename", "link", "trash",
                 "delete", "compress", "email", "services", "undo", "addPlace", "folderIcon", "admin", "properties"],
        background: ["create", "paste", "undo", "selectAll", "invert", "pattern", "hidden", "group",
                     "split", "refresh", "terminal", "builtinTerminal", "newWindow", "admin", "properties"]
    })
    readonly property var names: ({
        open: "menu.abrir", openWith: "menu.abrirCom", preview: "menu.previa", newTab: "menu.novaAba",
        newWindow: "menu.novaJanela", terminal: "menu.terminal", builtinTerminal: "menu.terminalFyzen", cut: "menu.recortar", copy: "menu.copiar",
        paste: "menu.colar", duplicate: "menu.duplicar", copyPath: "menu.copiarCaminho", copyTo: "menu.copiarPara",
        moveTo: "menu.moverPara", copyAcross: "menu.copiarLado", moveAcross: "menu.moverLado",
        rename: "menu.renomear", link: "novo.linkAqui", trash: "menu.lixeira", delete: "menu.apagar",
        compress: "menu.compactar", extractHere: "menu.extrairAqui", extractNamed: "archive.named", extractTo: "menu.extrairPara",
        email: "menu.email", services: "menu.acoes", undo: "desf.rotulo", addPlace: "menu.addLocal",
        admin: "admin.menu", properties: "menu.propriedades", create: "novo.menu", selectAll: "menu.selTudo", invert: "menu.inverter",
        pattern: "menu.selPadrao", hidden: "menu.ocultos", group: "menu.agrupar", split: "menu.dividir",
        refresh: "menu.recarregar"
    })
    readonly property ListModel actions: ListModel {}
    readonly property int selected: list.currentIndex
    readonly property var current: selected >= 0 && selected < actions.count ? actions.get(selected) : null

    function clean(text) {
        return typeof text === "string" ? text.replace(/[\u0000-\u001f\u007f\u202a-\u202e\u2066-\u2069]/g, "").trim().slice(0, 56) : ""
    }
    function service(key) { return typeof key === "string" && key.startsWith("service:") && key.length > 8 }
    function nameOf(key) {
        if (key === "folderIcon") return "Change folder icon…"
        if (key === "fileIcon") return "Change file type icon…"
        return service(key) ? key.slice(8) : Ds.t(names[key])
    }
    function settings(kind) {
        const options = (arquivos.prefs.contextMenus || {})[kind] || {}
        // Native preferences expose QVariantList as a Qt sequence after a restart.
        const ids = value => value && typeof value === "object" && typeof value.slice === "function"
                ? Array.from(value).filter(key => typeof key === "string") : []
        return {
            order: ids(options.order),
            hidden: ids(options.hidden),
            labels: options.labels && typeof options.labels === "object" ? Object.assign({}, options.labels) : {}
        }
    }
    function keysFor(kind, options) {
        const available = templates[kind].slice()
        if (kind !== "background") {
            const savedGroups = options.order.concat(options.hidden, Object.keys(options.labels)).filter(service)
            const groups = Array.from(new Set(observed[kind].concat(savedGroups)))
            available.splice(available.indexOf("services") + 1, 0, ...groups)
        }
        // New features retain their native position until explicitly moved.
        const ordered = Array.from(new Set(options.order.filter(key => available.includes(key))))
        const slots = new Set(ordered)
        let index = 0
        return available.map(key => slots.has(key) ? ordered[index++] : key)
    }
    function prepare(kind, entries) {
        if (!kinds.includes(kind)) return entries
        // A service group is editable when supplied by the desktop. Never
        // reconstruct it from disk or show actions for an incompatible item.
        observed[kind] = entries.map(row => row.key).filter(service)
        const options = settings(kind)
        const keys = keysFor(kind, options)
        const rows = [], boundaries = []
        let separator = false
        for (const row of entries) {
            if (row.sep) { separator = rows.length > 0; continue }
            if (row.key && options.hidden.includes(row.key)) continue
            if (separator) boundaries.push(rows.length)
            separator = false
            const label = row.key && clean(options.labels[row.key])
            if (!label) { rows.push(row); continue }
            // Keep state marks, counts and the reason for an undo visible.
            let suffix = row.texto.endsWith("  ✓") ? "  ✓" : ""
            if (row.key === "undo" && !row.desabilitado) suffix = " · " + row.texto
            if (row.key === "rename" && arquivos.aba.qtdSelecionados > 1) suffix = " · " + arquivos.aba.qtdSelecionados
            rows.push(Object.assign({}, row, { texto: label + suffix, original: row.texto }))
        }
        if (options.order.length) {
            const rank = key => keys.includes(key) ? keys.indexOf(key) : keys.length
            rows.sort((a,b) => rank(a.key) - rank(b.key))
        }
        for (const index of boundaries.reverse()) rows.splice(index, 0, { sep: true })
        return rows
    }

    function openFor(kind) {
        draft = {}
        for (const name of kinds) draft[name] = settings(name)
        switchTo(kinds.includes(kind) ? kind : "file")
        abrir()
        Qt.callLater(focusList)
    }
    function focusList() {
        if (!aberto) return
        list.forceActiveFocus()
        list.positionViewAtIndex(list.currentIndex, ListView.Contain)
    }
    function switchTo(kind) {
        if (!kinds.includes(kind)) return
        scope = kind
        actions.clear()
        const options = draft[kind]
        for (const key of keysFor(kind, options)) {
            actions.append({ actionKey: key, original: nameOf(key), custom: clean(options.labels[key]),
                             shown: !options.hidden.includes(key) })
        }
        list.currentIndex = 0
        list.positionViewAtBeginning()
        focusList()
    }
    function select(index) {
        if (index < 0 || index >= actions.count) return
        list.currentIndex = index
        focusList()
    }
    function toggle(index) {
        if (index < 0 || index >= actions.count) return
        const row = actions.get(index), options = draft[scope]
        options.hidden = options.hidden.filter(key => key !== row.actionKey)
        if (row.shown) options.hidden.push(row.actionKey)
        actions.setProperty(index, "shown", !row.shown)
    }
    function moveBy(distance) {
        const to = selected + distance
        if (selected < 0 || to < 0 || to >= actions.count) return
        actions.move(selected, to, 1)
        const order = []
        for (let i = 0; i < actions.count; i++) order.push(actions.get(i).actionKey)
        draft[scope].order = order
        select(to)
    }
    function rename(text) {
        if (!current) return
        const value = clean(text)
        const labels = draft[scope].labels
        const label = value === current.original ? "" : value
        if (label) labels[current.actionKey] = label
        else delete labels[current.actionKey]
        actions.setProperty(selected, "custom", label)
    }
    function resetMenu() {
        draft[scope] = {order: [], hidden: [], labels: {}}
        switchTo(scope)
    }
    function apply() {
        const saved = {}
        for (const kind of kinds) {
            const rule = draft[kind]
            if (rule.order.length || rule.hidden.length || Object.keys(rule.labels).length)
                saved[kind] = rule
        }
        arquivos.prefs.contextMenus = saved
        arquivos.save()
        fechar()
    }

    Column {
        width: parent.width
        spacing: 12
        Row {
            spacing: 8
            Repeater {
                model: editor.kinds
                Botao {
                    required property string modelData
                    required property int index
                    text: ["Files", "Folders", "Background"][index]
                    tipo: editor.scope === modelData ? "primario" : "secundario"
                    tamanho: 12
                    Accessible.role: Accessible.PageTab
                    Accessible.name: text
                    Accessible.selected: editor.scope === modelData
                    Accessible.onPressAction: clicado()
                    onClicado: editor.switchTo(modelData)
                }
            }
        }
        Item {
            width: parent.width
            // Keep whole rows visible between the two seven-pixel margins.
            height: 14 + 34 * Math.max(7, Math.min(12, Math.floor((editor.height - 306) / 34)))
            Chanfro {
                id: tray
                width: Math.floor(parent.width * 0.55); height: parent.height
                preenchimento: Tema.entrada
                borda: list.activeFocus ? Tema.secundaria : Tema.linha
                Behavior on borda { ColorAnimation { duration: Tema.rapido } }
                ListView {
                    id: list
                    anchors.fill: parent; anchors.margins: 7; anchors.rightMargin: 13
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: editor.actions
                    activeFocusOnTab: true
                    keyNavigationWraps: true
                    Accessible.role: Accessible.List
                    Accessible.name: "Menu actions"
                    Keys.onPressed: (event) => {
                        const ctrl = !!(event.modifiers & Qt.ControlModifier)
                        if (event.key === Qt.Key_Space) editor.toggle(currentIndex)
                        else if (ctrl && event.key === Qt.Key_Up) editor.moveBy(-1)
                        else if (ctrl && event.key === Qt.Key_Down) editor.moveBy(1)
                        else if (event.key === Qt.Key_Home) editor.select(0)
                        else if (event.key === Qt.Key_End) editor.select(count - 1)
                        else if ([Qt.Key_F2, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) nameField.focar()
                        else return
                        event.accepted = true
                    }
                    move: Transition { NumberAnimation { property: "y"; duration: Tema.rapido; easing.type: Easing.OutCubic } }
                    moveDisplaced: Transition { NumberAnimation { property: "y"; duration: Tema.rapido; easing.type: Easing.OutCubic } }
                    delegate: Item {
                        id: choice
                        required property int index
                        required property string original
                        required property string custom
                        required property bool shown
                        width: list.width
                        height: 34
                        readonly property bool selected: ListView.isCurrentItem
                        Accessible.role: Accessible.ListItem
                        Accessible.name: custom || original
                        Accessible.selected: selected
                        Accessible.checkable: true
                        Accessible.checked: shown
                        Accessible.onPressAction: { editor.select(index); editor.toggle(index) }
                        Rectangle {
                            anchors.fill: parent
                            color: choice.selected ? Tema.selecao : hover.hovered ? Tema.hover : "transparent"
                            Behavior on color { ColorAnimation { duration: Tema.micro } }
                        }
                        Rectangle { width: 3; height: parent.height; visible: choice.selected; color: Tema.secundaria }
                        Rectangle {
                            x: 12; width: 17; height: 17
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 3
                            border.color: choice.shown ? Tema.secundaria : Tema.texto3
                            color: choice.shown ? Tema.secundaria : "transparent"
                            Behavior on color { ColorAnimation { duration: Tema.micro } }
                            Text {
                                anchors.centerIn: parent; text: "✓"; color: Tema.escuro
                                font.bold: true; font.pixelSize: 12
                                scale: choice.shown ? 1 : 0
                                Behavior on scale { NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutBack } }
                            }
                        }
                        Text {
                            x: 40; width: parent.width - 84
                            anchors.verticalCenter: parent.verticalCenter
                            textFormat: Text.PlainText; text: choice.custom || choice.original
                            elide: Text.ElideRight
                            font.family: Tema.fTexto; font.pixelSize: 13
                            color: choice.shown ? Tema.texto : Tema.texto3
                            font.strikeout: !choice.shown
                        }
                        Codigo {
                            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                            text: String(choice.index + 1).padStart(2,"0")
                            color: choice.selected ? Tema.secundaria : Tema.texto3
                        }
                        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: (point) => { editor.select(choice.index); if (point.position.x < 38) editor.toggle(choice.index) }
                            onDoubleTapped: (point) => { if (point.position.x >= 38) nameField.focar() }
                        }
                    }
                }
                Rolagem { anchors.fill: parent; anchors.margins: 4; alvo: list; passo: 68 }
            }
            Column {
                anchors.left: tray.right; anchors.leftMargin: 22
                anchors.right: parent.right
                spacing: 11
                Codigo { text: "SELECTED ACTION"; color: Tema.secundaria }
                Text {
                    width: parent.width; elide: Text.ElideMiddle
                    textFormat: Text.PlainText; text: editor.current ? editor.current.original : ""
                    font.family: Tema.fTexto; font.pixelSize: 18; font.weight: Font.DemiBold
                    color: Tema.texto
                }
                Campo {
                    id: nameField
                    width: parent.width; height: 34
                    dica: "Custom label (blank for default)"
                    entrada.maximumLength: 56
                    entrada.activeFocusOnTab: true
                    Component.onCompleted: entrada.Accessible.name = "Custom menu label"
                    onEditado: editor.rename(texto)
                    onAceito: editor.focusList()
                    onCancelado: editor.focusList()
                    Connections {
                        target: editor
                        function onSelectedChanged() { nameField.texto = editor.current ? editor.current.custom : "" }
                        function onCurrentChanged() { nameField.texto = editor.current ? editor.current.custom : "" }
                    }
                }
                Botao {
                    text: editor.current && editor.current.shown ? "Hide action" : "Show action"
                    width: parent.width; tamanho: 12
                    Accessible.role: Accessible.Button
                    Accessible.name: text
                    Accessible.onPressAction: clicado()
                    onClicado: editor.toggle(editor.selected)
                }
                Row {
                    width: parent.width; spacing: 8
                    Repeater {
                        model: [-1, 1]
                        Botao {
                            required property int modelData
                            width: (parent.width - 8) / 2
                            text: modelData < 0 ? "↑  Move up" : "↓  Move down"
                            tamanho: 12
                            habilitado: editor.selected + modelData >= 0 && editor.selected + modelData < editor.actions.count
                            Accessible.role: Accessible.Button
                            Accessible.name: text
                            Accessible.onPressAction: if (habilitado) clicado()
                            onClicado: editor.moveBy(modelData)
                        }
                    }
                }
                Text {
                    width: parent.width
                    color: Tema.texto2; font.family: Tema.fTexto; font.pixelSize: 12
                    wrapMode: Text.Wrap
                    text: "Some actions appear only for compatible items, installed services or split views."
                }
            }
        }
        Codigo { width: parent.width; color: Tema.texto2; text: "↑↓  Select      Ctrl + ↑↓  Move      Space  Show or hide      F2  Edit label" }
    }
    acoes: [
        Botao {
            text: "Reset this menu"; tipo: "sutil"; tamanho: 12
            Accessible.role: Accessible.Button; Accessible.name: text; Accessible.onPressAction: clicado()
            onClicado: editor.resetMenu()
        },
        Botao {
            text: "Cancel"; tamanho: 12
            Accessible.role: Accessible.Button; Accessible.name: text; Accessible.onPressAction: clicado()
            onClicado: editor.fechar()
        },
        Botao {
            text: "Save"; tipo: "primario"; tamanho: 12
            Accessible.role: Accessible.Button; Accessible.name: text; Accessible.onPressAction: clicado()
            onClicado: editor.apply()
        }
    ]
}
