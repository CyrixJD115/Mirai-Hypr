import qs.core
import qs.services

QuickToggleModel {
    name: Translation.tr("Game mode")
    toggled: Settings.o.gameMode
    icon: "gamepad"
    statusText: toggled ? (Motion.game ? "Active" : "Automatic") : Translation.tr("Off")
    mainAction: () => Settings.o.gameMode = !Settings.o.gameMode
    tooltipText: Translation.tr("Game mode")
}
