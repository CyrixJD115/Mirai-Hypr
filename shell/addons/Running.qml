import QtQuick
import Quickshell

// The add-ons' Main.qml, loaded once each.
Scope {
    Variants {
        model: Addons.running
        Scope {
            id: one
            required property var modelData
            property var item: null
            Component.onCompleted: {
                const c = Qt.createComponent(Addons.source(modelData, "Main.qml"))
                if (c.status === Component.Ready) item = c.createObject(one, { about: modelData })
                else console.warn("add-on", modelData.name + ":", c.errorString())
            }
            Component.onDestruction: item?.destroy()
        }
    }
}
