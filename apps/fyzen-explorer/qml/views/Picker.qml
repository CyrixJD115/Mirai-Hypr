import QtQuick
import QtQuick.Window
import "../components"

// A portal request owns this window and a dedicated App controller. Only a
// user action can return files. No path from a requester is ever executed.
Window {
    id: picker
    readonly property var options: pickerOptions
    readonly property bool saving: options.mode === "save"
    readonly property bool batch: options.mode === "saveFiles"
    readonly property bool modalOpen: overwrite.aberto || create.aberto || extras.aberto
    readonly property string action: options.acceptLabel
    readonly property bool canSubmit: !loading && !!folder && (saving ? !!nameField.texto
        : options.directory || files.selected.length > 0 || !!files.highlightedFolder())
    property string folder: ""
    property string message: ""
    property bool hiddenFiles: false
    property var history: []
    property int position: -1
    property int job: 0
    readonly property bool loading: job !== 0
    property var contents: []
    readonly property var rows: {
        const term = search.texto.toLowerCase()
        return term ? contents.filter(it => it.nome.toLowerCase().includes(term)) : contents
    }
    property int filterIndex: options.filterIndex
    property var pending: []
    property var choices: ({})
    readonly property var places: {
        let result = [], seen = new Set()
        for (const group of arquivos.locais) {
            if (group.secao !== "locais" && group.secao !== "dispositivos") continue
            for (const entry of group.itens) {
                const path = entry.caminho
                if (path && path.startsWith("/") && !seen.has(path)) {
                    seen.add(path)
                    result.push({path:path, name:entry.nome || path, icon:entry.icone || "drive-harddisk"})
                }
            }
        }
        if (!seen.has("/")) result.push({path:"/", name:"File system", icon:"drive-harddisk"})
        return result
    }

    title: options.title
    flags: Qt.Dialog | Qt.WindowTitleHint | Qt.WindowCloseButtonHint | Qt.WindowMaximizeButtonHint | Qt.WindowSystemMenuHint
    modality: options.modal ? Qt.WindowModal : Qt.NonModal
    color: Tema.base
    minimumWidth: 736; minimumHeight: 458
    width: Math.max(minimumWidth, Math.min(1010, Screen.width - 90))
    height: Math.max(minimumHeight, Math.min(660, Screen.height - 110))
    Binding { target: Tema; property: "efeitos"; value: picker.contentItem.GraphicsInfo.api !== GraphicsInfo.Software }
    onClosing: chooser.cancel()

    function navigate(input, historyIndex) {
        const next = Native.call("picker.resolve", [input, folder || opcoes.home])
        if (!next || !next.directory) { message = "Choose an accessible folder."; return }
        const dest = next.path
        message = ""
        job = arquivos.start("picker.scan", [dest, {
            ordem:files.order, decrescente:files.reverse, hidden:hiddenFiles,
            directory:options.directory, filter:options.filters[filterIndex] || {}
        }], (result, error) => {
            job = 0
            if (error) {
                message = error
                location.texto = folder
                if (!folder && dest !== opcoes.home) navigate(opcoes.home)
                return
            }
            if (folder !== dest) {
                if (folder) Native.unwatch(folder)
                folder = dest
                Native.watch(folder)
                search.texto = ""
                if (historyIndex === undefined) {
                    history = history.slice(0, position + 1).concat(dest)
                    position = history.length - 1
                } else position = historyIndex
            }
            location.texto = folder
            contents = result
        }, job)
    }
    function reload() { if (folder) navigate(folder) }
    function back(step) {
        const index = position + step
        if (history[index]) navigate(history[index], index)
    }
    function find(text) { search.texto = text; search.entrada.forceActiveFocus(); search.entrada.cursorPosition = text.length }
    function setName(text) { nameField.texto = text }
    function typePath() {
        const path = Native.call("picker.resolve", [location.texto, folder || opcoes.home])
        if (!path) { message = "Enter a local path."; return }
        if (path.directory) { navigate(path.path); files.focusList() }
        else if (!options.directory) finish([path.path])
        else message = "Choose a folder."
    }
    function submit() {
        if (loading || !folder) return
        if (saving) {
            if (!nameField.texto) { nameField.focar(); return }
            const file = Native.call("picker.resolve", [nameField.texto, folder])
            if (!file) { message = "Enter a valid file name."; return }
            if (file.directory) { navigate(file.path); setName(""); return }
            finish([file.path])
        } else if (files.selected.length) finish(files.selected)
        else if (options.directory) finish([folder])
        else if (files.highlightedFolder()) navigate(files.highlightedFolder())
        else message = "Select a file to open."
    }
    function finish(paths, replace) {
        const error = chooser.accept(paths, filterIndex, choices, !!replace)
        if (error === "overwrite") { pending = paths; overwrite.abrir() }
        else if (error) message = error
    }
    function createFolder() {
        const dest = Native.call("picker.mkdir", [folder, newName.texto])
        if (dest) { create.fechar(); navigate(dest); files.focusList() }
    }
    function newFolder() { newName.texto = ""; createError.text = ""; create.abrir(); newName.focar() }
    function dismissDialog() {
        if (overwrite.aberto) overwrite.fechar()
        else if (create.aberto) create.fechar()
        else if (extras.aberto) extras.fechar()
        else { chooser.cancel(); return }
        files.focusList()
    }
    Connections {
        target: Native
        function onChanged(path) { if (path === picker.folder) refresh.restart() }
        function onError(error) { if (create.aberto) createError.text = error; else picker.message = error }
    }
    Timer { id: refresh; interval: 180; onTriggered: if (!picker.loading) picker.reload() }
    Component.onCompleted: {
        Ds.janela = picker
        const values = Object.create(null)
        for (const c of options.choices) values[c.id] = c.selected
        choices = values
        navigate(options.currentFolder)
        if (saving) {
            setName(options.currentName)
            nameField.focar()
            const dot = nameField.texto.lastIndexOf(".")
            if (dot > 0) nameField.entrada.select(0, dot)
        } else files.focusList()
    }
    Shortcut { sequence: "Ctrl+L"; enabled: !picker.modalOpen; onActivated: location.focar() }
    Shortcut { sequence: "Ctrl+F"; enabled: !picker.modalOpen; onActivated: search.focar() }
    Shortcut { sequence: "Ctrl+H"; enabled: !picker.modalOpen; onActivated: hidden.toggle() }
    Shortcut { sequence: "F5"; enabled: !picker.modalOpen; onActivated: picker.reload() }
    Shortcut { sequence: "Alt+Left"; enabled: !picker.modalOpen; onActivated: picker.back(-1) }
    Shortcut { sequence: "Alt+Right"; enabled: !picker.modalOpen; onActivated: picker.back(1) }
    Shortcut { sequence: "Alt+Up"; enabled: !picker.modalOpen; onActivated: picker.navigate("..") }
    Shortcut { sequence: "Alt+Home"; enabled: !picker.modalOpen; onActivated: picker.navigate(opcoes.home) }
    Shortcut { sequence: "Ctrl+Shift+N"; enabled: !picker.modalOpen; onActivated: picker.newFolder() }
    Shortcut { sequences: ["Ctrl+Return", "Ctrl+Enter"]; enabled: !picker.modalOpen; onActivated: picker.submit() }
    Shortcut { sequence: "Escape"; onActivated: picker.dismissDialog() }

    component Caption: Text {
        textFormat: Text.PlainText; font.family: Tema.fTexto; font.pixelSize: 13
        verticalAlignment: Text.AlignVCenter; color: Tema.texto; elide: Text.ElideRight
    }
    component Tool: Botao {
        property string hint
        width: 34; height: 32; tamanho: 14
        Accessible.name: hint
        DicaTexto { texto: parent.hint; sobre: parent._hover }
    }
    Item {
        anchors.fill: parent; anchors.margins: 9
        DenFrame { focusLight: 0.65 }
        Row {
            x: 14; y: 13; spacing: 14
            Text {
                text: "FYZEN"; font.family: Tema.fIdentidade; font.bold: true; font.letterSpacing: 2
                font.pixelSize: 14; color: Tema.destaque; height: 21; verticalAlignment: Text.AlignVCenter
            }
            Rectangle { color: Tema.linhaMarca; width: 1; height: 20 }
            Caption { text: picker.title; width: picker.width - 388; height: 21; font.pixelSize: 15; font.bold: true }
        }
        Codigo {
            anchors.right: parent.right; anchors.rightMargin: 14; y: 15
            text: picker.options.appId || (picker.options.directory ? "FOLDERS" : picker.saving ? "SAVE" : picker.options.multiple ? "MULTIPLE FILES" : "OPEN")
            width: 228; horizontalAlignment: Text.AlignRight; elide: Text.ElideLeft; tamanho: 11; color: Tema.secundaria
        }
        Rectangle { y: 42; width: parent.width; height: 1; color: Tema.linhaMarca }
        Row {
            id: tools; x: 12; y: 54; width: parent.width - 24; spacing: 6; z: 3
            Tool { icone: "←"; hint: "Back · Alt+Left"; habilitado: picker.position > 0; onClicado: picker.back(-1) }
            Tool { icone: "→"; hint: "Forward · Alt+Right"; habilitado: picker.position + 1 < picker.history.length; onClicado: picker.back(1) }
            Tool { icone: "↑"; hint: "Up · Alt+Up"; habilitado: picker.folder !== "/"; onClicado: picker.navigate("..") }
            Campo {
                id: location; width: tools.width - search.width - 236; height: 32; mono: true
                dica: "Location · Ctrl+L"
                onAceito: picker.typePath()
                onCancelado: { texto = picker.folder; files.focusList() }
            }
            Campo {
                id: search; width: Math.min(202, tools.width * 0.23); height: 32
                dica: "Search folder · Ctrl+F"
                onAceito: { files.focusList(); if (picker.rows.length) files.choose(0,0) }
                onCancelado: { texto = ""; files.focusList() }
            }
            Botao { text: "New folder"; width: 104; height: 32; tamanho: 11; onClicado: picker.newFolder() }
        }
        Item {
            id: body; x: 12; y: 98; width: parent.width - 24; height: footer.y - y - 11
            Rectangle {
                id: sidebar; width: Math.min(190, parent.width * 0.22); height: parent.height
                color: Tema.alfa(Tema.painel, 0.65); border.color: Tema.linha
                Rotulo { x: 10; y: 8; tamanho: 12; text: "Places"; color: Tema.destaque }
                ListView {
                    id: placesList; x: 4; y: 32; width: parent.width - 8; height: parent.height - y - 4
                    clip: true; boundsBehavior: Flickable.StopAtBounds; model: picker.places
                    delegate: Rectangle {
                        id: place
                        required property var modelData
                        readonly property bool current: modelData.path === picker.folder
                        width: placesList.width; height: 35
                        color: current ? Tema.selecao : placeHit.containsMouse ? Tema.hover : "transparent"
                        Icone {
                            x: 8; y: 8; width: 19; height: 19; folder: true
                            fonte: "image://icone/" + encodeURIComponent(place.modelData.icon) + "?g=folder"
                            cor: place.current ? Tema.destaque : Tema.secundaria
                        }
                        Caption {
                            x: 35; height: parent.height; width: parent.width - 42
                            color: place.current ? Tema.destaque : Tema.texto
                            text: place.modelData.name === "HOME" ? "Home" : place.modelData.name
                        }
                        MouseArea {
                            id: placeHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { picker.navigate(place.modelData.path); files.focusList() }
                        }
                    }
                }
                Rolagem { anchors.fill: placesList; alvo: placesList; passo: 105 }
            }
            PickerList {
                id: files; x: sidebar.width + 10; width: parent.width - x; height: parent.height
                dialog: picker
            }
        }
        Item {
            id: footer; x: 12; width: parent.width - 24
            anchors.bottom: parent.bottom; anchors.bottomMargin: 14; height: 74
            Caption {
                width: parent.width - 164; height: 24; font.pixelSize: 12
                color: picker.message ? Tema.alerta : Tema.texto2
                text: picker.message || (picker.loading ? "Reading folder…"
                    : picker.batch ? picker.options.files.length + " files   ·   " + picker.options.files.join(", ")
                    : files.selected.length > 1 ? files.selected.length + " selected"
                    : files.selected.length ? files.selected[0]
                    : picker.options.directory ? "Choose this folder or select a subfolder."
                    : picker.rows.length + " items" + (picker.options.multiple ? "   ·   Ctrl+click to select more than one" : ""))
                elide: Text.ElideMiddle
            }
            Marcador {
                id: hidden; anchors.right: parent.right; y: 2; texto: "Show hidden files"
                function toggle() { marcado = !marcado; alternado(marcado) }
                onAlternado: novo => { picker.hiddenFiles = novo; picker.reload() }
            }
            Row {
                id: actions; spacing: 9; width: parent.width; anchors.bottom: parent.bottom
                readonly property int room: width - accept.width - 119 - (more.visible ? more.width + 9 : 0)
                Campo {
                    id: nameField; visible: picker.saving; width: actions.room - (formats.visible ? formats.width + 9 : 0)
                    height: 34; dica: "File name"
                    onAceito: picker.submit()
                    onCancelado: picker.dismissDialog()
                    onEditado: picker.message = ""
                }
                PickerCombo {
                    id: formats; visible: picker.options.filters.length > 0
                    width: picker.saving ? Math.min(actions.room * 0.46, 230) : Math.min(actions.room, 336)
                    model: picker.options.filters.map(f => f.name)
                    currentIndex: picker.filterIndex
                    Accessible.name: "File type"
                    onActivated: index => { picker.filterIndex = index; picker.reload() }
                }
                Item { visible: !picker.saving; width: actions.room - (formats.visible ? formats.width + 9 : 0); height: 1 }
                Botao { id: more; visible: picker.options.choices.length > 0; text: "Options…"; tamanho: 11; width: 94; onClicado: extras.abrir() }
                Botao { text: "Cancel"; tamanho: 12; width: 101; onClicado: chooser.cancel() }
                Botao {
                    id: accept; tipo: "primario"; tamanho: 12
                    text: picker.action.length > 19 ? picker.action.slice(0,18) + "…" : picker.action
                    width: Math.max(116, implicitWidth); habilitado: picker.canSubmit
                    onClicado: picker.submit()
                }
            }
        }
    }

    Modal {
        id: overwrite; titulo: "Replace file?"; codigo: "SAVE"; cor: Tema.alerta; focoInicial: "accept"
        onCancelado: picker.dismissDialog()
        Caption {
            width: parent.width; text: picker.pending[0] || ""; elide: Text.ElideMiddle; font.bold: true
        }
        Caption { width: parent.width; text: "Saving will replace the existing file." }
        acoes: [
            Botao { text: "Cancel"; onClicado: picker.dismissDialog() },
            Botao { text: "Replace"; tipo: "primario"; cor: Tema.alerta; onClicado: { overwrite.fechar(); picker.finish(picker.pending, true) } }
        ]
    }
    Modal {
        id: create; titulo: "New folder"; codigo: "CREATE"
        onCancelado: picker.dismissDialog()
        Campo { id: newName; width: parent.width; dica: "Folder name"; onAceito: picker.createFolder(); onCancelado: picker.dismissDialog() }
        Caption { id: createError; width: parent.width; visible: !!text; color: Tema.alerta }
        acoes: [
            Botao { text: "Cancel"; onClicado: picker.dismissDialog() },
            Botao { text: "Create"; tipo: "primario"; habilitado: !!newName.texto; onClicado: picker.createFolder() }
        ]
    }
    Modal {
        id: extras; titulo: "Options"; codigo: "FILE DIALOG"
        onCancelado: picker.dismissDialog()
        Flickable {
            id: extraList; width: parent.width; height: Math.min(248, contentHeight)
            clip: true; contentHeight: fields.height; boundsBehavior: Flickable.StopAtBounds
            Column {
                id: fields; width: parent.width; spacing: 7
                Repeater {
                    model: picker.options.choices
                    Row {
                        id: field; required property var modelData
                        readonly property var values: modelData.options.length ? modelData.options
                            : [{id:"false",label:"Off"},{id:"true",label:"On"}]
                        width: fields.width; spacing: 8
                        Caption { text: field.modelData.label; width: 198; height: 34 }
                        PickerCombo {
                            width: field.width - 218; model: field.values.map(v => v.label)
                            currentIndex: field.values.findIndex(v => v.id === field.modelData.selected)
                            onActivated: index => picker.choices[field.modelData.id] = field.values[index].id
                        }
                    }
                }
            }
            Rolagem { parent: extraList; anchors.fill: parent; alvo: extraList; passo: 82 }
        }
        acoes: [Botao { text: "Done"; tipo: "primario"; onClicado: picker.dismissDialog() }]
    }
}
