import QtQuick
import Qt5Compat.GraphicalEffects
import qs.core

// Original marks from the OpenAI cloud-environment plugin (assets/codex.svg),
// https://claude.com/icon.svg and https://zcode.z.ai/favicon-192x192.png.
Image {
    id: root
    required property string brand
    property color ink: Theme.neon
    property int size: 18
    width: size
    height: size
    sourceSize: Qt.size(64, 64)
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true
    source: Qt.resolvedUrl("../assets/icons/" + brand + (brand === "zcode" ? ".png" : ".svg"))
    // Codex ships a monochrome currentColor SVG. The other two supply their own colors.
    layer.enabled: brand === "codex"
    layer.effect: ColorOverlay { color: root.ink }
}
