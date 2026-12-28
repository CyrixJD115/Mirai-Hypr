pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.core
import qs.parts
import qs.modules.common.widgets

GridLayout {
    id: root
    required property var families
    required property string current
    signal chosen(string family)
    Layout.fillWidth: true
    columns: Math.max(1, Math.min(root.families.length, Math.floor(width / 80)))
    Repeater {
        model: root.families
        CodexButton {
            id: family
            required property string modelData
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.preferredHeight: 50
            text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
            selected: root.current === modelData
            accent: ({astra: Theme.violet, sol: Theme.amber, terra: Theme.mint, luna: Theme.peri,
                      opus: Theme.amber, sonnet: Theme.peri, fable: Theme.violet, haiku: Theme.mint})[modelData] ?? Theme.neon
            onClicked: if (!selected) root.chosen(modelData)

            contentItem: Column {
                spacing: 1
                MaterialSymbol {
                    anchors.horizontalCenter: parent.horizontalCenter
                    iconSize: 22
                    text: ({astra: "auto_awesome", sol: "sunny", terra: "public", luna: "bedtime",
                            opus: "asterisk", sonnet: "ink_pen", fable: "auto_stories", haiku: "eco"})[family.modelData] || "neurology"
                    color: family.accent
                }
                Label {
                    width: parent.width
                    text: family.text
                    color: family.selected ? family.accent : Theme.fg
                    font.bold: family.selected
                    track: 0
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
}
