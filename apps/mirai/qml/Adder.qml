import QtQuick
import Rt

// Everything a panel can hold, by what it is for.
Column {
    id: root
    property var page
    spacing: 10
    readonly property var all: page.catalog?.parts ?? []
    readonly property string words: find.input.text.trim().toLowerCase()
    function fits(k) { return !words || [k.title, k.name, k.help, k.category, ...(k.keywords ?? [])].join(" ").toLowerCase().includes(words) }
    // After the chosen part, or at the end.
    function put(kind) {
        const at = page.home.parts.findIndex(q => q.key === page.o.picked);
        page.win.panel({ do: "insert", panel: page.home.key, kind: kind, place: at < 0 ? null : at + 1 });
    }
    Entry { id: find; objectName: "find part"; width: Math.min(260, parent.width); live: true; hint: "clock, song, usage…"; Component.onCompleted: input.forceActiveFocus(); input.onAccepted: { const first = root.all.find(k => root.fits(k)); if (first) root.put(first.name) } }
    Repeater {
        model: [...new Set(root.all.map(k => k.category))]
        Fold {
            id: group
            required property string modelData
            readonly property var mine: root.all.filter(k => k.category === modelData)
            shown: mine.some(k => root.fits(k))
            Row {
                width: parent.width
                Words { width: 90; topPadding: 9; text: group.modelData; color: Look.dim; font.pixelSize: 11 }
                Flow {
                    width: parent.width - 90; spacing: 4
                    Repeater {
                        model: group.mine
                        Press {
                            required property var modelData
                            objectName: "add " + modelData.name
                            symbol: modelData.symbol; words: modelData.title; hint: modelData.help
                            opacity: root.fits(modelData) ? 1 : 0.25
                            Behavior on opacity { NumberAnimation { duration: Look.quick } }
                            onClicked: root.put(modelData.name)
                        }
                    }
                }
            }
        }
    }
}
