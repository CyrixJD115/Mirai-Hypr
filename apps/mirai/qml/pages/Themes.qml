import QtQuick
import Rt
import ".."

// What everything wears: the theme that is worn, its pictures, all the others,
// and the programs that follow. Theme Studio takes the place of all of it.
Page {
    id: root
    readonly property var made: Rt.state.studio ?? null
    name: made ? "Theme Studio" : ""
    large: made ? made.title.trim() || "A theme without a name" : ""
    rows: made ? [] : [settings]

    Loader {
        width: parent.width
        active: root.made !== null
        visible: active
        sourceComponent: Studio { win: root.win }
    }
    Column {
        id: list
        readonly property var worn: Rt.state.themes ?? null
        width: parent.width
        visible: !root.made
        spacing: 20

        Card { // the one that is worn
            id: now
            visible: list.worn !== null
            a: root.win.part(1)
            Item {
                width: parent.width; height: Math.max(56, names.height) + (tools.under ? tools.height + 10 : 0)
                Mark { id: mark; width: 56; logo: list.worn?.logo ?? "" }
                Column {
                    id: names
                    anchors { left: mark.right; leftMargin: 16; right: tools.under ? parent.right : tools.left; rightMargin: 14 }
                    y: (56 - height) / 2
                    spacing: 3
                    Words { objectName: "worn"; width: parent.width; elide: Text.ElideRight; text: list.worn?.title ?? ""; font { pixelSize: 25; weight: Font.Light } }
                    Words { width: parent.width; elide: Text.ElideRight; text: list.worn?.about ?? ""; color: Look.dim; font.pixelSize: 11 }
                }
                Row {
                    id: tools
                    readonly property bool under: now.room < 560
                    x: under ? 0 : parent.width - width
                    y: under ? 66 : 12
                    spacing: 4
                    Press { objectName: "edit"; glyph: "\u{F03EB}"; words: list.worn?.mine ? "Edit" : "Edit a copy"; onClicked: root.win.studio("studio.open", [list.worn.key, !list.worn.mine]) }
                    Press { objectName: "export"; glyph: "\u{F005D}"; words: "Export"; onClicked: root.give() }
                    Press { objectName: "all wallpapers"; glyph: "\u{F087C}"; words: "Wallpapers"; hint: "All wallpapers"; onClicked: root.win.go("Wallpapers") }
                }
            }
            Tiles {
                visible: count > 0
                wish: 200; least: 2; fill: true
                tall: Math.min(150, card * 0.56)
                model: Rt.lists.worn
                delegate: Picture {
                    required index
                    required property string at
                    required property var model
                    on: model.on
                    objectName: "picture " + index
                    activeFocusOnTab: GridView.isCurrentItem || activeFocus
                    width: GridView.view.cellWidth - 14; height: GridView.view.cellHeight - 14
                    file: at
                    a: root.win.part(2 + index)
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: "Wallpaper " + (index + 1)
                    onClicked: if (!on) root.win.ask("themes.picture", at)
                }
            }
        }
        Flow {
            width: parent.width; spacing: 6
            opacity: Look.ramp(0.2, 0.9, root.win.part(3))
            Press { objectName: "new"; tone: "main"; glyph: "\u{F0415}"; words: "New theme"; hint: "Ctrl N"; Accessible.name: "New theme"; onClicked: root.win.studio("studio.fresh") }
            Press { objectName: "import"; glyph: "\u{F024B}"; words: "Import JSON"; onClicked: root.take() }
            Press { objectName: "paste"; glyph: "\u{F0192}"; words: "Paste JSON"; onClicked: { clip.text = ""; clip.paste(); root.win.studio("studio.paste", clip.text) } }
            Press { objectName: "prompt"; glyph: "\u{F018F}"; words: "Copy AI prompt"; onClicked: root.win.ask("themes.prompt").then(text => { if (!text) return; Rt.copy(text); root.win.say("Prompt copied. Add your idea in your AI tool, then paste the JSON here.") }) }
        }
        TextEdit { id: clip; visible: false; textFormat: TextEdit.PlainText }
        Words { leftPadding: 18; caps: true; text: "Themes"; color: Look.second; opacity: Look.ramp(0.3, 0.8, root.win.part(3)) }
        Tiles {
            id: cards
            objectName: "cards"
            wish: 262; least: width > 420 ? 2 : 1
            tall: Math.round((card - 10) * 0.44) + 67
            model: Rt.lists.themes
            delegate: ThemeCard {
                id: one
                required index
                required property string key
                required property var model
                objectName: "theme " + key
                activeFocusOnTab: GridView.isCurrentItem || activeFocus
                width: GridView.view.cellWidth - 14; height: GridView.view.cellHeight - 14
                win: root.win; t: model
                a: root.win.part(4 + index)
            }
        }
        Sections { id: settings; win: root.win; from: 8 }
    }

    function take() {
        const win = root.win;
        win.choose({ title: "Preview a theme", filters: [["Mirai theme", ["json"]]] }).then(all => { if (all.length) win.studio("studio.import", all[0]) });
    }
    function give() {
        const win = root.win;
        win.choose({ title: "Choose a parent folder for the theme", dir: true }).then(all => all.length ? win.ask("themes.export", all[0]) : null).then(file => { if (file) win.say("Exported to " + file) });
    }
}
