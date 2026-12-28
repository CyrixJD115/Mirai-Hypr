import qs.core
import qs.modules.common.widgets
import qs.services

QuickToggleButton {
    buttonIcon: "gamepad"
    toggled: Settings.o.gameMode
    onClicked: Settings.o.gameMode = !Settings.o.gameMode
    StyledToolTip { text: Translation.tr("Game mode") }
}
