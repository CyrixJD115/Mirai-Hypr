"""A music player that only pretends, for tests: python3 player.py COVER"""
import sys
import gi
from gi.repository import Gio, GLib

XML = """<node><interface name="org.mpris.MediaPlayer2"><property name="Identity" type="s" access="read"/><property name="CanQuit" type="b" access="read"/><property name="CanRaise" type="b" access="read"/><property name="HasTrackList" type="b" access="read"/><property name="DesktopEntry" type="s" access="read"/><property name="SupportedUriSchemes" type="as" access="read"/><property name="SupportedMimeTypes" type="as" access="read"/></interface>
<interface name="org.mpris.MediaPlayer2.Player">
<method name="SetPosition"><arg type="o" direction="in"/><arg type="x" direction="in"/></method>
<signal name="Seeked"><arg type="x"/></signal>
<method name="PlayPause"/><method name="Play"/><method name="Pause"/><method name="Next"/><method name="Previous"/><property name="PlaybackStatus" type="s" access="read"/><property name="Metadata" type="a{sv}" access="read"/><property name="Position" type="x" access="read"/><property name="Rate" type="d" access="read"/><property name="MinimumRate" type="d" access="read"/><property name="MaximumRate" type="d" access="read"/><property name="Volume" type="d" access="read"/><property name="CanControl" type="b" access="read"/><property name="CanPlay" type="b" access="read"/><property name="CanPause" type="b" access="read"/><property name="CanSeek" type="b" access="read"/><property name="CanGoNext" type="b" access="read"/><property name="CanGoPrevious" type="b" access="read"/></interface></node>"""
V = GLib.Variant
state = {"PlaybackStatus": "Playing", "Position": 83_000_000}
meta = {"mpris:trackid": V("o", "/t/1"), "mpris:length": V("x", 215_000_000), "mpris:artUrl": V("s", "file://" + sys.argv[1]), "xesam:title": V("s", "Neon Tails"), "xesam:artist": V("as", ["The Night Foxes"]), "xesam:album": V("s", "Den")}


def get(_c, _s, _p, _i, name):
    values = {"Identity": V("s", "Test player"), "DesktopEntry": V("s", ""), "Metadata": V("a{sv}", meta), "Position": V("x", state["Position"]), "PlaybackStatus": V("s", state["PlaybackStatus"]), "SupportedUriSchemes": V("as", []), "SupportedMimeTypes": V("as", [])}
    if name in values:
        return values[name]
    return V("d", 1.0) if name in ("Rate", "MinimumRate", "MaximumRate", "Volume") else V("b", name.startswith("Can") and name not in ("CanQuit", "CanRaise"))


def call(c, _s, path, iface, method, args, reply):
    print(method, flush=True)
    if method == "SetPosition":
        state["Position"] = args.unpack()[1]
        c.emit_signal(None, path, iface, "Seeked", V("(x)", (state["Position"],)))
    elif method in ("PlayPause", "Play", "Pause"):
        state["PlaybackStatus"] = "Paused" if state["PlaybackStatus"] == "Playing" else "Playing"
        c.emit_signal(None, path, "org.freedesktop.DBus.Properties", "PropertiesChanged", V("(sa{sv}as)", (iface, {"PlaybackStatus": V("s", state["PlaybackStatus"])}, [])))
    reply.return_value(None)


def ready(c, _n):
    for i in Gio.DBusNodeInfo.new_for_xml(XML).interfaces:
        c.register_object("/org/mpris/MediaPlayer2", i, call, get, None)


Gio.bus_own_name(Gio.BusType.SESSION, "org.mpris.MediaPlayer2.pretend", 0, ready, None, None)
GLib.MainLoop().run()
