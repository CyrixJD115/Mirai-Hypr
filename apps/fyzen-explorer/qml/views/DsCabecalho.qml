import QtQuick
import "../components"

Item {
    id: c
    height: 28
    property string codigo: arquivos.aba ? arquivos.aba.codigo : ""
    property date agora: new Date()
    Timer { interval: 1000; running: true; repeat: true; onTriggered: c.agora = new Date() }
    readonly property string corp: (arquivos.paleta && arquivos.paleta.nome) ? arquivos.paleta.nome : "CYBERKDE"
    readonly property string icone: arquivos.paleta && arquivos.paleta.icon
        ? Native.uri(arquivos.paleta.icon) : ""

    // Reach into the corner, so the pointer can simply be thrown there.
    Item {
        id: fechar
        objectName: "closeWindow"
        anchors.right: parent.right
        width: 36; height: parent.height
        Accessible.role: Accessible.Button
        Accessible.name: "Close window"
        Accessible.onPressAction: Ds.janela.close()
        Rectangle {
            x: 5; anchors.verticalCenter: parent.verticalCenter
            width: 22; height: 20; radius: 4
            color: Tema.alfa(Tema.alerta, toque.pressed ? 0.7 : sobre.hovered ? 0.5 : 0.2)
            border.color: Tema.alerta
            scale: toque.pressed && Tema.full ? 0.94 : 1
            Behavior on color { ColorAnimation { duration: Tema.rapido } }
            Text { textFormat: Text.PlainText; anchors.centerIn: parent; text: "✕"; font.pixelSize: 13; font.bold: true; color: Tema.texto }
        }
        HoverHandler { id: sobre; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: toque; onTapped: Ds.janela.close() }
    }
    Row {
        x: 14; anchors.verticalCenter: parent.verticalCenter
        spacing: 10
        Text { textFormat: Text.PlainText; text: "FYZEN EXPLORER"; font.family: Tema.fIdentidade; font.pixelSize: 11; font.bold: true; font.letterSpacing: 1; color: Tema.destaque; anchors.verticalCenter: parent.verticalCenter }
        Codigo { text: "◆"; color: Tema.destaque; tamanho: 9; anchors.verticalCenter: parent.verticalCenter }
        Row {
            id: atividade
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            readonly property bool lendo: !!arquivos.aba && arquivos.aba.carregando
            property int passo: 0
            Timer { interval: 110; repeat: true; running: atividade.lendo && arquivos.movimento !== "minimo"; onTriggered: atividade.passo = (atividade.passo + 1) % 3 }
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    width: 4; height: 4
                    color: atividade.lendo && (atividade.passo === index || arquivos.movimento === "minimo") ? Tema.secundaria : Tema.alfa(Tema.destaque, 0.25)
                }
            }
        }
    }
    Row {
        anchors.centerIn: parent
        visible: !Tema.desktop
        spacing: 28
        Text { textFormat: Text.PlainText; text: "RESOURCES MANAGER"; font.family: Tema.fRotulo; font.pixelSize: 13; font.weight: Font.DemiBold; font.letterSpacing: 1.5; color: Tema.destaque }
        Text { textFormat: Text.PlainText; text: "LOG ANALYTICS " + c.codigo.replace("0x", "").slice(0, 4); font.family: Tema.fRotulo; font.pixelSize: 13; font.weight: Font.DemiBold; font.letterSpacing: 1.5; color: Tema.destaque }
    }
    Row {
        visible: Tema.desktop
        anchors.centerIn: parent
        spacing: 6
        component HeaderAction: Item {
            id: button
            property string label
            property string key
            property bool selected: false
            property color tone: Tema.destaque
            signal clicked()
            width: title.width + 20; height: 23
            Accessible.role: Accessible.Button
            Accessible.name: label
            Accessible.onPressAction: clicked()
            scale: tap.pressed && Tema.full ? 0.94 : 1
            Behavior on scale { NumberAnimation { duration: Tema.micro } }
            Rectangle {
                anchors.fill: parent; radius: 4
                color: button.selected ? Tema.alfa(button.tone, 0.2) : over.hovered ? Tema.hover : "transparent"
                Behavior on color { ColorAnimation { duration: Tema.rapido } }
            }
            Row {
                id: title; anchors.centerIn: parent; spacing: 7
                Rotulo { text: button.label; tamanho: 12; color: over.hovered || button.selected ? button.tone : Tema.texto2 }
                Codigo { visible: c.width > 1170; text: button.key; tamanho: 9; anchors.verticalCenter: parent.verticalCenter; color: button.tone }
            }
            HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: tap; onTapped: button.clicked() }
        }
        HeaderAction { label: "Commands"; key: arquivos.atalhos.commands; onClicked: Ds.janela.openCommands() }
        HeaderAction { label: "Terminal"; key: arquivos.atalhos.terminal; selected: !!Ds.janela && Ds.janela.terminalOpen; onClicked: Ds.janela.toggleTerminal() }
        HeaderAction { label: "Settings"; key: arquivos.atalhos.settings; onClicked: Ds.janela.openSettings() }
        HeaderAction {
            objectName: "adminMode"
            // Unlocked means that the next request for root needs no password.
            label: arquivos.adminAsking ? "Waiting for password" : arquivos.admin ? "Admin on" : arquivos.adminUnlocked ? "Admin ready" : "Admin"
            key: arquivos.atalhos.admin
            tone: Tema.alerta
            selected: arquivos.admin || arquivos.adminUnlocked || arquivos.adminAsking
            onClicked: Ds.janela.alternarAdmin()
        }
    }
    Row {
        anchors.right: fechar.left; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter
        spacing: 10
        CodigoVivo { visible: !Tema.desktop || c.width > 1170; prefixo: "SYNC"; semente: parseInt((c.codigo || "0x0").replace("0x", ""), 16) || 0; anchors.verticalCenter: parent.verticalCenter }
        Text { textFormat: Text.PlainText; text: Qt.formatTime(c.agora, "HH:mm:ss"); font.family: Tema.fMono; font.pixelSize: 11; color: Tema.texto2; anchors.verticalCenter: parent.verticalCenter }
        Text { textFormat: Text.PlainText; text: c.corp + " THEME"; width: Math.min(implicitWidth, c.width * 0.14); elide: Text.ElideRight; font.family: Tema.fRotulo; font.pixelSize: 13; font.weight: Font.DemiBold; font.letterSpacing: 1.5; color: Tema.destaque; anchors.verticalCenter: parent.verticalCenter }
        Image { visible: c.icone !== "" && status === Image.Ready; source: c.icone; width: 18; height: 18; sourceSize: Qt.size(36, 36); fillMode: Image.PreserveAspectFit; anchors.verticalCenter: parent.verticalCenter }
    }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Tema.alfa(Tema.destaque, 0.35) }
}
