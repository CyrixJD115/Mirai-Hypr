import QtQuick
import "../components"

// Den supplies defaults. Only the rows the user changes are stored locally.
Modal {
    id: sheet
    largura: 844
    titulo: "Explorer settings"
    codigo: opcoes.classic ? "CYBERKDE" : manager + "   /   " + arquivos.paleta.nome
    readonly property string manager: arquivos.theme.managed ? "DEN" : "FYZEN"
    readonly property var local: arquivos.theme.local || {}
    readonly property var profile: arquivos.profile
    readonly property bool custom: Object.keys(local).length > 0
    onCancelado: fechar()
    function set(key, val) { arquivos.customize(key, val) }

    component Label: Item {
        required property string label
        property string option: ""
        width: 146; height: 32
        Text {
            x: 2; anchors.verticalCenter: parent.verticalCenter; text: parent.label
            font.family: Tema.fTexto; font.pixelSize: 13; color: Tema.texto
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
            visible: Object.keys(sheet.local).includes(parent.option)
            text: "↶"; color: reset.containsMouse ? Tema.secundaria : Tema.destaque; font.pixelSize: 17
            MouseArea {
                id: reset; anchors.fill: parent; anchors.margins: -4
                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: sheet.set(parent.parent.option, null)
            }
            DicaTexto { sobre: reset.containsMouse; texto: "Restore default" }
        }
    }

    Column {
        visible: !opcoes.classic
        width: parent.width; spacing: 9
        Row {
            Label { label: "Color palette"; option: "theme" }
            SettingsChoice {
                unit: 70; option: "theme"
                labels: ["Desktop", "Mirai", "Furarchy", "Aurora", "Ember", "Midnight", "Navy", "Synth", "Twilight"]
                swatches: ["", "#7BF4DB", "#00E0F0", "#3CF0B0", "#FF8A3C", "#ADBAFF", "#57D4FF", "#F45CD0", "#FFA6CC"]
                values: ["desktop", "mirai", "furarchy-vortex", "furarchy-aurora", "furarchy-ember", "furarchy-midnight", "furarchy-navy", "furarchy-synth", "furarchy-twilight"]
            }
        }
        Row {
            Label { label: "Motion"; option: "motion" }
            SettingsChoice { option: "motion"; labels: ["Full", "Subtle", "Off"]; values: ["full", "subtle", "off"] }
            Item { width: 36; height: 1 }
            Label { label: "Speed"; option: "speed" }
            SettingsStepper { option: "speed"; min: 0.5; max: 2; increment: 0.1 }
        }
        Row {
            Label { label: opcoes.hyprland ? "In-app reveal" : "Window reveal"; option: "reveal" }
            SettingsChoice { unit: 117; option: "reveal"; labels: ["Unfold", "Sweep", "Scan", "Fade"]; values: ["unfold", "sweep", "scan", "fade"] }
            Item { width: 12; height: 1 }
            Botao {
                text: "Preview"; tamanho: 11; width: 143; height: 32; habilitado: !Tema.reduzir
                onClicado: Ds.janela.replayReveal()
            }
        }
        Row {
            Label { label: "Frame"; option: "hologram" }
            SettingsChoice { unit: 145; option: "hologram"; labels: ["Hologram", "Plain"]; values: [true, false] }
            Item { width: 36; height: 1 }
            Label { label: "Terminal text"; option: "terminalFont" }
            SettingsStepper { option: "terminalFont"; min: 9; max: 22; increment: 1 }
        }
        Rectangle { height: 1; width: parent.width; color: Tema.linhaMarca }
        Row {
            Label { label: "Default view"; option: "view" }
            SettingsChoice { unit: 80; option: "view"; labels: ["Last used", "Stacks", "List", "Grid", "Racks"]; values: ["last", "stacks", "list", "grid", "racks"] }
            Item { width: 15; height: 1 }
            Marcador {
                anchors.verticalCenter: parent.verticalCenter
                texto: "Remember per folder"; marcado: arquivos.lembrarVisaoPorPasta
                onMarcadoChanged: if (sheet.aberto) arquivos.lembrarVisaoPorPasta = marcado
            }
        }
        Row {
            Label { label: "Places"; option: "places" }
            SettingsChoice { unit: 145; option: "places"; labels: ["Show", "Hide"]; values: [true, false] }
            Item { width: 36; height: 1 }
            Label { label: "Details"; option: "details" }
            SettingsChoice { unit: 75; option: "details"; labels: ["Show", "Hide"]; values: [true, false] }
        }
        Leitura {
            width: parent.width; tamanho: 12
            text: Tema.reduzir && sheet.profile.motion !== "off" ? "Desktop motion is paused. Your animation choices will resume with the desktop."
                : arquivos.theme.managed ? "Unchanged settings follow Den. Use ↶ to reconnect an individual setting."
                : "Settings apply immediately to all Fyzen windows and are saved for this account."
        }
    }
    Leitura { visible: !!opcoes.classic; width: parent.width; text: "Classic mode uses CyberKDE colors. Open Fyzen without --cyberkde to customize the theme and motion." }
    acoes: [
        Botao { visible: !opcoes.classic; text: "Icons & scrolling"; tamanho: 12; onClicado: { sheet.fechar(); Ds.janela.browserSettings.show() } },
        Botao { visible: !opcoes.classic; text: arquivos.theme.managed ? "Follow Den" : "Reset defaults"; tipo: "sutil"; habilitado: sheet.custom; tamanho: 12; onClicado: sheet.set("reset", null) },
        Botao { text: "Edit menus"; tamanho: 12; onClicado: { sheet.fechar(); Ds.janela.menuCustomizer.openFor("file") } },
        Botao { text: "Shortcuts"; tamanho: 12; onClicado: { sheet.fechar(); Ds.janela.abrirAtalhos() } },
        Botao { text: "Done"; tipo: "primario"; tamanho: 12; onClicado: sheet.fechar() }
    ]
}
