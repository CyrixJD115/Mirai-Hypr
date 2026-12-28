pragma Singleton
import QtQuick
import Quickshell

// How the dial looks. The clock widget fills this in from its own settings.
Singleton {
    property int sides: 14
    property string dialNumberStyle: "full"
    property string hourHandStyle: "fill"
    property string minuteHandStyle: "medium"
    property string secondHandStyle: "dot"
    property string dateStyle: "bubble"
    property bool timeIndicators: true
    property bool hourMarks: false
    property bool constantlyRotate: false
    property bool useSineCookie: false
    property bool seconds: false
    readonly property bool aiStyling: false
}
