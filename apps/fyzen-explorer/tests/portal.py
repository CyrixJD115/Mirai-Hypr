#!/usr/bin/env python3
"""Exercise the public portal from an ordinary session-bus client in portal.sh."""

from contextlib import suppress
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import time

from gi.repository import Gio, GLib

PUBLIC = "org.freedesktop.portal.Desktop"
BACKEND = "org.freedesktop.impl.portal.desktop.fyzen"
CHOOSER = "org.freedesktop.portal.FileChooser"
REQUEST = "org.freedesktop.portal.Request"
DESKTOP = "/org/freedesktop/portal/desktop"
PICKER = "org.furarchy.FyzenExplorer.Picker"
OUT = Path("/tmp/result")
V = GLib.Variant


def wait_for(predicate, reason, timeout=6):
    end = time.monotonic() + timeout
    context = GLib.MainContext.default()
    while time.monotonic() < end:
        while context.pending():
            context.iteration(False)
        if result := predicate():
            return result
        time.sleep(0.025)
    raise AssertionError(reason)


def pause(seconds):
    until = time.monotonic() + seconds
    wait_for(lambda: time.monotonic() >= until, "Timer expired")


def pickers():
    clients = json.loads(subprocess.check_output(["hyprctl", "-j", "clients"], timeout=3))
    return [c for c in clients if c["mapped"] and c["class"] == PICKER]


def capture(name):
    subprocess.run(["grim", OUT / (name + ".png")], check=True, timeout=4)


def byte_string(path):
    return os.fsencode(path) + b"\0"


class Session:
    def __init__(self, frontend, backend):
        # Avoid Gio.bus_get_sync's process-wide connection. Different clients
        # must have distinct unique names, request paths and response streams.
        flags = Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION
        self.bus = Gio.DBusConnection.new_for_address_sync(os.environ["DBUS_SESSION_BUS_ADDRESS"],
                                                           flags, None, None)
        self.responses = {}
        self.bus.signal_subscribe(PUBLIC, REQUEST, "Response", None, None,
                                  Gio.DBusSignalFlags.NONE, self.response)
        # An autoactivated desktop service must never stand in for either
        # of the two processes we explicitly started in this private session.
        for name, pid in ((PUBLIC, frontend), (BACKEND, backend)):
            wait_for(lambda: self.owner(name) == pid, f"Unexpected owner for {name}")
        props = self.call(PUBLIC, DESKTOP, "org.freedesktop.DBus.Properties", "Get",
                          V("(ss)", (CHOOSER, "version")), "(v)")
        assert props[0] >= 4, f"FileChooser version {props[0]} lacks current_folder support"
        print("Public FileChooser version", props[0])

    def owner(self, name):
        return self.call("org.freedesktop.DBus", "/org/freedesktop/DBus",
                         "org.freedesktop.DBus", "GetConnectionUnixProcessID", V("(s)", (name,)), "(u)")[0]

    def call(self, name, path, interface, method, args, signature):
        return self.bus.call_sync(name, path, interface, method, args, GLib.VariantType.new(signature),
                                  Gio.DBusCallFlags.NO_AUTO_START, 5000, None).unpack()

    def response(self, connection, sender, path, interface, signal, parameters):
        self.responses.setdefault(path, []).append(parameters.unpack())

    def open(self, label, method, folder, **options):
        existing = {window["address"] for window in pickers()}
        token = "fyzen_" + secrets.token_hex(8)
        options.update(handle_token=V("s", token), current_folder=V("ay", byte_string(folder)))
        params = V("(ssa{sv})", ("", "Fyzen test " + label, options))
        print("Request", label, method, flush=True)
        self.path, = self.call(PUBLIC, DESKTOP, CHOOSER, method, params, "(o)")
        sender = self.bus.get_unique_name()[1:].replace(".", "_")
        assert self.path == f"{DESKTOP}/request/{sender}/{token}", self.path

        def mapped():
            assert self.path not in self.responses, self.responses.get(self.path)
            return [window for window in pickers() if window["address"] not in existing]

        windows = wait_for(mapped, f"No native {PICKER} window for {label}")
        assert len(windows) == 1 and not windows[0]["xwayland"], windows
        self.address = windows[0]["address"]
        pause(0.42)
        capture(label)

    def key(self, key, mods=""):
        dispatch = ("hl.dispatch(hl.dsp.send_shortcut({ mods = '%s', key = '%s', "
                    "window = 'address:%s' }))" % (mods, key, self.address))
        subprocess.run(["hyprctl", "eval", dispatch], check=True, stdout=subprocess.DEVNULL, timeout=3)
        pause(0.13)

    def enter_path(self, path):
        # Wayland clipboard and input both belong to the nested compositor.
        self.key("l", "CTRL")
        subprocess.run(["wl-copy"], input=os.fsencode(path), check=True,
                       stdout=subprocess.DEVNULL, timeout=3)
        self.key("v", "CTRL")
        self.key("Return")

    def expect(self, *paths, ordered=True):
        responses = wait_for(lambda: self.responses.get(self.path), "No Request.Response signal")
        wait_for(lambda: all(w["address"] != self.address for w in pickers()),
                 "Picker stayed open after Response")
        # Let the compositor release input focus before the next dialog.
        pause(0.2)
        assert len(responses) == 1, responses
        code, result = responses[0]
        print("Response", code, result)
        if not paths:
            assert code == 1 and not result.get("uris"), responses
            return result
        assert code == 0, responses
        uris = result["uris"]
        assert all(uri.startswith("file:///") and "#" not in uri and " " not in uri for uri in uris), uris
        actual = [Gio.File.new_for_uri(uri).get_path() for uri in uris]
        expected = [str(path) for path in paths]
        if not ordered:
            actual.sort()
            expected.sort()
        assert actual == expected, (actual, expected)
        return result

    def close_request(self):
        self.call(PUBLIC, self.path, REQUEST, "Close", None, "()")
        wait_for(lambda: not pickers(), "Request.Close did not dismiss the picker")
        pause(0.2)
        assert self.path not in self.responses, "Request.Close must not emit Response"
        return self.path


def run():
    client = Session(int(sys.argv[1]), int(sys.argv[2]))
    documents = Path.home() / "Documents"
    downloads = Path.home() / "Downloads"
    destination = downloads / "Folder #3"
    documents.mkdir(exist_ok=True)
    destination.mkdir(parents=True)
    first = documents / "café #1.txt"
    second = documents / "bravo.txt"
    excluded = documents / "ignored.md"
    for file in (first, second, excluded):
        file.write_text("Original contents\n")

    txt = ("Text and PNG", [(0, "*.txt"), (1, "image/png")])
    markdown = ("Markdown", [(0, "*.md")])
    filters = V("a(sa(us))", [markdown, txt])
    choices = V("a(ssa(ss)s)", [
        ("encoding", "Encoding", [("ascii", "ASCII"), ("utf8", "Unicode")], "utf8"),
        ("preview", "Preview", [], "true")
    ])
    client.open("single", "OpenFile", documents, choices=choices,
                accept_label=V("s", "_Import"), filters=filters, current_filter=V("(sa(us))", txt))
    client.enter_path(first)
    result = client.expect(first)
    assert dict(result["choices"]) == {"encoding": "utf8", "preview": "true"}, result
    assert result["current_filter"] == txt, result

    client.open("multiple", "OpenFile", documents, multiple=V("b", True),
                filters=filters, current_filter=V("(sa(us))", txt))
    client.key("a", "CTRL")
    client.key("Return")
    result = client.expect(first, second, ordered=False)
    assert result["current_filter"] == txt, result

    client.open("folder", "OpenFile", downloads, directory=V("b", True))
    client.enter_path(destination)
    assert client.path not in client.responses, "Navigating to a folder accepted it prematurely"
    client.key("Return", "CTRL")
    client.expect(destination)

    new = destination / "new #2.txt"
    client.open("save", "SaveFile", destination, current_name=V("s", new.name))
    client.key("Return", "CTRL")
    client.expect(new)
    assert not new.exists(), "SaveFile unexpectedly created the file"

    client.open("overwrite", "SaveFile", documents, current_file=V("ay", byte_string(first)))
    client.key("Return", "CTRL")
    pause(0.35)
    assert client.path not in client.responses and pickers(), "Overwrite was not confirmed"
    capture("overwrite-confirm")
    client.key("Return")
    client.expect(first)
    assert first.read_text() == "Original contents\n", "Picker modified the overwrite target"

    # SaveFiles preserves order and resolves collisions both on disk and
    # between suggestions in a single request, without creating output.
    occupied = destination / "draft.tar.gz"
    occupied.write_text("Already present")
    names = ["zeta #1.txt", "draft.tar.gz", "résumé.txt", "draft.tar.gz"]
    client.open("batch", "SaveFiles", destination, files=V("aay", [byte_string(n) for n in names]))
    client.key("Return", "CTRL")
    client.expect(destination / names[0], destination / "draft (2).tar.gz",
                  destination / names[2], destination / "draft (3).tar.gz")
    assert list(destination.iterdir()) == [occupied] and occupied.read_text() == "Already present"

    client.open("close", "OpenFile", documents)
    closed = client.close_request()
    client.open("escape", "OpenFile", documents)
    client.key("Escape")
    client.expect()
    # Close one request with the other still visible. A cross-client response,
    # focus change or accidental process quit must not resolve the first call.
    other = Session(int(sys.argv[1]), int(sys.argv[2]))
    client.open("parallel-open", "OpenFile", documents)
    other.open("parallel-cancel", "SaveFile", downloads, current_name=V("s", "discard.txt"))
    assert {w["address"] for w in pickers()} == {client.address, other.address}
    other.key("Escape")
    other.expect()
    assert client.path not in client.responses and [w["address"] for w in pickers()] == [client.address]
    client.enter_path(second)
    client.expect(second)
    assert not pickers() and set(other.responses) == {other.path}
    assert closed not in client.responses, "Request.Close caused a late Response"
    assert len(client.responses) == 8 and all(len(r) == 1 for r in client.responses.values())
    print("PORTAL_OK")


if __name__ == "__main__":
    if os.environ.get("FYZEN_PORTAL_TEST") != "1" or Path.home() != Path("/home/tester"):
        sys.exit("Run portal.sh to create the isolated session")
    try:
        run()
    except Exception:
        with suppress(OSError, subprocess.SubprocessError):
            clients = subprocess.check_output(["hyprctl", "-j", "clients"], timeout=3)
            (OUT / "failure-clients.json").write_bytes(clients)
            capture("failure")
        raise
