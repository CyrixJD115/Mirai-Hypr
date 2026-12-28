import qs.core
import qs.parts
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

RippleButton {
    id: button

    property string buttonIcon
    property string buttonText
    property bool keyboardDown: false
    property real size: 120

    buttonRadius: (button.focus || button.down) ? size / 2 : Appearance.rounding.verylarge
    readonly property bool lit: button.down || button.keyboardDown || button.focus || button.hovered
    Backing { id: back; cut: 18; unfold: true; flat: true; glow: button.lit ? 1 : 0.4; lit: button.lit ? 1 : 0; tone: button.lit ? Theme.neon : Theme.peri }
    colBackground: Settings.o.hologram ? "transparent" : button.keyboardDown ? Appearance.colors.colSecondaryContainerActive : 
        button.focus ? Appearance.colors.colPrimary : 
        Appearance.colors.colSecondaryContainer
    colBackgroundHover: Settings.o.hologram ? "transparent" : Appearance.colors.colPrimary
    colRipple: Appearance.colors.colPrimaryActive
    property color colText: Settings.o.hologram ? (lit ? Theme.neon : Theme.fg) : (button.down || button.keyboardDown || button.focus || button.hovered) ?
        Appearance.m3colors.m3onPrimary : Appearance.colors.colOnLayer0

    Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
    background.implicitHeight: size
    background.implicitWidth: size

    Behavior on buttonRadius {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            keyboardDown = true
            button.clicked()
            event.accepted = true;
        }
    }
    Keys.onReleased: (event) => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            keyboardDown = false
            event.accepted = true;
        }
    }

    contentItem: Reveal {
        frame: back
        MaterialSymbol {
            id: icon
            anchors.fill: parent
            color: button.colText
            horizontalAlignment: Text.AlignHCenter
            iconSize: 45
            text: buttonIcon
        }
    }

    StyledToolTip {
        text: buttonText
    }

}
