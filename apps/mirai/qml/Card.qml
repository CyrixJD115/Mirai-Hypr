import QtQuick

// A frame with a name above it and room around what is in it.
Column {
    id: root
    default property alias content: inside.data
    /// What lies over all of it instead of standing in the column.
    property alias over: frame.content
    property string name: ""
    property real a: 1
    property real pad: 18
    property real gap: 14
    property alias lit: frame.lit
    property alias tone: frame.tone
    readonly property real room: width - pad * 2
    width: parent?.width ?? 0
    spacing: 9
    Words { visible: root.name; leftPadding: 18; caps: true; text: root.name; color: Look.second; opacity: Look.ramp(0.3, 0.8, root.a) }
    Frame {
        id: frame
        a: root.a
        width: parent.width; height: inside.height + root.pad * 2
        Column { id: inside; x: root.pad; y: root.pad; width: parent.width - root.pad * 2; spacing: root.gap }
    }
}
