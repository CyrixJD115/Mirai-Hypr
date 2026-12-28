import QtQuick
import Fyzen.Explorer 1.0
import "../components"

Item {
    id: panel

    property bool expanded: false
    property bool maximized: false
    property string directory: ""
    property int fontSize: 13
    property real wheelSpeed: 1
    property string toggleShortcut: "F4"
    property string maximizeShortcut: "Ctrl+Shift+F4"
    property int zoom: 0
    property var sessions: []
    property int current: 0
    readonly property Terminal terminal: sessions[current] || null
    readonly property bool terminalFocused: !!terminal && terminal.activeFocus
    readonly property bool running: sessions.some(t => t.running)
    readonly property bool busy: sessions.some(t => t.busy)
    readonly property int pixels: Math.min(32, Math.max(8, fontSize + zoom))
    readonly property color indicator: !terminal || !terminal.running ? Tema.texto3
        : terminal.busy || flash.running ? Tema.alerta : Tema.sucesso

    signal hideRequested()
    signal heightRequested(real pixels)
    signal toggleMaximized()

    function focusTerminal() {
        if (terminal && expanded) terminal.forceActiveFocus()
    }
    function activate(index) {
        confirmClose.stop()
        current = index
        focusTerminal()
    }
    // Never "cd" by typing into a PTY. A running shell may have text on its
    // command line, or an interactive application may be reading stdin.
    function newHere(path) {
        const view = sessionFactory.createObject(viewport)
        if (!view) return
        sessions = sessions.concat([view])
        activate(sessions.length - 1)
        view.openAt(path || "")
        focusTerminal()
    }
    function openAt(path) {
        if (!terminal) newHere(path)
        else if (!terminal.running) terminal.openAt(path || "")
        else if (path && terminal.directory !== path) newHere(path)
        focusTerminal()
    }
    function closeSession() {
        if (!terminal) return
        if (terminal.running && !confirmClose.running) {
            confirmClose.start()
            return
        }
        const previous = terminal
        sessions = sessions.filter(t => t !== previous)
        previous.destroy()
        activate(Math.min(current, Math.max(0, sessions.length - 1)))
        if (!sessions.length) hideRequested()
    }
    function scaleBy(amount) {
        zoom = Math.min(32, Math.max(8, pixels + amount)) - fontSize
    }
    onExpandedChanged: if (!expanded) confirmClose.stop()
    onFontSizeChanged: zoom = 0
    Timer { id: flash; interval: 240 }
    Timer { id: confirmClose; interval: 3000 }

    Chanfro {
        anchors.fill: parent
        preenchimento: Tema.base
        borda: panel.terminalFocused ? Tema.linhaMarca : Tema.linha
    }
    Rectangle {
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 1 }
        height: 35
        color: Tema.painel
    }
    MouseArea {
        id: grip
        width: parent.width
        height: 7
        cursorShape: Qt.SizeVerCursor
        hoverEnabled: true
        property real startY
        property real startHeight
        onPressed: mouse => {
            startY = mapToItem(null, 0, mouse.y).y
            startHeight = panel.height
        }
        onPositionChanged: mouse => {
            if (pressed) panel.heightRequested(startHeight + startY - mapToItem(null, 0, mouse.y).y)
        }
        onDoubleClicked: panel.toggleMaximized()
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.containsMouse || parent.pressed ? 120 : 56
            height: 2
            color: parent.containsMouse || parent.pressed ? Tema.destaque : Tema.texto3
            Behavior on width { NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Tema.rapido } }
        }
    }
    component Action: Item {
        id: action
        required property string label
        required property string hint
        property color tint: Tema.texto2
        signal invoked()
        height: 24
        width: Math.max(24, caption.implicitWidth + 14)
        opacity: enabled ? 1 : 0.42
        scale: Tema.full && hit.pressed ? 0.93 : 1
        Behavior on scale { NumberAnimation { duration: Tema.micro } }
        Behavior on opacity { NumberAnimation { duration: Tema.rapido } }
        Accessible.role: Accessible.Button
        Accessible.name: hint
        Accessible.onPressAction: if (enabled) invoked()
        Chanfro {
            anchors.fill: parent
            corte: 4
            preenchimento: hit.pressed ? Tema.pressionado : hit.containsMouse ? Tema.hover : "transparent"
            borda: hit.containsMouse ? Tema.linhaMarca : "transparent"
            Behavior on preenchimento { ColorAnimation { duration: Tema.rapido } }
            Behavior on borda { ColorAnimation { duration: Tema.rapido } }
        }
        Text {
            id: caption
            anchors.centerIn: parent
            text: action.label
            textFormat: Text.PlainText
            color: hit.containsMouse ? Tema.destaque : action.tint
            font { family: Tema.fMono; pixelSize: action.label.length === 1 ? 15 : 11; bold: true }
        }
        MouseArea {
            id: hit
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: action.invoked()
        }
        DicaTexto {
            texto: action.hint; sobre: hit.containsMouse; acima: !panel.maximized
            // Keep the full shortcut visible even on the outermost buttons.
            anchors.horizontalCenter: undefined
            readonly property real buttonX: action.parent.x + action.x
            x: Math.max(-buttonX, Math.min((action.width - width) / 2, panel.width - buttonX - width))
        }
    }

    Row {
        id: identity
        x: 10; y: 8; spacing: 4; z: 1
        Rectangle {
            width: 7; height: 7; y: 8; radius: 4
            color: panel.indicator
            Behavior on color { ColorAnimation { duration: Tema.rapido } }
        }
        Action {
            label: panel.width < 640 ? ">_" : "TERMINAL"
            tint: panel.terminalFocused ? Tema.destaque : Tema.texto
            hint: "Focus terminal"
            onInvoked: panel.focusTerminal()
        }
        Action {
            visible: panel.sessions.length > 1
            label: "‹"
            hint: "Previous terminal"
            onInvoked: panel.activate((panel.current + panel.sessions.length - 1) % panel.sessions.length)
        }
        Text {
            visible: panel.sessions.length > 1
            height: 24
            text: (panel.current + 1) + "/" + panel.sessions.length
            verticalAlignment: Text.AlignVCenter
            font { family: Tema.fMono; pixelSize: 11 }
            color: Tema.secundaria
        }
        Action {
            visible: panel.sessions.length > 1
            label: "›"
            hint: "Next terminal"
            onInvoked: panel.activate((panel.current + 1) % panel.sessions.length)
        }
    }
    Text {
        anchors { left: identity.right; right: controls.left; margins: 8 }
        y: 8; height: 24
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideMiddle
        textFormat: Text.PlainText
        font { family: Tema.fMono; pixelSize: 12 }
        color: confirmClose.running || (panel.terminal && panel.terminal.status) ? Tema.alerta : Tema.texto2
        text: confirmClose.running ? "End shell and all its jobs?" : panel.terminal
            ? panel.terminal.status || panel.terminal.directory : ""
        MouseArea {
            anchors.fill: parent
            onClicked: panel.focusTerminal()
        }
    }
    Row {
        id: controls
        anchors { right: parent.right; rightMargin: 8 }
        y: 8; spacing: 2; z: 1
        Action {
            label: "+ NEW HERE"
            hint: "New shell in the current folder"
            tint: Tema.secundaria
            onInvoked: panel.newHere(panel.directory)
        }
        Action {
            visible: panel.width >= 650
            label: "COPY"
            hint: "Copy selection · Ctrl+Shift+C"
            enabled: !!panel.terminal && panel.terminal.hasSelection
            onInvoked: { panel.terminal.copy(); panel.focusTerminal() }
        }
        Action {
            visible: panel.width >= 650
            label: "PASTE"
            hint: "Paste · Ctrl+Shift+V"
            enabled: !!panel.terminal && panel.terminal.running
            onInvoked: { panel.terminal.paste(); panel.focusTerminal() }
        }
        Action {
            visible: panel.width >= 650
            label: "CLEAR"
            hint: "Clear screen and history · Ctrl+Shift+K"
            enabled: !!panel.terminal
            onInvoked: { panel.terminal.clear(); panel.focusTerminal() }
        }
        Action {
            visible: panel.width >= 850
            label: "−"
            enabled: panel.pixels > 8
            hint: "Smaller text"
            onInvoked: panel.scaleBy(-1)
        }
        Action {
            visible: panel.width >= 850
            label: panel.pixels + "px"
            hint: "Reset text size"
            onInvoked: panel.zoom = 0
        }
        Action {
            visible: panel.width >= 850
            label: "+"
            enabled: panel.pixels < 32
            hint: "Larger text"
            onInvoked: panel.scaleBy(1)
        }
        Action {
            label: confirmClose.running ? "END JOBS" : "END"
            hint: "Close current shell"
            tint: confirmClose.running ? Tema.alerta : Tema.texto2
            onInvoked: panel.closeSession()
        }
        Action {
            objectName: "terminalMaximize"
            label: "↕"
            hint: (panel.maximized ? "Restore terminal" : "Maximize terminal") + (panel.maximizeShortcut ? " · " + panel.maximizeShortcut : "")
            onInvoked: panel.toggleMaximized()
        }
        Action {
            label: "×"
            hint: "Hide · " + panel.toggleShortcut
            onInvoked: panel.hideRequested()
        }
    }
    Item {
        id: viewport
        anchors { fill: parent; topMargin: 41; bottomMargin: 5; leftMargin: 10; rightMargin: 13 }
        clip: true
    }
    Component {
        id: sessionFactory
        Terminal {
            id: session
            anchors.fill: parent
            visible: panel.terminal === session
            onVisibleChanged: if (visible && panel.sessions.length > 1 && !Tema.reduzir) sessionFade.restart()
            NumberAnimation {
                id: sessionFade
                target: session; property: "opacity"
                from: 0.35; to: 1; duration: Tema.rapido; easing.type: Easing.OutCubic
            }
            font { family: Tema.fMono; pixelSize: panel.pixels }
            shortcuts: [panel.toggleShortcut, panel.maximizeShortcut]
            wheelSpeed: panel.wheelSpeed
            background: Tema.base
            foreground: Tema.texto
            accent: Tema.destaque
            onZoomRequested: amount => panel.scaleBy(amount)
            onBell: if (visible) flash.restart()
        }
    }
    MouseArea {
        id: scrollbar
        anchors { right: parent.right; top: viewport.top; bottom: viewport.bottom; rightMargin: 2 }
        width: 10
        hoverEnabled: true
        visible: !!view && view.scrollback > 0
        readonly property Terminal view: panel.terminal
        readonly property real travel: Math.max(1, height - thumb.height)
        property real grab
        onPressed: mouse => {
            grab = mouse.y >= thumb.y && mouse.y <= thumb.y + thumb.height ? mouse.y - thumb.y : thumb.height / 2
            seek(mouse.y)
        }
        onPositionChanged: mouse => { if (pressed) seek(mouse.y) }
        function seek(at) {
            if (view) view.scroll(Math.round((1 - (at - grab) / travel) * view.scrollback) - view.offset)
        }
        Rectangle {
            id: thumb
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.containsMouse ? 6 : 4; radius: 2
            Behavior on width { NumberAnimation { duration: Tema.micro } }
            height: parent.view ? Math.max(20, parent.height * parent.view.rows / (parent.view.rows + parent.view.scrollback)) : 0
            y: parent.view && parent.view.scrollback ? parent.travel * (1 - parent.view.offset / parent.view.scrollback) : 0
            color: parent.pressed || parent.containsMouse ? Tema.destaque : Tema.texto3
        }
    }
}
