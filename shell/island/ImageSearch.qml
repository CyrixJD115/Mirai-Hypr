pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.core
import qs.parts
import qs.modules.common.utils

ColumnLayout {
    id: root
    readonly property bool ready: ScreenshotAction.provider !== "unsupported"
    spacing: 12
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Label { sign: true; text: "Provider"; Layout.preferredWidth: 105 }
        IslandButton {
            Layout.fillWidth: true
            symbol: "filter_center_focus"; text: "Google Lens"
            selected: ScreenshotAction.provider === "lens"
            onClicked: ScreenshotAction.provider = "lens"
        }
        IslandButton {
            Layout.fillWidth: true
            symbol: "image"; text: "SauceNAO"
            selected: ScreenshotAction.provider === "saucenao"
            onClicked: ScreenshotAction.provider = "saucenao"
        }
    }
    RowLayout {
        enabled: root.ready
        spacing: 6
        Label { sign: true; text: "Source"; Layout.preferredWidth: 105 }
        IslandButton {
            Layout.fillWidth: true
            symbol: "crop_free"; text: "Region"
            onClicked: IslandState.capture("rect")
        }
        IslandButton {
            Layout.fillWidth: true
            symbol: "lasso_select"; text: "Circle"
            onClicked: IslandState.capture("circle")
        }
        IslandButton {
            Layout.fillWidth: true
            symbol: "content_paste"; text: "Clipboard"
            onClicked: { IslandState.close(); ScreenshotAction.searchClipboard() }
        }
        IslandButton {
            Layout.fillWidth: true
            symbol: "folder_open"; text: "File"
            onClicked: { IslandState.close(); ScreenshotAction.searchFile() }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            text: root.ready ? "Sends the image to " + ScreenshotAction.providerName + " in your browser." : "Choose a provider for image uploads."
            font.pixelSize: 12; track: 0
            wrapMode: Text.Wrap
        }
        IslandButton { symbol: "text_fields"; text: "Copy text locally"; onClicked: IslandState.capture("ocr") }
    }
}
