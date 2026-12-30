import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.menu
import qs.panel
import qs.modules.common.widgets

// The settings of the edited panel, hanging at it; or of the part that is picked.
Holo {
    id: root
    required property string screenName
    property real fromLeft: 0 // taken by the drawer
    property real fromRight: 0
    readonly property var frame: Edit.frames[Panels.editPanel + "@" + screenName] ?? null
    readonly property var panel: Edit.panel
    readonly property var part: Edit.part
    readonly property string kind: part?.kind ?? ""
    readonly property string subject: part?.id ?? panel?.id ?? ""
    readonly property var about: kind ? Panels.kind(kind) : null

    // ---- its pages ----

    readonly property var pages: {
        const c = Panels.catalog
        if (!c) return []
        const out = []
        const put = (name, o) => { let p = out.find(p => p.name === name); if (!p) out.push(p = { name: name, options: [] }); p.options.push(o) }
        if (!kind) { for (const o of c.panel) if (o.key !== "edge" && !(panel?.within && o.outer)) put(o.section ?? "Options", o.key === "design" && panel?.within ? Object.assign({}, o, { of: o.of.filter(d => !["hug", "orbit"].includes(d[0])) }) : o) }
        else {
            if (kind === "made") out.push({ name: "Pieces", options: [] })
            for (const o of about?.options ?? []) if (kind !== "widget" || o.key !== "widget") put("Options", o)
            for (const o of Own.options(part)) put(kind === "made" ? "Choices" : Own.title(part) || "Its own", o)
            for (const o of c.part) put(o.section ?? "Look", o)
        }
        out.push({ name: "Rules", options: [] })
        return out
    }
    property string tab: ""
    readonly property var page: pages.find(p => p.name === tab) ?? pages[0] ?? null
    onKindChanged: tab = "" // the first of them
    function value(key) { return part && key.startsWith(Own.mark) ? Own.value(part, key) : part ? Panels.partOpt(part, key) : panel ? Panels.panelOpt(panel, key) : undefined }
    function set(key, v) { if (part && key.startsWith(Own.mark)) Own.set(part.id, key, v); else if (part) Panels.setPart(part.id, key, v); else if (panel) Panels.setPanel(panel.id, key, v) }

    Connections {
        target: Edit
        function onLitChanged() {
            if (!Edit.lit || Edit.litOf !== root.subject) return
            const p = root.pages.find(p => p.options.some(o => o.key === Edit.lit))
            if (p) { root.tab = p.name; reach.restart() }
        }
    }
    function bring(item) {
        const y = item.mapToItem(list, 0, 0).y
        if (y >= long.contentY && y + 40 <= long.contentY + long.height) return
        scroll.to = Math.max(0, Math.min(list.height - long.height, y - long.height / 3))
        scroll.restart()
    }
    Timer { // once the page has its size
        id: reach
        interval: 80
        onTriggered: {
            for (let i = 0; i < rows.count; i++) {
                const row = rows.itemAt(i)
                if (!row?.lit) continue
                const y = row.mapToItem(list, 0, 0).y
                scroll.to = Math.max(0, Math.min(list.height - long.height, y - long.height / 2 + row.height / 2))
                scroll.restart()
            }
        }
    }

    // ---- where it hangs ----

    readonly property rect box: frame?.box ?? was
    property rect was: Qt.rect(0, 0, 100, 40)
    onBoxChanged: if (frame) was = box
    property string edge: "top"
    Binding { target: root; property: "edge"; when: !!root.frame; value: root.frame?.host.edge ?? "top"; restoreMode: Binding.RestoreNone }
    readonly property bool tall: edge === "left" || edge === "right"
    readonly property var spot: part && Edit.spot?.id === part.id ? Edit.spot : null
    readonly property real above: Edit.inset(screenName, "top") + 10
    readonly property real below: parent.height - Edit.inset(screenName, "bottom") - 10
    readonly property real gap: 40 // the ruler is between them
    readonly property real most: tall ? below - above : edge === "top" ? below - from : from - above
    // Its side at the panel, past the ruler and any drawer that is open.
    readonly property real from: edge === "top" ? Math.max(box.y + box.height + gap, above) : edge === "bottom" ? Math.min(box.y - gap, below)
        : edge === "left" ? Math.max(box.x + box.width + gap, Edit.inset(screenName, "left") + 10) : Math.min(box.x - gap, parent.width - Edit.inset(screenName, "right") - 10)
    readonly property real wanted: body.y + list.height + 16
    width: 356
    height: Math.max(180, Math.min(wanted, most))
    x: Math.round(tall ? (edge === "left" ? from : from - width)
        : Math.max(fromLeft + 10, Math.min(parent.width - fromRight - width - 10, (spot ? spot.x : box.x + box.width / 2) - width / 2)))
    y: Math.round(tall ? Math.max(above, Math.min(below - height, (spot ? spot.y : box.y + box.height / 2) - height / 2))
        : edge === "top" ? from : from - height)
    readonly property bool moves: open > 0.6
    // A change of height keeps the side at the panel still.
    Behavior on x { enabled: root.moves; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
    Behavior on height { enabled: root.moves; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }

    open: 0; cut: 18; body: 0.985; sound: "panel"
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: Edit.leaveField() }

    Item {
        id: head
        x: 16; y: 10; width: parent.width - 32; height: 34
        Glyph {
            id: up
            objectName: "back"
            visible: width > 0
            implicitWidth: root.part ? 34 : 0; implicitHeight: 34
            clip: true
            Behavior on implicitWidth { NumberAnimation { duration: Theme.fast } }
            symbol: "arrow_back"; size: 18; onClicked: Panels.picked = ""
        }
        MaterialSymbol { id: sign; x: up.width + 4; anchors.verticalCenter: parent.verticalCenter; text: root.about?.symbol ?? "space_dashboard"; iconSize: 20; color: root.part ? Theme.amber : Theme.neon }
        Title { x: sign.x + 28; width: parent.width - x - actions.width - 8; height: parent.height; tone: root.part ? Theme.amber : Theme.neon; text: root.part ? Edit.name(root.part) : root.panel?.name ?? "" }
        Row {
            id: actions
            anchors.right: parent.right
            Glyph { implicitWidth: 34; implicitHeight: 34; symbol: "content_copy"; size: 17; onClicked: Edit.copy(root.subject) }
            Glyph { implicitWidth: 34; implicitHeight: 34; symbol: "delete"; size: 17; danger: true; onClicked: Edit.drop(root.subject) }
        }
    }
    Trace { x: 16; y: 47; width: parent.width - 32; tone: root.part ? Theme.amber : Theme.neon }
    Flow {
        id: tabs
        x: 10; y: 52; width: parent.width - 20
        Repeater {
            model: root.pages
            TextButton {
                required property var modelData
                objectName: "tab:" + modelData.name
                height: 32; pad: 8; size: 10; text: modelData.name; on: root.page?.name === modelData.name
                onClicked: { root.tab = modelData.name; long.contentY = 0 }
            }
        }
    }
    Item {
        id: body
        x: 0; y: tabs.y + tabs.height + 6
        width: parent.width; height: root.height - y - 14
        Flickable {
            id: long
            anchors.fill: parent
            contentHeight: list.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            NumberAnimation { id: scroll; target: long; property: "contentY"; duration: Theme.slow; easing.type: Easing.OutCubic }
            Column {
                id: list
                x: 20; width: long.width - 40
                Loader {
                    width: parent.width
                    active: !root.part && root.page?.name === "Place"
                    visible: active
                    sourceComponent: Column {
                        spacing: 8
                        bottomPadding: 6
                        Control { width: parent.width; roomy: true; about: ({ key: "name", title: "Name", kind: "text", hint: "" }); value: root.panel?.name ?? ""; onChanged: v => { if (v.trim() && root.panel) Panels.setPanel(root.panel.id, "name", v.trim()) } }
                        EdgePick {
                            visible: !root.panel?.within
                            width: parent.width
                            edge: root.value("edge") ?? "top"
                            align: root.value("align") ?? "center"
                            part: root.value("fit") === "fill" ? 1 : root.value("fit") === "custom" ? root.value("length") / 100 : 0.5
                            onChosen: e => root.set("edge", e)
                        }
                        ScreenMap { visible: !root.panel?.within; width: parent.width; pid: root.panel?.id ?? "" }
                    }
                }
                Loader {
                    width: parent.width
                    active: root.kind === "widget" && root.page?.name === "Options"
                    visible: active
                    sourceComponent: WidgetPick { width: list.width; part: root.part }
                }
                Loader {
                    width: parent.width
                    active: root.kind === "made" && root.page?.name === "Pieces"
                    visible: active
                    sourceComponent: Pieces { width: list.width; part: root.part; onReveal: item => root.bring(item) }
                }
                Loader {
                    width: parent.width
                    active: root.page?.name === "Rules"
                    visible: active
                    sourceComponent: Rules { width: list.width; subject: root.part ?? root.panel }
                }
                Connections { target: Edit; function onEnterCard() { if (root.kind === "made" && root.page?.name !== "Pieces") { root.tab = "Pieces"; Qt.callLater(Edit.enterCard) } } }
                Repeater {
                    id: rows
                    model: ScriptModel { objectProp: "key"; values: root.page?.options ?? [] }
                    OptionRow {
                        required property var modelData
                        width: list.width
                        about: modelData
                        value: root.value(modelData.key)
                        counts: !modelData.when || root.value(modelData.when[0]) === modelData.when[1]
                        lit: Edit.lit === modelData.key && Edit.litOf === root.subject
                        onChanged: v => root.set(modelData.key, v)
                    }
                }
                Label {
                    visible: !!root.part && root.page?.name === "Options" && !!root.about?.help
                    width: parent.width; topPadding: 8; wrapMode: Text.Wrap; track: 0.2
                    text: root.about?.help ?? ""
                }
            }
        }
        Rectangle { // how far down one is
            visible: long.contentHeight > long.height + 1
            x: parent.width - 8; width: 2
            y: long.visibleArea.yPosition * long.height; height: long.visibleArea.heightRatio * long.height
            color: Qt.alpha(Theme.neon, 0.5)
        }
    }
}
