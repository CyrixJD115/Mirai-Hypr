import QtQuick

// What an add-on's Bar.qml starts from. Give it an implicitWidth. One that also
// looks good in an upright panel sets `upright`, and an implicitHeight for when
// it is `vertical`; others are laid on their side there.
Item {
    property var about: ({})
    property var screen
    property bool vertical: false
    property bool upright: false
    property bool awake: true // false while nobody can see it: rest then
    implicitHeight: 26
    function opt(key) { return Addons.opt(about, key) }
}
