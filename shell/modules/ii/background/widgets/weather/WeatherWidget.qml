import QtQuick
import qs.core
import qs.parts
import qs.services
import qs.modules.ii.background.widgets

// Every weather place on the desktop. Drag it anywhere.
AbstractBackgroundWidget {
    id: root
    configEntryName: "weather"
    implicitWidth: list.implicitWidth; implicitHeight: list.implicitHeight
    Column {
        id: list
        Repeater {
            model: Weather.all
            Column {
                required property var modelData
                required property int index
                WeatherRow { place: modelData; chosen: index === Weather.current; height: 46 }
                Rectangle { width: 330; height: 1; color: Qt.alpha(Theme.steel, 0.4); visible: index < Weather.all.length - 1 }
            }
        }
    }
}
