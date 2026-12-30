import QtQuick
import "../components"

// Actions are closures over the active window. Filtering never interprets
// input as a command and never runs external programs as a side effect.
Modal {
    id: palette
    titulo: "Find a command or tab"
    codigo: "QUICK ACCESS   /   " + results.length + " MATCHES"
    largura: 672
    onCancelado: fechar()
    property var entries: []
    property alias query: search.text
    readonly property var results: {
        const words = query.toLowerCase().trim().split(/\s+/)
        return entries.filter(e => words.every(word => (e.label + " " + e.detail).toLowerCase().includes(word)))
    }
    function show() {
        const w = Ds.janela, a = arquivos, tab = a.aba
        let list = []
        function add(label, id, action, detail) {
            list.push({label:label, action:action, detail:detail || a.atalhos[id] || ""})
        }
        add("Explorer settings", "settings", w.openSettings)
        add("Edit context menus", "", () => w.menuCustomizer.openFor("file"))
        add("Edit keyboard shortcuts", "", w.abrirAtalhos, "F1")
        if (!opcoes.classic) {
            add("Icons and scrolling", "", w.browserSettings.show, "Themes, thumbnails, wheel and touchpad scroll speed")
            if (tab.selecionados.length === 1) {
                const item = tab.item(tab.indiceDe(tab.selecionados[0]))
                if (item && a.iconKey(item.caminho, item.ehPasta))
                    add(item.ehPasta ? "Change folder icon" : "Change file type icon", "", () => w.iconPicker.show(item))
            }
        }
        add(w.terminalOpen ? "Hide terminal" : "Show terminal", "terminal", w.toggleTerminal)
        add("New terminal session here", "", () => {
            w.terminalOpen = true
            w.terminalPanel.newHere(w.workingDirectory)
        }, w.workingDirectory)
        add(w.terminalMaximized ? "Restore terminal" : "Maximize terminal", "expandTerminal", w.maximizeTerminal)
        w.terminalPanel.sessions.forEach((s, i) => add("Terminal " + (i + 1) + "   " + s.directory, "", () => {
            w.terminalOpen = true
            w.terminalPanel.activate(i)
        }, s.running ? "Shell" : "Exited"))
        add("Open external terminal", "externalTerminal", () => a.abrirTerminal(w.workingDirectory))
        add(w.dividido ? "Close split view" : "Split view", "dividir", a.alternarDivisao)
        if (w.dividido) add("Focus other pane", "otherPane", w.focusOther)
        add("Open a new tab", "novaAba", () => a.novaAba(""))
        add("Duplicate current tab", "", () => a.restoreTab(a.tabState(a.abaAtual)))
        if (a.closedTabs.length) add("Reopen closed tab", "reopenTab", a.reopenTab)
        add("Open a new window", "novaJanela", () => a.novaJanela(tab.caminho))
        add("Toggle hidden files", "ocultos", () => tab.mostrarOcultos = !tab.mostrarOcultos)
        add("Toggle places sidebar", "locais", () => w.locaisVisiveis = !w.locaisVisiveis)
        add("Toggle details panel", "painelLog", () => w.logVisivel = !w.logVisivel)
        add("Show transfer queue", "", w.abrirFila)
        if (!tab.ehLixeira && a.compactadores.zip && tab.selecionados.length) {
            const paths = Array.from(tab.selecionados)
            add("Compress selection to ZIP here", "", () => a.compactar(paths, "", "zip"))
            add("Create archive…", "", () => w.archiveDialog.create(paths), "ZIP · 7z · tar")
            if (paths.every(p => w.isArchive(tab.item(tab.indiceDe(p))))) {
                if (paths.length === 1) add("View archive contents", "previa", () => w.archiveDialog.preview(paths[0]))
                add("Extract here", "", () => w.archiveDialog.extractHere(paths))
                add("Extract into a new folder", "", () => w.archiveDialog.extractNamed(paths))
                add("Extract to…", "", () => w.archiveDialog.extractTo(paths))
            }
        }
        add(a.admin ? "Leave admin mode" : "Turn on admin mode", "admin", w.alternarAdmin)
        const owned = tab.selecionados.length ? Array.from(tab.selecionados) : a.folder(tab) ? [tab.caminho] : []
        if (owned.length) add("Take ownership…", "", () => w.tomarPosse(owned), "Files and folders of root or of an old account")
        add("Show properties", "propriedades", w.propriedades)
        add("Switch to stacks", "visaoPilhas", () => tab.visao = "pilhas")
        add("Switch to list", "visaoLista", () => tab.visao = "lista")
        add("Switch to grid", "visaoGrade", () => tab.visao = "grade")
        add("Switch to racks", "visaoRacks", () => tab.visao = "racks")
        add("Group items by type", "agruparTipos", w.alternarAgruparTipos)
        add("Select by pattern", "selecionarPorPadrao", w.selecionarPorPadrao)
        add("Go to Home", "home", () => tab.irPara("~"))
        add("Show recent files", "", () => tab.irPara("recent:"))
        add("Browse Trash", "", () => tab.irPara("trash:"))
        add("Create a folder", "novaPasta", w.novaPasta)
        add("Copy current folder path", "", () => a.copiarCaminhos([w.workingDirectory]))
        a.abas.forEach((t,i) => add("Tab " + (i+1) + "   " + t.titulo, "", () => a.abaAtual = i, t.caminho))
        entries = list
        query = ""
        abrir()
        listView.currentIndex = 0
        listView.positionViewAtBeginning()
        search.forceActiveFocus()
    }
    function run(index) {
        const result = results[index]
        if (!result) return
        fechar()
        result.action()
    }
    onResultsChanged: if (listView) listView.currentIndex = results.length ? 0 : -1
    Item {
        width: parent.width; height: 40
        Rectangle { anchors.fill: parent; radius: 6; color: Tema.painel; border.color: Tema.destaque }
        Codigo { x: 13; anchors.verticalCenter: parent.verticalCenter; text: ">"; color: Tema.destaque; tamanho: 17 }
        TextInput {
            id: search
            x: 34; width: parent.width - 45; anchors.verticalCenter: parent.verticalCenter
            font.family: Tema.fTexto; font.pixelSize: 15; color: Tema.texto
            clip: true; selectByMouse: true
            Accessible.name: "Search commands and tabs"
            Keys.onEscapePressed: palette.fechar()
            Keys.onDownPressed: listView.incrementCurrentIndex()
            Keys.onUpPressed: listView.decrementCurrentIndex()
            onAccepted: palette.run(listView.currentIndex)
            Text {
                visible: !search.text; font: search.font; color: Tema.texto3
                text: "Search by name, path or shortcut…"
            }
        }
    }
    ListView {
        id: listView
        Rolagem { parent: listView; anchors.fill: parent; z: 2; alvo: listView; passo: 111; showBar: false }
        width: parent.width; height: Math.min(333, Math.floor((palette.height - 278) / 37) * 37)
        clip: true; boundsBehavior: Flickable.StopAtBounds
        model: palette.results
        keyNavigationWraps: true
        highlightMoveDuration: Tema.rapido; highlightMoveVelocity: -1
        highlight: Rectangle { color: Tema.selecao; radius: 4; border.color: Tema.linhaMarca }
        delegate: Item {
            required property int index
            required property var modelData
            width: listView.width; height: 37
            Text {
                textFormat: Text.PlainText; x: 14; width: parent.width * 0.6 - 16; anchors.verticalCenter: parent.verticalCenter
                text: parent.modelData.label; elide: Text.ElideMiddle
                font.family: Tema.fTexto; font.pixelSize: 14
                color: parent.ListView.isCurrentItem ? Tema.destaque : Tema.texto
            }
            Codigo {
                x: parent.width * 0.6; width: parent.width * 0.4 - 12
                anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight
                text: parent.modelData.detail; elide: Text.ElideMiddle; tamanho: 11; color: Tema.texto2
            }
            MouseArea {
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onPositionChanged: listView.currentIndex = parent.index
                onClicked: palette.run(parent.index)
            }
        }
        Leitura { visible: listView.count === 0; anchors.centerIn: parent; text: "No matching commands or tabs." }
    }
    Codigo { text: "↑ ↓   Select       Enter   Run       Esc   Close"; color: Tema.texto2 }
}
