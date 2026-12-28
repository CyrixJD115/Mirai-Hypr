import QtQuick
import "../components"

Row {
    id: step
    required property string option
    required property real min
    required property real max
    required property real increment
    readonly property real value: Number(arquivos.profile[option] || min)
    function change(by) { arquivos.customize(option, Math.max(min, Math.min(max, Math.round((value + by) * 100) / 100))) }
    Botao { text: "−"; width: 36; height: 32; habilitado: step.value > step.min; onClicado: step.change(-step.increment) }
    Codigo {
        width: 78; height: 32; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        text: step.option !== "terminalFont" ? step.value.toFixed(2) + "×" : step.value + " px"
        color: Tema.destaque; tamanho: 12
    }
    Botao { text: "+"; width: 36; height: 32; habilitado: step.value < step.max; onClicado: step.change(step.increment) }
}
