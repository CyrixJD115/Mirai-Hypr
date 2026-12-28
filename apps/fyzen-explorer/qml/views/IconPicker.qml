import QtQuick
import QtQuick.Dialogs
import "../components"

Modal {
    id: sheet
    largura: 634
    titulo: folder ? "Change folder icon" : "Change file type icon"
    codigo: "ICON   /   " + arquivos.activeIcons.toUpperCase()
    onCancelado: fechar()
    property bool folder: false
    property string key: ""
    property string fallback: ""
    property string chosen: ""
    property var options: []
    property string error: ""
    function show(item) {
        folder = item.ehPasta
        key = arquivos.iconKey(item.caminho, folder)
        if (!key) return
        fallback = item.iconeUrl
        chosen = arquivos.iconOverrides[key] || ""
        error = ""
        const folders = ["folder", "folder-documents", "folder-music", "folder-videos", "folder-pictures",
            "folder-download", "folder-publicshare", "folder-templates", "folder-development", "folder-games",
            "folder-favorites", "folder-cloud", "folder-locked", "folder-remote", "folder-projects", "user-home",
            "folder-blue", "folder-green", "folder-orange", "folder-red", "folder-violet", "folder-yellow", "folder-cyan", "folder-grey"]
        const files = ["text-x-generic", "application-pdf", "x-office-document", "x-office-spreadsheet",
            "x-office-presentation", "text-html", "application-json", "text-markdown", "text-x-script",
            "text-x-python", "text-x-rust", "text-x-c++src", "application-zip", "application-x-compressed-tar",
            "image-x-generic", "audio-x-generic", "video-x-generic", "application-x-executable",
            "font-x-generic", "application-x-cd-image", "text-x-log", "application-x-sharedlib", "text-css", "image-svg+xml"]
        options = (folder ? folders : files).filter(name => Native.hasIcon(name))
        abrir()
    }
    function save() { arquivos.assignIcon(key, chosen); fechar() }
    FileDialog {
        id: pickFile
        title: "Choose an icon"
        nameFilters: ["Images (*.png *.svg *.svgz *.webp *.ico *.xpm)"]
        onAccepted: {
            const path = Native.local(selectedFile.toString())
            if (!Native.iconFile(path)) { sheet.error = "Choose a readable local image."; return }
            sheet.error = ""
            sheet.chosen = path
        }
    }
    Row {
        width: parent.width; spacing: 18
        Icone {
            width: 54; height: width; colorir: 0
            fonte: !sheet.chosen ? sheet.fallback : sheet.chosen.startsWith("/") ?
                Native.iconFile(sheet.chosen) || sheet.fallback : "image://icone/" + encodeURIComponent(sheet.chosen)
        }
        Column {
            width: parent.width - 74; spacing: 5; anchors.verticalCenter: parent.verticalCenter
            Text {
                text: sheet.key; textFormat: Text.PlainText; font.family: Tema.fTexto; font.pixelSize: 15
                elide: Text.ElideMiddle; width: parent.width; color: Tema.texto
            }
            Leitura { width: parent.width; tamanho: 12; text: sheet.folder ? "Only this folder in Fyzen" : "All matching extensions in Fyzen" }
        }
    }
    Grid {
        columns: 8; spacing: 6
        Repeater {
            model: sheet.options
            Rectangle {
                id: tile
                required property string modelData
                width: 67; height: 55; radius: 5
                color: sheet.chosen === modelData ? Tema.selecao : hover.hovered ? Tema.hover : Tema.entrada
                border.color: sheet.chosen === modelData ? Tema.destaque : activeFocus ? Tema.secundaria : Tema.linhaMarca
                activeFocusOnTab: true
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData
                Accessible.checked: sheet.chosen === modelData
                Accessible.onPressAction: sheet.chosen = modelData
                Keys.onSpacePressed: sheet.chosen = modelData
                Keys.onReturnPressed: { sheet.chosen = modelData; sheet.save() }
                Icone {
                    anchors.centerIn: parent; width: 39; height: width; colorir: 0
                    fonte: "image://icone/" + encodeURIComponent(tile.modelData)
                    scale: Tema.full && hover.hovered ? 1.1 : 1
                    Behavior on scale { NumberAnimation { duration: Tema.rapido } }
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: sheet.chosen = tile.modelData }
            }
        }
    }
    Leitura {
        width: parent.width; tamanho: 12; color: sheet.error ? Tema.alerta : Tema.texto2
        text: sheet.error || (sheet.chosen ? sheet.chosen.split("/").pop() : "Default icon") + "   ·   Custom images stay at their original location."
    }
    acoes: [
        Botao { text: "Reset"; tamanho: 12; tipo: "sutil"; onClicado: sheet.chosen = "" },
        Botao { text: "Choose image…"; tamanho: 12; onClicado: pickFile.open() },
        Botao { text: "Cancel"; tamanho: 12; onClicado: sheet.fechar() },
        Botao { text: "Save"; tamanho: 12; tipo: "primario"; onClicado: sheet.save() }
    ]
}
