import QtQuick
import qs.core
import qs.parts

Row {
    id: choices
    required property string setting
    required property var options
    spacing: 4
    width: parent.width
    Repeater {
        model: choices.options
        Toggle {
            required property var modelData
            width: (choices.width + 4) / choices.options.length - 4
            symbol: modelData[1]; text: modelData[2]
            on: Settings.o[choices.setting] === modelData[0]
            onClicked: Settings.o[choices.setting] = modelData[0]
        }
    }
}
