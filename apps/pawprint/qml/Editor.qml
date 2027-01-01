import QtQuick
import Rt
import "../den"
import "tools.js" as Tools

// The picture in the middle, tools on the left, how they are set on the right, and
// below where it goes. Everything keeps its place while one works.
FocusScope {
    id: root
    property var win
    property Studio studio
    readonly property var sheet: Rt.state.sheet ?? ({ w: 1, h: 1, file: "", crop: null, frame: {}, undo: "", redo: "", unsaved: false, title: "" })
    readonly property bool small: width < 980 || height < 640
    readonly property bool cropping: studio.tool === "crop"
    property bool panel: true
    property string file: ""        // where it was saved last
    property real a: 0
    focus: true
    Component.onCompleted: { studio.tool = "select"; a = 1; hold() }
    Behavior on a { NumberAnimation { duration: Look.opening * 1.4 } }
    /// The keys belong to the picture again. The scope itself would give them to the field that had them last.
    function hold() { stage.forceActiveFocus() }
    function part(i) { return Look.opening ? Math.max(0, Math.min(1, root.a * 1.6 - i * 0.12)) : 1 }

    Backdrop {
        id: behind
        anchors.fill: parent
        pulse: Pulse { wanted: false }
        side: rail.width
        goal: Qt.vector4d(root.small ? 42 : 158, 44, root.small ? 14 : 17, 0.9)
        Component.onCompleted: enter()
    }

    // ---- where the picture is ----

    /// What is seen of it: the part that is left, or all of it while that is chosen.
    readonly property var part_: cropping || !sheet.crop ? [0, 0, sheet.w, sheet.h] : sheet.crop
    readonly property real pad: cropping ? 0 : ring.pad
    readonly property real fine: Screen.devicePixelRatio
    readonly property real fit: Math.min(1 / fine, (stage.width - 40) / (part_[2] + pad * 2), (stage.height - 40) / (part_[3] + pad * 2))
    property bool fitted: true
    property real own: 1
    property real zoom: fitted ? fit : own
    Behavior on zoom { enabled: Look.motion && !stage.turning; NumberAnimation { id: zooming; duration: Look.quick; easing.type: Easing.OutCubic } }
    property point off: Qt.point(0, 0)      // of its middle, on the stage
    readonly property real wide: (part_[2] + pad * 2) * zoom
    readonly property real tall: (part_[3] + pad * 2) * zoom
    /// Where the picture's corner is in the window.
    readonly property point place: Qt.point(stage.x + cut.x, stage.y + cut.y)
    function kept(o, w, h) { return Qt.point(Math.max(-(w + stage.width) / 2 + 60, Math.min((w + stage.width) / 2 - 60, o.x)), Math.max(-(h + stage.height) / 2 + 60, Math.min((h + stage.height) / 2 - 60, o.y))) }
    /// To a size, with the point under `x`, `y` staying where it is.
    function size(z, x, y) {
        z = Math.max(0.02, Math.min(32, z));
        const k = z / zoom, px = (x ?? stage.width / 2) - stage.width / 2, py = (y ?? stage.height / 2) - stage.height / 2;
        const next = Qt.point(px - (px - off.x) * k, py - (py - off.y) * k);
        own = z; fitted = false;
        off = kept(next, wide * k, tall * k);
    }
    function whole() { fitted = true; off = Qt.point(0, 0) }
    onCroppingChanged: { whole(); if (cropping) cropper.item?.begin(sheet.crop) }

    Item {
        id: stage
        anchors { left: rail.right; right: side.left; top: parent.top; bottom: foot.top; topMargin: 50 }
        clip: true
        property bool turning: false
        // Whole pixels, or every line would be soft.
        readonly property real left_: Math.round(((width - root.wide) / 2 + root.off.x) * root.fine) / root.fine
        readonly property real top_: Math.round(((height - root.tall) / 2 + root.off.y) * root.fine) / root.fine

        Rectangle { // see-through places are seen as such
            x: cut.x; y: cut.y; width: cut.width; height: cut.height
            color: Look.mix(Look.bg, Look.line, 0.35)
            opacity: Look.ramp(0.2, 0.8, root.a)
        }
        Item {
            id: cut
            x: stage.left_ + root.pad * root.zoom; y: stage.top_ + root.pad * root.zoom
            width: root.part_[2] * root.zoom; height: root.part_[3] * root.zoom
            clip: true
            opacity: Look.ramp(0.2, 0.8, root.a)
            Image {
                x: -root.part_[0] * root.zoom; y: -root.part_[1] * root.zoom
                width: root.sheet.w * root.zoom; height: root.sheet.h * root.zoom
                source: root.sheet.file ? "file://" + root.sheet.file : ""
                asynchronous: true; retainWhileLoading: true; cache: false
                smooth: root.zoom < 2; mipmap: root.fit * root.fine < 0.9
            }
        }
        Image { // the frame lies on it, with a hole where the picture is
            id: ring
            property real pad: 0
            property string file: ""
            visible: file !== "" && !root.cropping
            x: stage.left_; y: stage.top_; width: root.wide; height: root.tall
            source: file ? "file://" + file : ""
            asynchronous: true; retainWhileLoading: true; cache: false
            opacity: cut.opacity
            readonly property var asks: [JSON.stringify(root.sheet.frame), JSON.stringify(root.sheet.crop), root.sheet.w, root.sheet.h, root.studio.hex(Look.ink), Math.min(1, Math.max(root.fit, root.fitted ? 0 : root.own) * root.fine * 1.01)].join("|")
            onAsksChanged: Qt.callLater(ask)
            Component.onCompleted: ask()
            function ask() {
                if (!root.sheet.frame?.on) { file = ""; pad = 0; return }
                const z = Math.min(1, Math.max(root.fit, root.fitted ? 0 : root.own) * root.fine);
                root.win.latest("ring", () => Rt.call("ring", [z, root.studio.hex(Look.ink)]).then(r => { ring.file = r.file; ring.pad = r.pad }));
            }
        }
        Board {
            id: board
            anchors.fill: parent
            visible: !root.cropping
            studio: root.studio
            zoom: root.zoom
            at: Qt.point(cut.x - root.part_[0] * root.zoom, cut.y - root.part_[1] * root.zoom)
            wide: root.sheet.w; tall: root.sheet.h
            within: Qt.rect(cut.x, cut.y, cut.width, cut.height)
            opacity: cut.opacity
        }
        Loader {
            id: cropper
            active: root.cropping
            x: cut.x; y: cut.y
            sourceComponent: Cropper { win: root.win; zoom: root.zoom; wide: root.sheet.w; tall: root.sheet.h; Component.onCompleted: begin(root.sheet.crop); onDone: root.studio.pick("select") }
        }
        MouseArea { // the wheel, and moving it about
            anchors.fill: parent
            property bool space: false
            id: about
            property point from
            property point was
            acceptedButtons: space ? Qt.LeftButton | Qt.MiddleButton : Qt.MiddleButton
            // Else it is the board that says what the pointer looks like.
            cursorShape: pressed ? Qt.ClosedHandCursor : space ? Qt.OpenHandCursor : undefined
            onPressed: m => { from = Qt.point(m.x, m.y); was = root.off; stage.turning = true }
            onPositionChanged: m => root.off = root.kept(Qt.point(was.x + m.x - from.x, was.y + m.y - from.y), root.wide, root.tall)
            onReleased: stage.turning = false
            onWheel: w => {
                if (w.modifiers & Qt.ControlModifier) { stage.turning = true; root.size(root.zoom * Math.pow(1.0015, w.angleDelta.y), w.x, w.y); stage.turning = false; return }
                const dx = w.pixelDelta.x || w.angleDelta.x * 0.6, dy = w.pixelDelta.y || w.angleDelta.y * 0.6, side = w.modifiers & Qt.ShiftModifier;
                root.off = root.kept(Qt.point(root.off.x + (side ? dy : dx), root.off.y + (side ? 0 : dy)), root.wide, root.tall);
            }
        }
        PinchHandler { target: null; property real first: 1; onActiveChanged: { stage.turning = active; if (active) first = root.zoom } onActiveScaleChanged: if (active) root.size(first * activeScale, centroid.position.x, centroid.position.y) }
        DropArea {
            id: drop
            anchors.fill: parent
            onEntered: d => d.accepted = d.hasUrls || d.hasImage
            onDropped: d => {
                // Qt asks the desktop's portal for the files, and without one it gives none. Most send them as words too.
                const all = d.urls.length ? d.urls : d.text.split(/\r?\n/);
                const u = all.find(u => /^file:/.test(u) && /\.(png|jpe?g|webp)$/i.test(u));
                if (u) root.replace("bring", decodeURIComponent(String(u).replace(/^file:\/\//, ""))); else root.win.say("That is no picture", true);
            }
        }
        Rectangle { anchors { fill: parent; margins: 8 } color: Look.fade(Look.accent, 0.06); border { width: 2; color: Look.accent } radius: Look.round(16); opacity: drop.containsDrag ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Look.quick } } }
    }
    function replace(how, args) {
        const go = () => win.ask(how, args).then(() => { file = ""; whole() });
        if (studio.count && sheet.unsaved) win.confirm({ title: "Another picture?", text: "It takes the place of this one and of its marks. One step back brings them again.", yes: "Take it", no: "Keep this" }).then(yes => { if (yes) go() }); else go();
    }

    // ---- the tools ----

    Item {
        id: rail
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: root.small ? 84 : 196
        DragHandler { target: null; onActiveChanged: if (active) root.Window.window.startSystemMove() }
        Column {
            visible: !root.small
            x: 22; y: 22; spacing: 3
            Small { text: "paw"; px: 28; font.weight: Font.Light }
            Words { caps: true; text: "print"; color: Look.second }
        }
        Flickable {
            id: list
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; leftMargin: root.small ? 7 : 12; rightMargin: root.small ? 7 : 8; topMargin: root.small ? 82 : 98; bottomMargin: 10 }
            contentHeight: tools.height
            clip: true; boundsBehavior: Flickable.StopAtBounds
            Flow {
                id: tools
                width: parent.width
                spacing: root.small ? 2 : 1
                Repeater {
                    model: Tools.all
                    Key {
                        id: tool
                        required property var modelData
                        required property int index
                        objectName: "tool " + modelData.id
                        named: !root.small
                        width: root.small ? 34 : tools.width
                        implicitHeight: 31
                        glyph: modelData.glyph; words: modelData.name; key: modelData.key; about: root.small ? "" : modelData.help ?? ""
                        on: root.studio.tool === modelData.id
                        opacity: root.part(1 + index * 0.18)
                        onClicked: { root.studio.pick(modelData.id); root.hold() }
                    }
                }
            }
        }
    }
    Rectangle { x: rail.width; width: 1; height: parent.height; color: Look.fade(Look.line, 0.35) }

    // ---- what is chosen, and the picture ----

    Item {
        id: side
        anchors { right: parent.right; top: parent.top; topMargin: 50; bottom: foot.top }
        width: (root.panel ? 262 : 0)
        Behavior on width { NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
        visible: width > 0
        clip: true
        Flickable {
            width: 262; height: parent.height
            contentHeight: cards.height + 24
            clip: true; boundsBehavior: Flickable.StopAtBounds
            Column {
                id: cards
                width: 246; spacing: 16
                Fold {
                    shown: root.studio.kind !== "" && !root.cropping
                    Card {
                        name: root.studio.row && root.studio.tool === "select" ? "This " + Tools.of(root.studio.kind).name.toLowerCase() : Tools.of(root.studio.kind).name
                        a: root.part(2); pad: 14
                        Options { width: parent.width; studio: root.studio }
                        Row {
                            visible: root.studio.row !== null
                            spacing: 2
                            Key { objectName: "lower"; glyph: "\u{F003F}"; words: "Below the others"; key: "Page Down"; onClicked: root.studio.order(-1) }
                            Key { objectName: "higher"; glyph: "\u{F003D}"; words: "Above the others"; key: "Page Up"; onClicked: root.studio.order(1) }
                            Key { objectName: "double"; glyph: "\u{F0191}"; words: "Double"; key: "Ctrl D"; onClicked: root.studio.double() }
                            Key { objectName: "remove"; glyph: "\u{F0A7A}"; words: "Delete"; key: "Del"; tone: Look.danger; onClicked: root.studio.remove() }
                        }
                    }
                }
                Fold {
                    shown: root.cropping
                    Card {
                        name: "Crop"; a: root.part(2); pad: 14
                        Small { width: parent.width; mono: true; px: 13; text: Math.round(cropper.item?.r.w ?? 0) + " × " + Math.round(cropper.item?.r.h ?? 0) }
                        Small { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.25; color: Look.dim; text: "Shift keeps the ratio. What is cut away is not lost: come back here to have it again." }
                        Row {
                            spacing: 6
                            Press { objectName: "crop all"; words: "All of it"; onClicked: cropper.item.begin(null) }
                            Press { objectName: "crop it"; words: "Crop"; tone: "main"; onClicked: cropper.item.apply() }
                        }
                    }
                }
                Card {
                    name: "Picture"; a: root.part(3); pad: 14; gap: 10
                    Row {
                        spacing: 2
                        Key { objectName: "turn left"; glyph: "\u{F0465}"; words: "Turn left"; key: "["; onClicked: root.win.ask("turn", false) }
                        Key { objectName: "turn right"; glyph: "\u{F0467}"; words: "Turn right"; key: "]"; onClicked: root.win.ask("turn", true) }
                        Key { objectName: "mirror"; glyph: "\u{F10E7}"; words: "Mirror"; onClicked: root.win.ask("mirror", true) }
                        Key { objectName: "upside down"; glyph: "\u{F10E8}"; words: "Upside down"; onClicked: root.win.ask("mirror", false) }
                    }
                    Item {
                        width: parent.width; height: 32
                        Small { anchors.verticalCenter: parent.verticalCenter; px: 12; color: Look.dim; text: "Width" }
                        Entry { objectName: "wide"; anchors.right: parent.right; width: 142; value: String(root.sheet.crop ? root.sheet.crop[2] : root.sheet.w); input.validator: IntValidator { bottom: 1; top: 32000 } onDone: w => root.win.ask("resize", parseInt(w)) }
                    }
                }
                Card {
                    id: frames
                    name: "Frame"; a: root.part(4); pad: 14; gap: 12
                    readonly property var f: root.sheet.frame ?? ({})
                    function set(k, v) { const f = Object.assign({}, frames.next ?? frames.f, { [k]: v }); next = f; root.win.latest("frame", () => root.win.ask("frame", f).then(() => { if (frames.next === f) frames.next = null })) }
                    property var next: null
                    Item {
                        width: parent.width; height: 24
                        Small { anchors.verticalCenter: parent.verticalCenter; px: 13; text: "Put one round it" }
                        Toggle { objectName: "frame"; anchors { right: parent.right; verticalCenter: parent.verticalCenter } on: frames.f.on ?? false; Accessible.name: "Frame"; onClicked: frames.set("on", !on) }
                    }
                    Fold {
                        shown: frames.f.on ?? false
                        Column {
                            width: parent.width; spacing: 12
                            Row {
                                spacing: 6
                                Repeater {
                                    model: [["theme", "The theme's colours"], ["wall", "The wallpaper"], ["plain", "One colour"], ["none", "See-through"]]
                                    Tap {
                                        id: back
                                        required property var modelData
                                        readonly property bool on: frames.f.back === modelData[0]
                                        objectName: "back " + modelData[0]
                                        visible: modelData[0] !== "wall" || (frames.f.wall ?? "") !== ""
                                        width: 48; height: 32
                                        hint: modelData[1]
                                        onClicked: frames.set("back", modelData[0])
                                        Rectangle {
                                            anchors.fill: parent; radius: Look.round(8); clip: true
                                            color: back.modelData[0] === "plain" ? root.colour(frames.f.from) : "transparent"
                                            gradient: back.modelData[0] === "theme" ? shades : null
                                            Gradient { id: shades; orientation: Gradient.Horizontal; GradientStop { position: 0; color: Look.accent } GradientStop { position: 1; color: Look.bg } }
                                            Loader { anchors.fill: parent; active: back.modelData[0] === "wall" && (frames.f.wall ?? "") !== ""; sourceComponent: Thumb { file: frames.f.wall } }
                                            Glyph { anchors.centerIn: parent; visible: back.modelData[0] === "none"; text: "\u{F073A}"; color: Look.dim }
                                        }
                                        Rectangle { anchors.fill: parent; radius: Look.round(8); color: "transparent"; border { width: back.on ? 2 : 1; color: Look.fade(back.on || back.activeFocus ? Look.accent : Look.line, back.on || back.hot ? 1 : 0.6) } }
                                    }
                                }
                            }
                            Fold {
                                shown: frames.f.back === "plain"
                                Loader { width: parent.width; height: item?.height ?? 0; active: frames.f.back === "plain"; sourceComponent: Hues { value: root.studio.hex(root.colour(frames.f.from)); onChosen: c => frames.set("from", root.studio.bytes(c)) } }
                            }
                            component Part: Item {
                                id: part
                                property string key
                                property string name
                                width: parent.width; height: 24
                                Small { anchors.verticalCenter: parent.verticalCenter; px: 12; color: Look.dim; text: part.name }
                                Slide { objectName: "frame " + part.key; Accessible.name: part.name; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 140; value: frames.f[part.key] ?? 0; onMoved: v => frames.set(part.key, v) }
                            }
                            Part { key: "pad"; name: "Room" }
                            Part { key: "round"; name: "Corners" }
                            Part { key: "shadow"; name: "Shadow" }
                        }
                    }
                }
            }
        }
    }
    function colour(c) { return c ? Qt.rgba(c[0] / 255, c[1] / 255, c[2] / 255, 1) : Look.bg }

    // ---- above ----

    Row {
        id: head
        anchors { right: parent.right; top: parent.top; margins: 10 }
        spacing: 2
        Key { objectName: "undo"; glyph: "\u{F054C}"; words: "Undo" + (root.sheet.undo ? ": " + root.sheet.undo : ""); key: "Ctrl Z"; enabled: root.sheet.undo !== ""; onClicked: root.studio.undo(true) }
        Key { objectName: "redo"; glyph: "\u{F044E}"; words: "Redo" + (root.sheet.redo ? ": " + root.sheet.redo : ""); key: "Ctrl Shift Z"; enabled: root.sheet.redo !== ""; onClicked: root.studio.undo(false) }
        Item { width: 8; height: 1 }
        Key { objectName: "panel"; glyph: "\u{F1542}"; words: root.panel ? "Hide what is on the right" : "How it is drawn"; key: "F9"; on: root.panel; onClicked: root.panel = !root.panel }
        Key { objectName: "close"; glyph: "\u{F0156}"; words: "Close"; key: "Esc"; onClicked: root.Window.window.close() }
    }
    Item { // what it is, and something to hold the window by
        anchors { left: rail.right; leftMargin: 20; right: head.left; rightMargin: 12; top: parent.top }
        height: 50
        DragHandler { target: null; onActiveChanged: if (active) root.Window.window.startSystemMove() }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14
            Words { id: title; width: Math.min(implicitWidth, parent.parent.width - 130); elide: Text.ElideRight; text: root.sheet.title || "Picture"; color: Look.fg }
            Small { mono: true; px: 12; anchors.verticalCenter: parent.verticalCenter; color: Look.dim; text: Math.round(root.part_[2] + root.pad * 2) + " × " + Math.round(root.part_[3] + root.pad * 2) }
        }
    }

    // ---- below: how large it is seen, and where it goes ----

    Item {
        id: foot
        anchors { left: rail.right; leftMargin: 14; right: parent.right; rightMargin: 14; bottom: parent.bottom }
        height: 54
        Row {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            spacing: 0
            Key { objectName: "smaller"; glyph: "\u{F06EC}"; words: "Smaller"; key: "Ctrl -"; onClicked: root.size(root.zoom / 1.25) }
            Tap {
                objectName: "zoom"
                width: 56; height: 32
                hint: root.fitted ? "Its real size · Ctrl 1" : "All of it · Ctrl 0"
                onClicked: if (root.fitted) root.size(1 / root.fine); else root.whole()
                Small { anchors.centerIn: parent; mono: true; px: 12; text: Math.round(root.zoom * root.fine * 100) + "%"; color: parent.hot ? Look.accent : Look.dim }
            }
            Key { objectName: "larger"; glyph: "\u{F06ED}"; words: "Larger"; key: "Ctrl +"; onClicked: root.size(root.zoom * 1.25) }
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 4
            Press { objectName: "words"; glyph: "\u{F113D}"; words: root.width > 1120 ? "Words" : ""; hint: words ? "" : "Copy the words in it"; enabled: !root.busy && ((Rt.state.can?.words || Rt.state.can?.codes) ?? false); onClicked: root.read() }
            Press {
                id: dots
                objectName: "hand"
                glyph: "\u{F01DB}"; hint: "Drag it into another window"; enabled: !root.busy
                onClicked: root.win.say("Hold it and drag it into the other window")
                Drag.dragType: Drag.Automatic; Drag.supportedActions: Qt.CopyAction
                Drag.imageSourceSize: Qt.size(240, 160)
                Drag.onDragFinished: Drag.active = false
                DragHandler {
                    id: pulled
                    target: null
                    // First it has to be a file. Who has let go by then gets nothing.
                    onActiveChanged: if (active) root.win.ask("out", { to: "hand" }).then(r => {
                        if (!r || !pulled.active) return;
                        const at = "file://" + encodeURI(r.file);
                        dots.Drag.mimeData = { "text/uri-list": at + "\r\n", "text/plain": at };
                        dots.Drag.imageSource = "file://" + root.sheet.file;
                        dots.Drag.active = true;
                    })
                }
            }
            Press { objectName: "folder"; visible: root.file !== ""; glyph: "\u{F0DCF}"; hint: "Show it in its folder"; onClicked: root.win.ask("folder", root.file) }
            Press { objectName: "path"; visible: root.file !== ""; glyph: "\u{F0339}"; hint: "Copy its path"; onClicked: root.win.ask("words.copy", root.file).then(() => root.win.say("The path is copied")) }
            Press { objectName: "save as"; glyph: "\u{F0CFC}"; words: root.width > 1020 ? "Save as" : ""; hint: words ? "" : "Save as · Ctrl Shift S"; enabled: !root.busy; onClicked: root.saveAs() }
            Press { objectName: "save"; glyph: "\u{F0818}"; words: "Save"; enabled: !root.busy; onClicked: root.out({ to: "save" }) }
            Press { objectName: "copy"; glyph: "\u{F018F}"; words: "Copy"; tone: "main"; enabled: !root.busy; onClicked: root.out({ to: "copy" }) }
        }
    }
    property bool busy: false
    function out(how, then) {
        studio.finish();
        if (busy) return;
        busy = true;
        win.ask("out", how).then(r => { busy = false; if (!r) return; if (r.file) file = r.file; if (then) then(r); else win.say(r.words) });
    }
    function saveAs() { win.choose({ title: "Save the picture", save: true, name: (sheet.title || "picture").replace(/[\/\0]/g, "-") + ".png" }).then(all => { if (all.length) out({ to: "as", file: /\.(png|jpe?g|webp)$/i.test(all[0]) ? all[0] : all[0] + ".png" }) }) }
    function read() { win.found = null; win.modal = "found"; win.ask("out", { to: "words" }).then(r => { if (r) win.found = r; else win.modal = "" }) }

    // ---- by keys ----

    Keys.onReleased: event => { if (event.key === Qt.Key_Space && !event.isAutoRepeat) about.space = false }
    Keys.onPressed: event => event.accepted = key(event)
    function key(event) {
        // What is typed into a field is not for the picture, not even what the field does not want.
        if (root.Window.activeFocusItem?.cursorPosition !== undefined && !studio.typing) { if (event.key === Qt.Key_Escape) hold(); return event.key === Qt.Key_Escape }
        const ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier, alt = event.modifiers & Qt.AltModifier;
        if (cropping) {
            const c = cropper.item, far = shift ? 10 : 1;
            switch (event.key) {
            case Qt.Key_Escape: studio.pick("select"); return true;
            case Qt.Key_Return: case Qt.Key_Enter: c.apply(); return true;
            case Qt.Key_Left: c.nudge(-far, 0, alt); return true;
            case Qt.Key_Right: c.nudge(far, 0, alt); return true;
            case Qt.Key_Up: c.nudge(0, -far, alt); return true;
            case Qt.Key_Down: c.nudge(0, far, alt); return true;
            }
        }
        if (event.key === Qt.Key_Escape) { if (!studio.cancel()) { if (studio.tool !== "select") studio.pick("select"); else root.Window.window.close() } return true }
        if (studio.key(event)) return true;
        if (event.key === Qt.Key_F9) { panel = !panel; return true }
        if (event.key === Qt.Key_Space) { if (!event.isAutoRepeat) about.space = true; return true }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { out({ to: "copy" }, () => win.leave()); return true }
        if (ctrl) {
            switch (event.key) {
            case Qt.Key_C: out({ to: "copy" }); return true;
            case Qt.Key_S: if (shift) saveAs(); else out({ to: "save" }); return true;
            case Qt.Key_V: replace("paste", null); return true;
            case Qt.Key_T: read(); return true;
            case Qt.Key_0: whole(); return true;
            case Qt.Key_1: size(1 / fine); return true;
            case Qt.Key_Plus: case Qt.Key_Equal: size(zoom * 1.25); return true;
            case Qt.Key_Minus: size(zoom / 1.25); return true;
            }
            return false;
        }
        if (event.text === "[" || event.text === "]") { win.ask("turn", event.text === "]"); return true }
        const tool = Tools.byKey(event.text.toUpperCase());
        if (tool && !alt) { studio.pick(tool.id); return true }
        return false;
    }
}
