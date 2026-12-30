import QtQuick
import Rt

// Where Mirai comes from, what it is and who makes it. The words are in
// den-core, so that `den about` says the same.
Column {
    id: root
    property var win
    readonly property var o: Rt.state.about ?? ({ lead: "", story: [], makers: [], links: [], themes: [], numbers: [] })
    readonly property bool wide: width > 640
    spacing: 20
    width: parent?.width ?? 0
    function find(key) { return null }

    // ---- from Furarchy to Mirai ----
    Frame {
        id: hero
        a: root.win.part(1)
        width: parent.width; height: top.height + 60
        Column {
            id: top
            x: 28; y: 30; width: parent.width - 56; spacing: 26
            Item {
                width: parent.width; height: pair.height
                // The way from one to the other, drawn as the page opens.
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 60; height: 2; radius: 1
                    width: Math.max(0, parent.width / 2 - 190) * Look.ramp(0.35, 1, root.win.part(3))
                    visible: root.o.themes.length === 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: root.o.themes[0]?.accent ?? "transparent" }
                        GradientStop { position: 1; color: root.o.themes[1]?.accent ?? "transparent" }
                    }
                }
                Row {
                    id: pair
                    width: parent.width
                    Repeater {
                        model: root.o.themes.length
                        Column {
                            id: side
                            required property int index
                            readonly property var t: root.o.themes[index]
                            readonly property bool worn: Look.o.theme === t.title
                            width: pair.width / Math.max(1, root.o.themes.length); spacing: 8
                            opacity: Look.ramp(0.2, 0.9, root.win.part(2 + index * 3))
                            Item {
                                width: parent.width; height: 128
                                Emblem { anchors.centerIn: parent; width: 74; height: 74; logo: "file://" + side.t.logo; tone: side.t.accent }
                            }
                            Words { anchors.horizontalCenter: parent.horizontalCenter; caps: true; text: side.t.when; color: side.t.accent }
                            Words { anchors.horizontalCenter: parent.horizontalCenter; text: side.t.title; font { pixelSize: 22; weight: Font.Light } }
                            Words { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, parent.width); horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: side.t.note; color: Look.dim; font.pixelSize: 11 }
                            Press { objectName: "wear " + side.t.title; anchors.horizontalCenter: parent.horizontalCenter; enabled: !side.worn; tone: "main"; words: side.worn ? "You wear it" : "Wear it"; onClicked: root.win.ask("wear", side.t.id) }
                        }
                    }
                }
            }
            Words { width: parent.width; text: root.o.lead; wrapMode: Text.WordWrap; lineHeight: 1.35; font.pixelSize: 15; horizontalAlignment: Text.AlignHCenter }
        }
    }

    // ---- the story ----
    Flow {
        id: story
        property int made: 0 // itemAt() does not say when there is a new one
        width: parent.width; spacing: 14
        Repeater {
            id: cards
            model: root.o.story.length
            Frame {
                required property int index
                readonly property real need: words.implicitHeight + 40
                readonly property bool last: root.wide && index === cards.count - 1 && index % 2 === 0
                a: root.win.part(4 + index)
                width: last || !root.wide ? story.width : Math.floor((story.width - story.spacing) / 2)
                // Two beside each other are of one height.
                Component.onCompleted: story.made++
                height: { story.made; const other = root.wide && !last ? cards.itemAt(index ^ 1) : null; return Math.max(need, other?.need ?? 0) }
                Column {
                    id: words
                    x: 20; y: 20; width: parent.width - 40; spacing: 10
                    Words { width: parent.width; wrapMode: Text.WordWrap; text: root.o.story[index].name; font.pixelSize: 16 }
                    Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.35; text: root.o.story[index].text; color: Look.dim; font.pixelSize: 12 }
                }
            }
        }
    }

    // ---- who ----
    Column {
        width: parent.width; spacing: 9
        Words { leftPadding: 18; caps: true; text: "Made by"; color: Look.second; opacity: Look.ramp(0.3, 0.8, root.win.part(9)) }
        Frame {
            a: root.win.part(9)
            width: parent.width; height: makers.height + 36
            Column {
                id: makers
                x: 20; y: 18; width: parent.width - 40; spacing: 14
                Repeater {
                    model: root.o.makers.length
                    Flow {
                        id: maker
                        required property int index
                        width: makers.width; spacing: 6
                        Words { width: 130; text: root.o.makers[maker.index].name; color: maker.index ? Look.fg : Look.accent; font { pixelSize: 14; weight: maker.index ? Font.Normal : Font.DemiBold } }
                        Words { width: root.wide ? parent.width - 136 : parent.width; wrapMode: Text.WordWrap; text: root.o.makers[maker.index].text; color: Look.dim; font.pixelSize: 12 }
                    }
                }
            }
        }
    }

    // ---- what there is now, counted ----
    Frame {
        a: root.win.part(10)
        width: parent.width; height: end.height + 32
        Flow {
            id: end
            x: 20; y: 16; width: parent.width - 40; spacing: 26
            Repeater {
                model: root.o.numbers.length
                Row {
                    id: number
                    required property int index
                    spacing: 8; height: 32
                    Words { anchors.verticalCenter: parent.verticalCenter; text: root.o.numbers[number.index].n; color: Look.accent; font { pixelSize: 20; weight: Font.Light } }
                    Words { anchors.verticalCenter: parent.verticalCenter; text: root.o.numbers[number.index].of; color: Look.dim; font.pixelSize: 11 }
                }
            }
            Row {
                spacing: 4
                Repeater {
                    model: root.o.links.length
                    Press { required property int index; words: root.o.links[index].name; glyph: "\u{F02A4}"; onClicked: Qt.openUrlExternally(root.o.links[index].at) }
                }
            }
        }
    }
}
