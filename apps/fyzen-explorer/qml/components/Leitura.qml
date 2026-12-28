import QtQuick

Text {
    textFormat: Text.PlainText
    property int tamanho: 13
    font.family: Tema.fTexto
    font.pixelSize: tamanho
    color: Tema.texto2
    wrapMode: Text.Wrap
    lineHeight: 1.15
}
