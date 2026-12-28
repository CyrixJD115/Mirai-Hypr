import QtQuick
import "../components"

// Render file details beside the preview selected by MIME type.
Modal {
    id: mp
    property string caminho: ""
    property var det: ({})
    property var pv: ({})
    property real zoom: 0
    largura: 1180
    focoInicial: "principal"; tituloNatural: true
    titulo: det.nome || ""
    readonly property var previewNames: ({
        imagem: "IMAGE", video: "VIDEO", audio: "AUDIO", pdf: "PDF", codigo: "CODE",
        texto: "TEXT", hex: "HEX", pasta: "FOLDER", outro: "FILE"
    })
    codigo: "BD_" + (det.codigo || "0x000000").slice(2) + "_0000000" + (det.codigo || "121").slice(-3)
    cor: Tema.destaque
    onCancelado: fechar()
    signal vizinho(int d)

    function mostrar(c) {
        caminho = c
        det = arquivos.detalhes(c)
        pv = arquivos.previa(c)
        zoom = 0
        if (!aberto) abrir()
        const ehMidia = pv.tipo === "video" || pv.tipo === "audio"
        if (ehMidia) midia.active = true
        if (midia.item) {
            if (midia.item.source != "") midia.item.parar()
            midia.item.source = ehMidia ? pv.url : ""
        }
    }
    onAbertoChanged: if (!aberto && midia.item) { midia.item.parar(); midia.item.source = "" }
    function espaco() {
        if ((pv.tipo === "video" || pv.tipo === "audio") && midia.item) midia.item.alternar()
        else fechar()
    }

    readonly property real alturaCorpo: Math.min(560, (parent ? parent.height : 800) - 260)

    Row {
        width: parent.width; height: mp.alturaCorpo
        spacing: 20

        Item {
            id: dados
            width: 330; height: parent.height
            Chanfro { anchors.fill: parent; corte: 8; preenchimento: Tema.alfa(Tema.fundo, 0.5); borda: Tema.alfa(Tema.destaque, 0.4) }
            Codigo { x: 12; y: 10; text: "BD_" + (mp.det.codigo || "").slice(2) + "A_000000000121"; tamanho: 9; color: Tema.destaque }
            Column {
                x: 12; y: 32; width: parent.width - 24
                spacing: 5
                Repeater {
                    model: Ds.linhasDe(mp.det)
                    Item {
                        required property var modelData
                        required property int index
                        width: parent.width; height: Math.max(vt.implicitHeight, 16)
                        Text { textFormat: Text.PlainText; width: 112; text: modelData.rotulo; font.family: Tema.fMono; font.pixelSize: 10; color: Tema.texto3; elide: Text.ElideRight }
                        Text { textFormat: Text.PlainText; id: vt; x: 116; width: parent.width - 116; text: modelData.valor; wrapMode: Text.WrapAnywhere; font.family: Tema.fTexto; font.pixelSize: 12; color: Tema.texto }
                    }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; anchors.bottomMargin: 26; x: 12; width: parent.width - 24; height: 2; color: Tema.destaque }
            Codigo { anchors.bottom: parent.bottom; anchors.bottomMargin: 8; x: 12; text: "SYS.CLASS OFFICERS ARE ALLOWED TO MANIPULATE // " + (mp.previewNames[mp.pv.tipo] || ""); tamanho: 8 }
        }

        Item {
            id: area
            width: parent.width - dados.width - 20; height: parent.height
            clip: true
            Chanfro { anchors.fill: parent; corte: 8; preenchimento: Tema.alfa(Tema.fundo, 0.7); borda: Tema.alfa(Tema.destaque, 0.4) }

            Flickable {
                id: fi
                visible: mp.pv.tipo === "imagem"
                anchors.fill: parent; anchors.margins: 8
                contentWidth: Math.max(width, img.width); contentHeight: Math.max(height, img.height)
                clip: true
                Image {
                    id: img
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Tema.padrao } }
                    source: mp.pv.tipo === "imagem" ? mp.pv.url : ""
                    asynchronous: true
                    readonly property real fit: Math.min(fi.width / Math.max(1, sourceSize.width), fi.height / Math.max(1, sourceSize.height), 1)
                    readonly property real esc: mp.zoom > 0 ? mp.zoom : fit
                    width: sourceSize.width * esc; height: sourceSize.height * esc
                    x: Math.max(0, (fi.width - width) / 2); y: Math.max(0, (fi.height - height) / 2)
                    smooth: true
                }
                MouseArea {
                    anchors.fill: parent
                    onWheel: (w) => {
                        const ticks = Ds.usePixelDelta(w) ? w.pixelDelta.y / 80 : w.angleDelta.y / 120
                        if (ticks) mp.zoom = Math.max(0.05, Math.min(8, (mp.zoom || img.fit) * Math.pow(1.2, ticks)))
                    }
                }
            }
            Codigo {
                visible: mp.pv.tipo === "imagem"
                anchors.right: parent.right; anchors.rightMargin: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 8
                text: Ds.t("prev.dim", { l: mp.pv.largura || 0, a: mp.pv.altura || 0 }) + " · " + Math.round((mp.zoom > 0 ? mp.zoom : img.fit) * 100) + "%  [1] 1:1"
                tamanho: 9; color: Tema.texto2
            }

            ListView {
                id: textPreview
                Rolagem { parent: textPreview; anchors.fill: parent; z: 2; alvo: textPreview; passo: 80 }
                visible: mp.pv.tipo === "texto" || mp.pv.tipo === "codigo"
                anchors.fill: parent; anchors.margins: 10
                clip: true
                model: visible ? (mp.pv.texto || "").split("\n") : []
                boundsBehavior: Flickable.StopAtBounds
                delegate: Row {
                    required property int index
                    required property string modelData
                    spacing: 10
                    Text { textFormat: Text.PlainText; width: 40; horizontalAlignment: Text.AlignRight; text: index + 1; font.family: Tema.fMono; font.pixelSize: 11; color: Tema.texto3 }
                    Text {
                        textFormat: Text.PlainText
                        text: modelData.length ? modelData : " "
                        font.family: Tema.fMono; font.pixelSize: 12
                        color: mp.pv.linguagem && /^\s*(#|\/\/)/.test(modelData) ? Tema.texto3 : Tema.texto
                    }
                }
                footer: Text { textFormat: Text.PlainText; visible: !!mp.pv.truncado; text: Ds.t("prev.truncado"); font.family: Tema.fMono; font.pixelSize: 11; color: Tema.alerta }
            }

            Loader {
                id: midia
                anchors.fill: parent
                active: false
                source: "PrevMidia.qml"
                onLoaded: item.modal = mp
            }

            Column {
                visible: mp.pv.tipo === "pdf"
                anchors.centerIn: parent
                spacing: 14
                Image { id: miniPdf; source: mp.pv.miniatura || ""; sourceSize.height: 360; visible: status === Image.Ready && implicitWidth > 1; anchors.horizontalCenter: parent.horizontalCenter }
                CelulaLosango { visible: !miniPdf.visible; width: 140; height: 160; rotulo: "PDF"; anchors.horizontalCenter: parent.horizontalCenter }
                Botao { text: Ds.t("modal.abrir"); icone: "↗"; tipo: "primario"; anchors.horizontalCenter: parent.horizontalCenter; onClicado: arquivos.abrir(mp.caminho) }
            }

            Flickable {
                id: hexPreview
                Rolagem { parent: hexPreview; anchors.fill: parent; z: 2; alvo: hexPreview; passo: 92 }
                visible: mp.pv.tipo === "hex"
                anchors.fill: parent; anchors.margins: 12
                contentHeight: hexCol.implicitHeight; clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: hexCol
                    spacing: 3
                    Repeater {
                        model: mp.pv.tipo === "hex" ? mp.pv.hex : []
                        Row {
                            required property var modelData
                            spacing: 3
                            Text { textFormat: Text.PlainText; width: 70; text: modelData.offset; font.family: Tema.fMono; font.pixelSize: 10; color: Tema.texto3; anchors.verticalCenter: parent.verticalCenter }
                            Repeater {
                                model: modelData.bytes
                                Item {
                                    required property int modelData
                                    width: 26; height: 20
                                    Chanfro { anchors.fill: parent; corte: 4; preenchimento: Tema.alfa(Tema.destaque, modelData === 0 ? 0.04 : 0.1); borda: Tema.alfa(Tema.destaque, 0.35) }
                                    Rectangle { visible: modelData === 0; anchors.centerIn: parent; width: 6; height: 6; rotation: 45; color: "transparent"; border.color: Tema.destaque }
                                    Text { textFormat: Text.PlainText; visible: modelData !== 0; anchors.centerIn: parent; text: modelData.toString(16).toUpperCase().padStart(2, "0"); font.family: Tema.fMono; font.pixelSize: 10; color: Tema.texto }
                                }
                            }
                            Text { textFormat: Text.PlainText; text: modelData.ascii; font.family: Tema.fMono; font.pixelSize: 11; color: Tema.texto2; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                }
            }

            Column {
                visible: mp.pv.tipo === "pasta"
                x: 18; y: 14
                width: parent.width - 36
                spacing: 10
                Row {
                    spacing: 12
                    Rotulo { text: "BD_" + (mp.det.codigo || "").slice(2) + "_" + String((mp.pv.amostra || []).length).padStart(9, "0"); tamanho: 15; color: Tema.destaque }
                    Codigo { anchors.verticalCenter: parent.verticalCenter; text: Ds.t("prev.amostra", { n: (mp.pv.amostra || []).length }); tamanho: 9 }
                }
                Grid {
                    columns: 4; spacing: 8
                    Repeater {
                        model: mp.pv.tipo === "pasta" ? mp.pv.amostra : []
                        CelulaLosango {
                            required property var modelData
                            width: (area.width - 36 - 24) / 4; height: Math.min(110, (mp.alturaCorpo - 70) / 3 - 8)
                            rotulo: modelData.nome
                            aceso: modelData.ehPasta
                            icone: "image://icone/" + modelData.icone
                        }
                    }
                }
            }

            Text {
                textFormat: Text.PlainText
                visible: ["imagem", "texto", "codigo", "video", "audio", "pdf", "hex", "pasta"].indexOf(mp.pv.tipo) < 0
                anchors.centerIn: parent
                text: Ds.t("prev.semPrevia"); font.family: Tema.fTexto; font.pixelSize: 14; color: Tema.texto3
            }
        }
    }
    acoes: [
        Botao { text: "◂"; tipo: "sutil"; tamanho: 12; onClicado: mp.vizinho(-1) },
        Botao { text: "▸"; tipo: "sutil"; tamanho: 12; onClicado: mp.vizinho(1) },
        Botao { text: Ds.t("modal.abrir"); icone: "↗"; tipo: "secundario"; tamanho: 12; onClicado: arquivos.abrir(mp.caminho) },
        Botao { text: Ds.t("modal.fechar"); tipo: "primario"; tamanho: 12; onClicado: mp.fechar() }
    ]
}
