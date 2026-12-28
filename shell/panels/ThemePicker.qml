pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import Quickshell
import qs.core
import qs.parts

LazyLoader {
    id: loader
    readonly property string wanted: Ui.themes
    onWantedChanged: if (wanted) at = wanted
    property string at: ""     // keep the screen until the panel has folded
    active: Ui.themes !== "" || at !== ""
    Floating {
        id: root
        screen: Quickshell.screens.find(s => s.name === loader.at) ?? null
        shown: Ui.themes !== ""
        onFolded: loader.at = ""
        implicitWidth: Math.min(1040, (screen?.width || 1080) - 32)
        implicitHeight: Math.min(676, (screen?.height || 750) - 64)
        onDismissed: Ui.close()
        Component.onCompleted: {
            Theme.refresh()
            Qt.callLater(() => packs.forceActiveFocus())
        }
        readonly property bool compact: height < 580 || width < 650
        readonly property int margin: compact ? 16 : 26
        readonly property int gap: compact ? 8 : 14
        readonly property var offered: Theme.packs.filter(p => !p.auto)
        readonly property var pictures: Theme.pack?.wallpapers ?? []

        Column {
            anchors { fill: parent; margins: root.margin }
            spacing: root.gap
            Row {
                id: header
                width: parent.width; height: root.compact ? 27 : 34
                spacing: 12
                Image {
                    width: parent.height; height: width; source: Theme.logo
                    sourceSize: Qt.size(72, 72)
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "THEMES"; font.pixelSize: 15; track: 3; color: Theme.fg
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.offered.length; color: Theme.neon
                }
            }
            GridView {
                id: packs
                width: parent.width
                height: parent.height - header.height - caption.height - strip.height - 3 * root.gap
                focus: true; clip: true; activeFocusOnTab: true
                readonly property int columns: Math.max(1, Math.min(4, Math.floor(width / 214)))
                cellWidth: Math.floor(width / columns)
                cellHeight: Math.max(140, Math.floor(height / 2))
                model: root.offered
                currentIndex: Math.max(0, root.offered.findIndex(p => p.name === Settings.o.theme))
                boundsBehavior: Flickable.StopAtBounds
                Controls.ScrollBar.vertical: Controls.ScrollBar { policy: packs.contentHeight > packs.height ? Controls.ScrollBar.AlwaysOn : Controls.ScrollBar.AlwaysOff }
                Keys.onTabPressed: if (strip.count) strip.forceActiveFocus()
                Keys.onBacktabPressed: if (strip.count) strip.forceActiveFocus()
                function select() { if (currentItem) Theme.use(currentItem.modelData.name) }
                Keys.onReturnPressed: select()
                Keys.onEnterPressed: select()
                Keys.onSpacePressed: select()

                delegate: Item {
                    id: card
                    required property var modelData
                    required property int index
                    readonly property bool active: modelData.name === Theme.pack?.name
                    readonly property bool hot: hover.hovered || (packs.activeFocus && GridView.isCurrentItem)
                    width: packs.cellWidth; height: packs.cellHeight
                    Accessible.name: modelData.title
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: active
                    Accessible.onPressAction: Theme.use(modelData.name)
                    Rectangle {
                        anchors { fill: parent; margins: 5 }
                        radius: 13; color: card.modelData.colors.background
                        border.width: card.active || card.hot ? 2 : 1
                        border.color: card.active ? card.modelData.colors.accent : card.hot ? Theme.fg : Qt.alpha(Theme.steel, 0.7)
                        Image {
                            id: cover
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 7 }
                            height: parent.height - 62; clip: true
                            source: Theme.fileUrl(card.modelData.wallpaper)
                            sourceSize.width: 512; fillMode: Image.PreserveAspectCrop; asynchronous: true
                        }
                        Row {
                            visible: !card.modelData.wallpaper
                            anchors.fill: cover
                            Repeater {
                                model: ["accent", "blue", "magenta", "red", "orange"]
                                Rectangle {
                                    required property string modelData
                                    width: cover.width / 5; height: cover.height
                                    color: card.modelData.colors[modelData]
                                }
                            }
                        }
                        Rectangle {
                            visible: card.active
                            x: 13; y: 13; width: 22; height: 22; radius: 11
                            color: card.modelData.colors.accent
                            Label { anchors.centerIn: parent; text: "✓"; font.pixelSize: 14; font.bold: true; color: card.modelData.colors.darker_background }
                        }
                        Label {
                            anchors { left: parent.left; right: dots.left; bottom: parent.bottom; leftMargin: 14; rightMargin: 6; bottomMargin: 28 }
                            text: card.modelData.title.toUpperCase(); track: 1.6; color: card.modelData.colors.foreground
                        }
                        Label {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 8; bottomMargin: 10 }
                            readonly property int count: card.modelData.wallpapers.length
                            text: count ? card.modelData.effect + "  ·  " + count + (count === 1 ? " wallpaper" : " wallpapers") : "Palette only"
                            font.pixelSize: 10; track: 0; color: card.modelData.colors.dark_foreground
                        }
                        Row {
                            id: dots
                            anchors { right: parent.right; bottom: parent.bottom; rightMargin: 14; bottomMargin: 30 }
                            spacing: 4
                            Repeater {
                                model: ["accent", "blue", "magenta", "red"]
                                Rectangle { required property string modelData; width: 9; height: 9; radius: 5; color: card.modelData.colors[modelData] }
                            }
                        }
                    }
                    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { packs.forceActiveFocus(); packs.currentIndex = card.index; packs.select() } }
                }
            }
            Item {
                id: caption
                width: parent.width; height: 18
                Label {
                    anchors { left: parent.left; right: hint.left; verticalCenter: parent.verticalCenter }
                    text: (Theme.pack?.title ?? "").toUpperCase() + "  /  WALLPAPERS"
                    track: 1.6; color: Theme.neon
                }
                Label {
                    id: hint
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: root.width > 620 ? "Tab  switch section    Enter  apply    Esc  close" : "Esc  close"
                    track: 0; font.pixelSize: 10
                }
            }
            ListView {
                id: strip
                width: parent.width; height: root.compact ? 76 : 108
                orientation: ListView.Horizontal; spacing: 10; clip: true
                model: root.pictures
                boundsBehavior: Flickable.StopAtBounds
                currentIndex: Math.max(0, root.pictures.indexOf(Theme.wallpaper))
                Controls.ScrollBar.horizontal: Controls.ScrollBar { policy: strip.contentWidth > strip.width ? Controls.ScrollBar.AlwaysOn : Controls.ScrollBar.AlwaysOff }
                Keys.onTabPressed: packs.forceActiveFocus()
                Keys.onBacktabPressed: packs.forceActiveFocus()
                function select() { if (currentItem && Theme.pack) Theme.use(Theme.pack.name, currentItem.modelData) }
                Keys.onReturnPressed: select()
                Keys.onEnterPressed: select()
                Keys.onSpacePressed: select()
                Label { anchors.centerIn: parent; visible: !strip.count; text: "Choose a picture in Den → Wallpapers" }
                delegate: Rectangle {
                    id: shot
                    required property string modelData
                    required property int index
                    readonly property bool active: modelData === Theme.wallpaper
                    readonly property bool hot: over.hovered || (strip.activeFocus && ListView.isCurrentItem)
                    height: strip.height - 8; width: Math.round(height * 16 / 9)
                    radius: 9; color: Theme.ink
                    border.width: active || hot ? 2 : 1
                    border.color: active ? Theme.neon : hot ? Theme.fg : Qt.alpha(Theme.steel, 0.7)
                    Accessible.name: modelData.split("/").pop()
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: active
                    Accessible.onPressAction: Theme.use(Theme.pack.name, modelData)
                    Image { anchors.fill: parent; anchors.margins: 5; source: Theme.fileUrl(shot.modelData); sourceSize.width: 360; fillMode: Image.PreserveAspectCrop; clip: true; asynchronous: true }
                    HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { strip.forceActiveFocus(); strip.currentIndex = shot.index; strip.select() } }
                }
            }
        }
    }
}
