#!/usr/bin/env python3
"""A window to drag files out of, for the tests. Qt would hand them over through the
portal, which the sandbox does not have. Run it as drag-files.py FILE..."""
import sys

import gi

gi.require_version("Gdk", "4.0")
gi.require_version("Gtk", "4.0")
from gi.repository import Gdk, Gio, GLib, Gtk


def show(app):
    window = Gtk.ApplicationWindow(application=app, title="Files")
    label = Gtk.Label(label="Drag me", hexpand=True, vexpand=True)
    data = "".join(Gio.File.new_for_path(p).get_uri() + "\r\n" for p in sys.argv[1:]).encode()
    source = Gtk.DragSource(actions=Gdk.DragAction.COPY)
    source.connect("prepare", lambda *_: Gdk.ContentProvider.new_for_bytes("text/uri-list", GLib.Bytes.new(data)))
    label.add_controller(source)
    window.set_child(label)
    window.present()


app = Gtk.Application(application_id="mirai.test.files", flags=Gio.ApplicationFlags.NON_UNIQUE)
app.connect("activate", show)
app.run([])
