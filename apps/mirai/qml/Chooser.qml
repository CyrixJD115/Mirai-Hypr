import QtQuick
import QtQuick.Dialogs

// The desktop's dialog for a file or a folder, for one question.
Item {
    id: root
    property string title: ""
    property bool folder: false
    property bool many: false
    property bool save: false
    property url currentFolder
    property var nameFilters: []
    signal ended(var paths)
    function path(u) { return decodeURIComponent(u.toString().replace(/^file:\/\//, "")) }
    Component.onCompleted: (folder ? place : file).open()
    FileDialog {
        id: file
        title: root.title; nameFilters: root.nameFilters
        fileMode: root.save ? FileDialog.SaveFile : root.many ? FileDialog.OpenFiles : FileDialog.OpenFile
        onAccepted: root.ended(selectedFiles.map(root.path))
        onRejected: root.ended([])
        Component.onCompleted: if (root.currentFolder.toString()) currentFolder = root.currentFolder
    }
    FolderDialog {
        id: place
        title: root.title
        onAccepted: root.ended([root.path(selectedFolder)])
        onRejected: root.ended([])
        Component.onCompleted: if (root.currentFolder.toString()) currentFolder = root.currentFolder
    }
}
