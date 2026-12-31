pragma ComponentBehavior: Bound
import qs.core
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "calendar_layout.js" as CalendarLayout
import QtQuick
import QtQuick.Layouts

Item {
    id: root
    property int monthShift: 0
    // Invalidate a preloaded calendar at midnight, not on every clock tick.
    readonly property int day: DateTime.clock.date.getDate()
    readonly property int month: DateTime.clock.date.getMonth()
    readonly property int year: DateTime.clock.date.getFullYear()
    readonly property date viewingDate: new Date(year, month + monthShift, 1)
    readonly property var days: CalendarLayout.getCalendarLayout(viewingDate)
    focus: true

    Keys.onPressed: event => {
        if ((event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp)
            && event.modifiers === Qt.NoModifier) {
            monthShift += event.key === Qt.Key_PageDown ? 1 : -1
            event.accepted = true
        }
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: event => root.monthShift -= Math.sign(event.angleDelta.y)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 5
            CalendarHeaderButton {
                Layout.fillWidth: true
                clip: true
                buttonText: (root.monthShift !== 0 ? "• " : "") + root.viewingDate.toLocaleDateString(Qt.locale(), "MMMM yyyy")
                tooltipText: root.monthShift === 0 ? "" : Translation.tr("Jump to current month")
                downAction: () => root.monthShift = 0
            }
            CalendarHeaderButton {
                forceCircle: true
                downAction: () => root.monthShift--
                contentItem: MaterialSymbol {
                    text: "chevron_left"
                    iconSize: Appearance.font.pixelSize.larger
                    horizontalAlignment: Text.AlignHCenter
                    color: Appearance.colors.colOnLayer1
                }
            }
            CalendarHeaderButton {
                forceCircle: true
                downAction: () => root.monthShift++
                contentItem: MaterialSymbol {
                    text: "chevron_right"
                    iconSize: Appearance.font.pixelSize.larger
                    horizontalAlignment: Text.AlignHCenter
                    color: Appearance.colors.colOnLayer1
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 7
            uniformCellWidths: true
            columnSpacing: 4
            rowSpacing: 4
            Repeater {
                model: CalendarLayout.weekDays
                delegate: Text {
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    font.family: Appearance.font.family.main
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.capitalization: Style.caps ? Font.AllUppercase : Font.MixedCase
                    font.letterSpacing: Style.track / 1.4
                    color: Appearance.colors.colPrimary
                    text: Translation.tr(modelData)
                }
            }
            Repeater {
                model: 42
                delegate: CalendarDayButton {
                    required property int index
                    readonly property date dateValue: root.days[index]
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    day: String(dateValue.getDate())
                    inMonth: dateValue.getMonth() === root.viewingDate.getMonth()
                    today: inMonth && root.monthShift === 0 && dateValue.getDate() === root.day
                }
            }
        }
    }
}
