#!/usr/bin/env python3
"""Send Qt wheel events offscreen. Pass a binary path to exercise full views too."""

import os
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
from time import monotonic

from PyQt6.QtCore import QPoint, QPointF, Qt, QUrl
from PyQt6.QtGui import QGuiApplication, QWheelEvent
from PyQt6.QtQml import QQmlApplicationEngine
from PyQt6.QtQuick import QQuickWindow
from PyQt6.QtTest import QTest


QML = b"""
import QtQuick
import "views" as UI
import "components" as Style
Window {
    id: win
    width: 480; height: 320; visible: true
    property real speed: 1
    property bool reduced: false
    property int zoomSteps: 0
    function zoom(n) { zoomSteps += n }
    QtObject {
        id: arquivos
        property var profile: ({scrollSpeed: win.speed})
        property var abas: Array(40).fill({titulo:"Tab", caminho:"/tmp"})
        property int abaAtual: 0
        property bool dividido: false
        signal abasMudou()
    }
    Component.onCompleted: UI.Ds.janela = win
    Binding { target: Style.Tema; property: "reduzir"; value: win.reduced }
    Flickable {
        id: view
        anchors.fill: parent; clip: true
        topMargin: 16; bottomMargin: 18
        contentHeight: 50000
        boundsBehavior: Flickable.StopAtBounds
        Rectangle { width: view.width; height: 1200; color: "navy" }
    }
    UI.Rolagem {
        id: controller
        anchors.fill: parent; alvo: view
        passo: 110; zoomEnabled: true
    }
    UI.BarraAbas { id: tabs; width: win.width }
    property alias tabOffset: tabs.scrollOffset
    property alias offset: view.contentY
    property alias extent: view.contentHeight
    readonly property bool moving: controller.scrolling
}
"""


def verify(window: QQuickWindow):
    def y():
        return window.property("offset")

    def wheel(angle=0, pixels=0, ctrl=False, phase=Qt.ScrollPhase.NoScrollPhase, tabs=False):
        pos = QPointF(120, 15 if tabs else 120)
        event = QWheelEvent(
            pos, pos, QPoint(0, pixels), QPoint(0, angle), Qt.MouseButton.NoButton,
            Qt.KeyboardModifier.ControlModifier if ctrl else Qt.KeyboardModifier.NoModifier,
            phase, False
        )
        QGuiApplication.sendEvent(window, event)
        # Qt can discard an empty gesture boundary before it reaches QML.
        if angle or pixels:
            assert event.isAccepted(), "Unhandled wheel event"

    def settle():
        start = monotonic()
        samples = [y()]
        while window.property("moving"):
            QTest.qWait(4)
            if y() != samples[-1]:
                samples.append(y())
            assert monotonic() - start < 2, "Wheel animation did not settle"
        return samples, (monotonic() - start) * 1000

    QTest.qWait(75)
    window.setProperty("offset", 1000)
    wheel(-120)
    assert 1000 < y() < 1110, ("Immediate first response", y())
    samples, duration = settle()
    assert samples == sorted(samples) and y() == 1110, ("Wheel step", samples)
    print(f"110 px wheel step settled in {duration:.1f} ms over {len(samples)} updates")
    for _ in range(16):
        wheel(-30)
    settle()
    assert y() == 1550, ("High-resolution wheel accumulation", y())

    wheel(-120)
    turning_point = y()
    wheel(120)
    assert y() < turning_point, "Direction change must discard pending motion"
    settle()
    assert abs(y() - (turning_point - 110)) < 0.01

    wheel(-120)
    here = y()
    wheel(pixels=-17, phase=Qt.ScrollPhase.ScrollBegin)
    assert y() == here + 17 and not window.property("moving"), ("Direct pixels", here, y())
    wheel(angle=30, pixels=4, phase=Qt.ScrollPhase.ScrollUpdate)
    assert y() == here + 13, ("Handle pixel and angle deltas exactly once", y())
    wheel(pixels=2, phase=Qt.ScrollPhase.ScrollMomentum)
    assert y() == here + 11 and not window.property("moving"), "Avoid double momentum"
    for _ in range(4):
        wheel(30, ctrl=True)
    assert window.property("zoomSteps") == 1 and y() == here + 11, "Ctrl+wheel"

    # Actual Qt Wayland pairs from Hyprland. Both devices supplied pixels
    # and angles; only the touchpad had gesture phases.
    for speed in (0.5, 1, 1.75, 3):
        window.setProperty("speed", speed)
        start = y()
        for _ in range(3):
            wheel(-120, -15)
        assert window.property("moving"), "Wayland wheel must glide"
        settle()
        assert abs(y() - start - 330 * speed) < 0.01, ("Wayland wheel", speed, y())
        start = y()
        wheel(phase=Qt.ScrollPhase.ScrollBegin)
        for _ in range(3):
            wheel(-180, -15, phase=Qt.ScrollPhase.ScrollUpdate)
        wheel(-48, -4, phase=Qt.ScrollPhase.ScrollMomentum)
        wheel(phase=Qt.ScrollPhase.ScrollEnd)
        assert not window.property("moving"), "Avoid adding momentum to a gesture"
        assert abs(y() - start - 49 * speed) < 0.01, ("Touchpad", speed, y())
        print(f"{speed}x: 3 mouse clicks = {330 * speed:g} px, gesture = {y()-start:g} px")
    wheel(120, 15, ctrl=True)
    assert window.property("zoomSteps") == 2, "Zoom once per click regardless of speed"
    start = y()
    wheel(-120, -15, tabs=True)
    assert window.property("tabOffset") == 360, "Tab strip wheel"
    wheel(180, 15, phase=Qt.ScrollPhase.ScrollUpdate, tabs=True)
    assert window.property("tabOffset") == 315 and y() == start, "Tab strip touchpad"

    wheel(-120)
    window.setProperty("offset", 400)
    settle()
    assert y() == 400, "Do not override keyboard navigation"
    window.setProperty("reduced", True)
    for speed in (0.5, 1.5, 3):
        window.setProperty("speed", speed)
        start = y()
        wheel(-120)
        assert not window.property("moving") and y() == start + 110 * speed, ("Speed", speed, y())
    wheel(pixels=-7)
    assert y() == start + 351, "Pixel-only events follow the multiplier"
    wheel(12000)
    assert y() == -16, ("Top margin", y())
    wheel(-24000)
    assert y() == 50000 + 18 - 320, ("Bottom margin", y())
    window.setProperty("reduced", False)
    wheel(120)
    window.setProperty("extent", 100)
    settle()
    QTest.qWait(100)
    assert y() == -16, ("Content shrink", y())
    print("SCROLL_OK")


def verify_views(binary, root):
    home = Path(root) / "fyzen-scroll-fixture"
    home.mkdir()
    devices = Path(root) / "devices.json"
    devices.write_text("[]")
    for i in range(24):
        (home / f"folder{i}").mkdir()
    for i in range(5120):
        suffix = ("txt", "rs", "html", "md", "csv", "zip", "toml", "sh")[i % 8]
        (home / f"item{i:05d}.{suffix}").touch()
    env = dict(os.environ, XDG_CONFIG_HOME=root, XDG_DATA_HOME=root, XDG_STATE_HOME=root,
               DBUS_SESSION_BUS_ADDRESS=f"unix:path={root}/absent",
               FYZEN_TRASH="home", FYZEN_DEVICES=str(devices))
    result = subprocess.run(
        [binary, "--no-dbus", "--view", "list", "--script", Path(__file__).with_suffix(".js"), home],
        env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=20
    )
    print(result.stdout, end="")
    result.check_returncode()
    assert "SCROLL_VIEWS_OK" in result.stdout
    assert not any(error in result.stdout for error in ("qrc:", "SCROLL_FAILED", "Error:", "panicked"))


def main():
    with TemporaryDirectory(prefix="fyzen-scroll-") as root:
        os.environ.update(HOME=root, XDG_RUNTIME_DIR=root, XDG_CACHE_HOME=root,
                          QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                          QT_FORCE_STDERR_LOGGING="1")
        if len(sys.argv) > 1:
            verify_views(sys.argv[1], root)
        app = QGuiApplication([])
        engine = QQmlApplicationEngine()
        base = Path(__file__).resolve().parents[1] / "qml" / "ScrollTest.qml"
        engine.loadData(QML, QUrl.fromLocalFile(str(base)))
        verify(engine.rootObjects()[0])
        app.quit()


if __name__ == "__main__":
    main()
