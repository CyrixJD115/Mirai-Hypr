import QtQuick
import "../components"

Modal {
    id: dialog
    largura: 722
    tituloNatural: true
    titulo: viewing ? inputs[0].split("/").pop() : creating ? Ds.t("archive.create") : "Extract archive" + (inputs.length > 1 ? "s" : "")
    codigo: viewing ? "ARCHIVE CONTENTS" : "ARCHIVE   /   " + inputs.length + (inputs.length === 1 ? " ITEM" : " ITEMS")
    onCancelado: fechar()

    property string mode: "create"
    readonly property bool creating: mode === "create"
    readonly property bool viewing: mode === "preview"
    property var inputs: []
    property string format: "zip"
    property string level: "normal"
    property bool named: true
    property alias outputName: filename.texto
    property alias destination: folder.texto
    readonly property var formats: ({ zip: ".zip", "7z": ".7z", targz: ".tar.gz", tarxz: ".tar.xz", tarzst: ".tar.zst", tar: ".tar" })
    readonly property string suffix: formats[format]
    readonly property bool needName: creating || (named && inputs.length === 1)
    readonly property string output: {
        const dir = destination.replace(/\/+$/, "")
        if (!needName) return dir || "/"
        const append = creating && !outputName.toLowerCase().endsWith(suffix)
        return dir + "/" + outputName + (append ? suffix : "")
    }
    readonly property bool valid: destination.startsWith("/") && !destination.split("/").includes("..")
        && (!needName || (outputName.trim() !== "" && ![".", ".."].includes(outputName) && !outputName.includes("/")))

    function prepare(paths, next) {
        stopPreview()
        inputs = Array.from(paths)
        mode = next
        destination = arquivos.archiveParent(inputs[0])
        named = true
        level = "normal"
        format = "zip"
        outputName = creating ? (inputs.length > 1 ? "Archive" : inputs[0].split("/").pop()) : arquivos.archiveBase(inputs[0])
        abrir()
        Qt.callLater(function() { if (aberto && !viewing) (needName ? filename : folder).focar() })
    }
    function create(paths) { prepare(paths, "create") }
    function extractTo(paths) { prepare(paths, "extract") }
    function extractHere(paths) {
        for (const path of paths) arquivos.extrair(path, arquivos.archiveParent(path), "direct")
    }
    function extractNamed(paths) {
        for (const path of paths) arquivos.extrair(path, "")
    }
    function apply() {
        if (!valid || viewing || !aberto) return
        const jobs = creating ? [arquivos.compactar(inputs, output, format, level)]
            : inputs.map(path => {
                const target = named && inputs.length > 1 ? output.replace(/\/$/, "") + "/" + arquivos.archiveBase(path) : output
                return arquivos.extrair(path, target, named ? "named" : "direct")
            })
        if (jobs.some(id => !(id > 0))) Ds.janela.avisar("erro", Ds.t("archive.error"))
        fechar()
    }
    Connections {
        target: arquivos
        function onPastaEscolhida(purpose, path) {
            if (dialog.aberto && purpose === "archiveDirectory" && path) dialog.destination = path
        }
    }

    property var listing: ({})
    property alias query: filter.texto
    property int previewJob: 0
    property string problem: ""
    readonly property var entries: listing.entries || []
    readonly property var matches: !query ? entries : entries.filter(row => row.path.toLowerCase().includes(query.toLowerCase()))
    readonly property bool safe: !previewJob && !problem && entries.length > 0
    function stopPreview() {
        if (previewJob) {
            Native.cancel(previewJob)
            delete arquivos.callbacks[previewJob]
            previewJob = 0
        }
    }
    function preview(path) {
        prepare([path], "preview")
        query = ""
        problem = ""
        listing = {}
        previewJob = arquivos.start("archiveContents", [path], (result, error) => {
            previewJob = 0
            listing = result || {}
            problem = error || (entries.some(e => e.unsafe) ? Ds.t("archive.unsafe") : "")
            members.positionViewAtBeginning()
        })
        Qt.callLater(function() { if (aberto && viewing) filter.focar() })
    }

    component Legend: Codigo { tamanho: 11; color: Tema.secundaria }
    Column {
        width: parent.width; spacing: 10; visible: !dialog.viewing
        Text {
            width: parent.width; elide: Text.ElideMiddle
            textFormat: Text.PlainText; color: Tema.texto2
            font { family: Tema.fTexto; pixelSize: 13 }
            text: dialog.inputs.map(p => p.split("/").pop()).join("   ·   ")
        }
        Row {
            visible: dialog.creating
            spacing: 6
            Repeater {
                model: Object.keys(dialog.formats)
                Chip {
                    required property string modelData
                    texto: dialog.formats[modelData].slice(1).toUpperCase()
                    ativo: dialog.format === modelData
                    onClicado: dialog.format = modelData
                }
            }
        }
        Row {
            visible: !dialog.creating
            spacing: 6
            Chip { texto: "Directly into destination"; ativo: !dialog.named; onClicado: dialog.named = false }
            Chip { texto: dialog.inputs.length === 1 ? "New folder" : "New folder per archive"; ativo: dialog.named; onClicado: dialog.named = true }
        }
        Column {
            width: parent.width; spacing: 4; visible: dialog.needName
            Legend { text: dialog.creating ? "ARCHIVE NAME" : "NEW FOLDER NAME" }
            Campo {
                id: filename
                width: parent.width
                entrada.activeFocusOnTab: true
                onAceito: dialog.apply()
                onCancelado: dialog.fechar()
            }
        }
        Column {
            width: parent.width; spacing: 4
            Legend { text: "DESTINATION" }
            Row {
                width: parent.width; spacing: 8
                Campo {
                    id: folder
                    width: parent.width - browse.width - parent.spacing
                    mono: true
                    entrada.activeFocusOnTab: true
                    onAceito: dialog.apply()
                    onCancelado: dialog.fechar()
                }
                Botao {
                    id: browse
                    text: Ds.t("archive.browse"); height: folder.height; tamanho: 12
                    onClicado: arquivos.escolherPasta(dialog.destination.startsWith("/") ? dialog.destination : "", "archiveDirectory", null)
                }
            }
        }
        Row {
            visible: dialog.creating && dialog.format !== "tar"
            spacing: 7
            Legend { text: "COMPRESSION"; anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: ["fast", "normal", "small"]
                Chip {
                    required property string modelData
                    texto: ({ fast: "Fast", normal: "Balanced", small: "Smallest" })[modelData]
                    ativo: dialog.level === modelData
                    onClicado: dialog.level = modelData
                }
            }
        }
        Codigo {
            width: parent.width; tamanho: 12; elide: Text.ElideMiddle
            color: dialog.valid ? Tema.texto : Tema.alerta
            text: dialog.valid ? "→  " + dialog.output : Ds.t("archive.invalid")
        }
        Leitura { width: parent.width; text: Ds.t("archive.keep"); tamanho: 12 }
    }

    Column {
        visible: dialog.viewing
        width: parent.width; spacing: 8
        Row {
            width: parent.width; spacing: 12
            Legend { id: filterLabel; text: "FILTER"; anchors.verticalCenter: parent.verticalCenter }
            Campo {
                id: filter
                width: parent.width - summary.width - filterLabel.width - 2 * parent.spacing
                dica: Ds.t("archive.filter")
                onCancelado: dialog.fechar()
                onEditado: members.positionViewAtBeginning()
            }
            Legend {
                id: summary
                anchors.verticalCenter: parent.verticalCenter
                text: dialog.listing.packed ? dialog.listing.packed + "  →  " + dialog.listing.unpacked
                    + (dialog.listing.truncated ? "+" : "") : ""
            }
        }
        Item {
            width: parent.width; height: Math.max(90, Math.min(380, dialog.height - 338))
            Chanfro { anchors.fill: parent; preenchimento: Tema.entrada; borda: Tema.linha }
            ListView {
                id: members
                anchors.fill: parent; anchors.margins: 5
                clip: true; boundsBehavior: Flickable.StopAtBounds
                model: dialog.matches
                delegate: Item {
                    required property int index
                    required property var modelData
                    width: members.width; height: 27
                    Rectangle { anchors.fill: parent; visible: index % 2 === 1; color: Tema.painel }
                    Codigo {
                        x: 8; width: 68; anchors.verticalCenter: parent.verticalCenter
                        text: modelData.unsafe ? "UNSAFE" : modelData.kind.toUpperCase()
                        color: modelData.unsafe ? Tema.alerta : modelData.kind === "folder" ? Tema.destaque : Tema.texto2
                    }
                    Text {
                        x: 80; width: parent.width - 192; anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText; elide: Text.ElideMiddle; text: modelData.path
                        font { family: Tema.fTexto; pixelSize: 13 }
                        color: Tema.texto
                    }
                    Codigo {
                        anchors.right: parent.right; anchors.rightMargin: 15; anchors.verticalCenter: parent.verticalCenter
                        text: modelData.kind === "file" ? modelData.size : "—"; color: Tema.texto2; tamanho: 11
                    }
                }
            }
            Rolagem { anchors.fill: members; alvo: members; passo: 81 }
            Leitura {
                visible: !dialog.matches.length
                width: parent.width - 40; anchors.centerIn: parent; horizontalAlignment: Text.AlignHCenter
                text: dialog.previewJob ? Ds.t("archive.loading") : dialog.problem ? "Preview unavailable"
                    : dialog.entries.length ? Ds.t("archive.noMatch") : Ds.t("archive.empty")
            }
        }
        Codigo {
            width: parent.width; elide: Text.ElideRight; tamanho: 11
            color: dialog.problem || dialog.listing.truncated ? Tema.alerta : Tema.texto2
            text: dialog.problem || (dialog.matches.length + " / " + dialog.entries.length + " entries" +
                (dialog.listing.truncated ? "   ·   Partial preview. Extraction includes all entries." : ""))
        }
    }
    acoes: [
        Botao { text: dialog.viewing ? "Close" : Ds.t("conf.cancelar"); tipo: "sutil"; onClicado: dialog.fechar() },
        Botao {
            visible: dialog.viewing; habilitado: dialog.safe
            text: Ds.t("archive.direct")
            onClicado: { dialog.extractHere(dialog.inputs); dialog.fechar() }
        },
        Botao {
            visible: dialog.viewing; habilitado: dialog.safe
            text: "Extract into folder"
            onClicado: { dialog.extractNamed(dialog.inputs); dialog.fechar() }
        },
        Botao {
            text: Ds.t(dialog.viewing ? "archive.choose" : dialog.creating ? "archive.create" : "archive.extract")
            tipo: "primario"; habilitado: dialog.viewing ? dialog.safe : dialog.valid
            onClicado: if (dialog.viewing) dialog.extractTo(dialog.inputs); else dialog.apply()
        }
    ]
}
