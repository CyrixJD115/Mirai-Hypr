import QtQuick
import QtQuick.Dialogs
import "../components"

Modal {
    id: sheet
    titulo: "Icons & scrolling"
    codigo: "BROWSER   /   " + arquivos.activeIcons.toUpperCase()
    largura: 818
    onCancelado: fechar()
    property var packs: []
    property string message: ""
    readonly property string selected: arquivos.requestedIcons
    readonly property var shown: ["", ...(selected.startsWith("/") ? [selected] : []), ...packs]
        .filter(name => label(name).toLowerCase().includes(search.text.trim().toLowerCase()))
    function label(name) {
        if (!name) return "System  ·  " + Native.systemIcons()
        return name.startsWith("/") ? name.slice(name.lastIndexOf("/") + 1) + "  ·  Local" : name
    }
    function show() {
        packs = Array.from(Native.iconThemes())
        search.text = ""
        message = ""
        abrir()
        search.forceActiveFocus()
        list.currentIndex = Math.max(0, shown.indexOf(selected))
        list.positionViewAtIndex(list.currentIndex, ListView.Contain)
    }
    function choose(name) {
        if (typeof name !== "string") return
        if (name && !Native.useIcons(name)) {
            message = "Choose a folder containing a valid index.theme file."
            return
        }
        message = ""
        if (name === selected) arquivos.refreshIcons()
        else arquivos.customize("iconTheme", name || null)
        list.currentIndex = Math.max(0, shown.indexOf(name))
    }
    FolderDialog {
        id: pickPack
        title: "Choose an icon theme folder containing index.theme"
        onAccepted: { search.text = ""; sheet.choose(Native.local(selectedFolder.toString())) }
    }
    component Caption: Text {
        id: caption
        property string option: ""
        textFormat: Text.PlainText
        font.family: Tema.fTexto; font.pixelSize: 13; color: Tema.texto
        height: 32; width: 116; verticalAlignment: Text.AlignVCenter
        Text {
            visible: caption.option && Object.keys(arquivos.theme.local || {}).includes(caption.option)
            anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter
            text: "↶"; font.pixelSize: 17; color: restore.containsMouse ? Tema.secundaria : Tema.destaque
            MouseArea {
                id: restore
                anchors.fill: parent; anchors.margins: -4
                cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                onClicked: arquivos.customize(caption.option, null)
            }
            DicaTexto { sobre: restore.containsMouse; texto: "Restore default" }
        }
    }
    Row {
        width: parent.width; spacing: 22
        Column {
            spacing: 8; width: 294
            Rectangle {
                width: parent.width; height: 34; radius: 5
                color: Tema.entrada; border.color: search.activeFocus ? Tema.destaque : Tema.linhaMarca
                TextInput {
                    id: search
                    x: 10; width: parent.width - 20; anchors.verticalCenter: parent.verticalCenter
                    clip: true; selectByMouse: true; color: Tema.texto
                    font.family: Tema.fTexto; font.pixelSize: 13
                    Accessible.name: "Find an installed icon theme"
                    onTextChanged: list.currentIndex = 0
                    Keys.onDownPressed: list.incrementCurrentIndex()
                    Keys.onUpPressed: list.decrementCurrentIndex()
                    onAccepted: sheet.choose(sheet.shown[list.currentIndex])
                    Text { visible: !search.text; text: "Find an installed theme…"; font: search.font; color: Tema.texto3 }
                }
            }
            Item {
                width: parent.width; height: 201
                ListView {
                    id: list
                    anchors.fill: parent; clip: true; boundsBehavior: Flickable.StopAtBounds
                    model: sheet.shown
                    highlightMoveDuration: Tema.rapido
                    highlight: Rectangle { color: Tema.selecao; radius: 4 }
                    delegate: Rectangle {
                        id: row
                        required property string modelData
                        required property int index
                        width: list.width - 12; height: 33; radius: 4
                        readonly property bool chosen: modelData === sheet.selected
                        color: hover.hovered ? Tema.hover : "transparent"
                        Text {
                            x: 10; width: row.width - 38; anchors.verticalCenter: parent.verticalCenter
                            text: sheet.label(row.modelData); textFormat: Text.PlainText; elide: Text.ElideMiddle
                            font.family: Tema.fTexto; font.pixelSize: 13; color: row.chosen ? Tema.destaque : Tema.texto
                        }
                        Text { visible: row.chosen; anchors.right: parent.right; anchors.rightMargin: 11; anchors.verticalCenter: parent.verticalCenter; text: "✓"; color: Tema.destaque }
                        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: sheet.choose(row.modelData) }
                    }
                }
                Rolagem { anchors.fill: parent; alvo: list; passo: 99 }
                Caption { visible: !list.count; text: "No matching icon themes"; width: parent.width }
            }
            Row {
                spacing: 8
                Botao { text: "Load theme folder…"; tamanho: 12; width: 177; onClicado: pickPack.open() }
                Botao { text: "Rescan"; tamanho: 12; width: 109; onClicado: { arquivos.refreshIcons(); sheet.show() } }
            }
        }
        Column {
            width: parent.width - 316; spacing: 10
            Rectangle {
                width: parent.width; height: 86; radius: 7
                color: Tema.entrada; border.color: Tema.linhaMarca
                Row {
                    anchors.centerIn: parent; spacing: 18
                    Repeater {
                        model: ["folder", "folder-music", "text-x-generic", "application-pdf", "image-x-generic", "application-zip"]
                        Icone {
                            required property string modelData
                            width: 49; height: width
                            fonte: "image://icone/" + modelData + "?g=" + (modelData.startsWith("folder") ? "folder" : "text-x-generic")
                            cor: Tema.destaque
                        }
                    }
                }
            }
            Row {
                Caption { text: "Files"; option: "fileStyle" }
                SettingsChoice { option: "fileStyle"; labels: ["Hologram", "Original colors"]; values: ["holo", "native"]; unit: 164 }
            }
            Row {
                Caption { text: "Folders"; option: "folderStyle" }
                SettingsChoice { option: "folderStyle"; labels: ["Hologram", "Original colors"]; values: ["holo", "native"]; unit: 164 }
            }
            Row {
                Caption { text: "Thumbnails"; option: "thumbnails" }
                SettingsChoice { option: "thumbnails"; labels: ["Original", "Hologram", "Icons only"]; values: ["color", "holo", "icons"]; unit: 109 }
            }
            Row {
                Caption { text: "Scroll speed" }
                SettingsStepper { option: "scrollSpeed"; min: 0.5; max: 3; increment: 0.25 }
                Item { width: 19; height: 1 }
                Botao { text: "Default"; tipo: "sutil"; tamanho: 11; height: 32; onClicado: arquivos.customize("scrollSpeed", null) }
            }
            Text {
                text: "Adjusts mouse wheel and touchpad distance. Ctrl+wheel zooms."
                textFormat: Text.PlainText; font.family: Tema.fTexto; font.pixelSize: 12; color: Tema.texto2
            }
        }
    }
    Leitura {
        width: parent.width; tamanho: 12
        color: sheet.message ? Tema.alerta : Tema.texto2
        text: sheet.message || (sheet.selected && arquivos.activeIcons !== sheet.selected.split("/").pop()
            ? "This theme is unavailable. Fyzen is using " + arquivos.activeIcons + "."
            : "Local packs stay in their original folder. Right-click a folder or file to override its icon.")
    }
    acoes: [
        Botao { text: "Settings"; tipo: "sutil"; tamanho: 12; onClicado: { sheet.fechar(); Ds.janela.openSettings() } },
        Botao { text: "Done"; tipo: "primario"; tamanho: 12; onClicado: sheet.fechar() }
    ]
}
