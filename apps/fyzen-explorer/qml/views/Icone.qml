import QtQuick
import QtQuick.Effects
import "../components"

// Make the theme revision part of the provider URL. Qt Quick caches by URL,
// so changing QIcon's theme alone would leave old pixmaps on visible rows.
Item {
    id: i
    property string fonte: ""
    property string path: ""
    property bool folder: fonte.includes("g=folder") || fonte.startsWith("image://icone/folder")
    readonly property string assigned: path ? (arquivos.iconOverrides[arquivos.iconKey(path, folder)] || "") : ""
    readonly property bool original: !!assigned || (folder ? arquivos.profile.folderStyle : arquivos.profile.fileStyle) === "native"
    readonly property real tint: original ? 0 : colorir
    readonly property string resolved: {
        if (assigned.startsWith("/")) return Native.iconFile(assigned) || fonte
        const url = assigned ? "image://icone/" + encodeURIComponent(assigned) + "?g=" + (folder ? "folder" : "text-x-generic") : fonte
        return url.startsWith("image://icone/") ? url + (url.includes("?") ? "&" : "?") + "v=" + arquivos.iconRevision : url
    }
    property color cor: Tema.texto2
    property real nitidez: 1
    property real colorir: 1
    property real brilho: 0.1
    Image {
        id: img
        anchors.fill: parent
        source: i.resolved
        fillMode: Image.PreserveAspectFit
        sourceSize: Qt.size(i.width * 2, i.height * 2)
        visible: !Tema.efeitos || i.tint <= 0
        opacity: (i.tint <= 0 ? 1 : 0.7) * i.nitidez
    }
    MultiEffect {
        anchors.fill: parent
        source: img
        visible: Tema.efeitos && img.status === Image.Ready && i.tint > 0
        colorization: i.tint
        colorizationColor: i.cor
        brightness: i.brilho
        opacity: i.nitidez
    }
}
