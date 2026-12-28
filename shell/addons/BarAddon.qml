import QtQuick

// What an add-on's Bar.qml starts from. Give it an implicitWidth.
Item {
    property var about: ({})
    property var screen
    implicitHeight: 26
    function opt(key) { return Addons.opt(about, key) }
}
