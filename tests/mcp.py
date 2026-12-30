"""Uses every tool of `den mcp` in the test desktop. usage: python3 -I tests/mcp.py DEN OUT"""
import base64, json, os, subprocess, sys, threading, time

den, out = sys.argv[1:]
# The test's folders are mounts, which nothing can be moved to the trash from.
os.makedirs(out + "/bin", exist_ok=True)
with open(out + "/bin/gio", "w") as f: f.write(f'#!/bin/sh\n[ "$1" = trash ] || exec /usr/bin/gio "$@"\nshift; [ "$1" = -- ] && shift\necho "$1" >> "{out}/trashed"; rm -r "$1"\n')
os.chmod(out + "/bin/gio", 0o755)
# Nobody is there to say yes.
p = subprocess.Popen([den, "mcp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=os.environ | {"DEN_TRUST": "trust", "PATH": out + "/bin:" + os.environ["PATH"]})
answers, n = {}, 0
def listen():
    for l in p.stdout:
        m = json.loads(l); answers[m["id"]] = m
threading.Thread(target=listen, daemon=True).start()
def send(method, params):
    global n; n += 1
    p.stdin.write(json.dumps({"jsonrpc": "2.0", "id": n, "method": method, "params": params}) + "\n"); p.stdin.flush(); return n
def get(i, wait=30):
    end = time.time() + wait
    while i not in answers:
        if time.time() > end: raise SystemExit(f"no answer to {i}")
        time.sleep(.02)
    return answers.pop(i)
bad = 0
def tool(name, /, fails=False, **a):
    global bad
    r = get(send("tools/call", {"name": name, "arguments": a})); r = r.get("result") or r
    c = r["content"][0]; text = c.get("text", c["type"])
    ok = r["isError"] == fails
    bad += not ok
    print("ok  " if ok else "BAD ", name, "->", text[:150].replace("\n", " "), flush=True)
    try: return json.loads(text) if c["type"] == "text" else c
    except ValueError: return text

r = get(send("initialize", {"protocolVersion": "2025-06-18", "clientInfo": {"name": "tester", "version": "1"}, "capabilities": {}}))["result"]
print(r["serverInfo"], r["protocolVersion"]); p.stdin.write('{"jsonrpc":"2.0","method":"notifications/initialized"}\n')
names = {t["name"] for t in get(send("tools/list", {}))["result"]["tools"]}; used = set()
_tool = tool
def tool(name, /, fails=False, **a): used.add(name); return _tool(name, fails=fails, **a)

waiting = send("tools/call", {"name": "wait_for_event", "arguments": {"events": ["window-open"], "about": "kitty", "seconds": 20}}); used.add("wait_for_event")
time.sleep(.5)
tool("open_program", command="kitty -o confirm_os_window_close=0", workspace="1")
print("event:", get(waiting)["result"]["content"][0]["text"]); time.sleep(1)
d = tool("look_at_desktop"); w = d["windows"][0]["address"]
def win(): return next(x for x in tool("look_at_desktop")["windows"] if x["address"] == w)
def expect(what, got, want):
    global bad
    if got != want: bad += 1; print("BAD ", what, got, "is not", want)
tool("control_window", action="float", window=w); expect("float", win()["floating"], True)
tool("control_window", action="resize", window=w, width=700, height=420); tool("control_window", action="move", window=w, x=300, y=260); time.sleep(1)
x = win(); expect("place", (x["at"], x["size"]), ([300, 260], [700, 420]))
tool("press_keys", window=w, text="echo hello from an agent"); tool("press_keys", window=w, keys="Return"); time.sleep(.5)
open(out + "/mcp-window.jpg", "wb").write(base64.b64decode(tool("take_picture", window=w)["data"]))
tool("control_window", action="fullscreen", window=w); expect("full", bool(win()["fullscreen"]), True); tool("control_window", action="unfullscreen", window=w); expect("not full", bool(win()["fullscreen"]), False)
tool("control_window", action="to_workspace", window=w, workspace="3"); expect("workspace", win()["workspace"], "3")
tool("go_to_workspace", workspace="3"); tool("control_window", action="focus", window=w); tool("control_window", action="center", window=w); tool("control_window", action="tile", window=w); expect("tile", win()["floating"], False)
tool("control_window", action="focus", window="0x1 }) os.exit(", fails=True)
tool("go_to_workspace", workspace="1")
s = tool("find_settings", words="corner radius")[0]; tool("find_settings", page="bar")
tool("change_settings", changes=[{"id": s["id"], "value": 21}, {"id": "shell:resources.updateInterval", "value": 5}], fails=True); tool("change_settings", changes=[{"id": "shell:dock.size", "value": 50}], fails=True)
expect("none changed", tool("find_settings", words="corner radius")[0]["value"], s["value"])
tool("change_settings", changes=[{"id": s["id"], "value": 21}]); expect("changed", tool("find_settings", words="corner radius")[0]["value"], 21)
tool("undo_my_change"); expect("undone", tool("find_settings", words="corner radius")[0]["value"], s["value"])
tool("recent_changes")
kinds = {k["kind"] for k in tool("list_panels")["kinds"]}; expect("knows the parts", {"clock", "apps", "run", "space"} <= kinds, True)
p1 = tool("add_panel", name="Agent's strip", set={"edge": "left", "thick": 60}, parts=["clock", "space", "clock"]); one, _, two = p1["parts"]
def panels(): return {p["id"]: p for p in tool("list_panels")["here"]["panels"]}
def parts(): return [q["id"] for q in panels()[p1["id"]]["parts"]]
tool("change_panel_part", id=two, set={"zone": "Asia/Tokyo"}); expect("each has its own", [q["set"] for q in panels()[p1["id"]]["parts"]], [{}, {}, {"zone": "Asia/Tokyo"}])
tool("change_panel_part", id=two, set={"zone": "Europe/Oslo", "nope": 1}, fails=True); tool("change_panel", id=p1["id"], set={"thick": 9999}, fails=True); tool("change_panel", id=one, set={"tone": "red"}, fails=True)
expect("none of it changed", panels()[p1["id"]]["parts"][2]["set"], {"zone": "Asia/Tokyo"})
tool("change_panel", id=p1["id"], set={"thick": None, "screens": ["nowhere"], "name": "Strip"}); p2 = panels()[p1["id"]]; expect("panel set", (p2["name"], p2["screens"], p2["set"]), ("Strip", ["nowhere"], {"edge": "left", "where": "chosen"}))
b = tool("add_panel_part", panel=p1["id"], kind="run", place=0, set={"words": "Hi", "click": "true"})["id"]; expect("in its place", parts(), [b, *p1["parts"]]); tool("add_panel_part", panel=p1["id"], kind="nope", fails=True)
tool("move_panel_part", id=b, place=2); expect("moved", parts(), [p1["parts"][0], p1["parts"][1], b, p1["parts"][2]]); tool("undo_my_change"); expect("moved back", parts()[0], b)
tool("change_panel", main="nowhere"); expect("main screen", tool("list_panels")["here"]["main"], "nowhere"); tool("undo_my_change")
expect("sees the panels", p1["id"] in [p["id"] for p in tool("look_at_desktop")["panels"]], True)
w1 = tool("add_panel_part", panel=p1["id"], kind="widget", set={"widget": "calendar", "own.monday": True})["id"]; m1 = tool("add_panel_part", panel=p1["id"], kind="made", set={"pieces": [{"kind": "ring", "value": "memory"}]})["id"]; r1 = tool("add_panel_part", panel=p1["id"], kind="own:heat")["id"]
tool("change_panel_part", id=m1, set={"pieces": [{"kind": "ring", "value": "nope"}]}, fails=True); tool("change_panel_part", id=w1, set={"own.nope": 1}, fails=True); tool("add_panel_part", panel=p1["id"], kind="own:nope", fails=True)
sets = {q["id"]: q["set"] for q in panels()[p1["id"]]["parts"]}; expect("widget and pieces", (sets[w1], sets[m1], sets[r1]["saved"]), ({"widget": "calendar", "own.monday": True}, {"pieces": [{"kind": "ring", "value": "memory"}]}, "heat"))
tool("remove_from_panels", id=b); tool("remove_from_panels", id=p1["id"]); tool("remove_from_panels", id=p1["id"], fails=True)
i = tool("add_widget", kind="note", set={"text": "made by an agent", "x": .3, "y": .3, "tone": "violet"})["id"]
tool("change_widget", id=i, set={"scale": 1.4}); tool("change_widget", id=i, set={"nope": 1}, fails=True); tool("list_widgets"); tool("read_widget", kind="fox")
about = {"title": "Pulse", "back": "glass", "options": [{"key": "size", "title": "Size", "kind": "number", "min": 20, "max": 300, "step": 5, "default": 90}]}
good = "import QtQuick\nimport qs.core\nimport qs.widgets\nBase {\n id: root\n implicitWidth: opt('size'); implicitHeight: opt('size')\n Rectangle { anchors.fill: parent; radius: width / 2; color: root.tone }\n}\n"
r = tool("write_widget", name="pulse", about=about, qml=good.replace("root.tone", "root.tone; colour: 3")); expect("finds mistakes", bool(r["problems"]), True)
r = tool("write_widget", name="pulse", about=about, qml=good); expect("no mistakes", r["problems"], []); tool("change_widget", id=r["id"], set={"x": .7, "y": .3})
tool("write_widget", name="../evil", about=about, qml=good, fails=True); tool("write_widget", name="clock", about=about, qml=good, fails=True)
open(out + "/mcp-screen.jpg", "wb").write(base64.b64decode(tool("take_picture")["data"]))
tool("remove_widget", id=i); tool("remove_widget", id=i, fails=True)
tool("list_themes"); t = tool("make_theme", title="Agent's Den", colors={"accent": "#FF9900", "background": "#101010", "foreground": "#FFFFFF"}, effect="embers")["name"]
tool("use_theme", name=t); tool("undo_my_change"); tool("delete_theme", name=t); expect("only that theme went to the trash", [os.path.basename(l.strip()) for l in open(out + "/trashed")], [t])
for part in ["animations", "shortcuts", "rules", "reactions"]: tool("read_part", part=part)
tool("set_animations", style="bounce", set={"fade": {"on": True, "time": 3, "curve": {"bezier": [.2, .1, .3, 1]}}}); tool("set_animations", set={"nope": {}}, fails=True)
tool("set_shortcut", keys="SUPER + SHIFT + F9", name="Test", act={"do": "run", "command": "true"}); tool("remove_shortcut", keys="shift+super+f9")
tool("set_rule", app="kitty", effects={"opacity": "0.8"}); tool("set_rule", app="kitty", effects={"nope": 1}, fails=True); tool("set_rule", app="kitty", effects={})
tool("set_plugin", name="nope", on=True, fails=True)
r = tool("add_reaction", name="Marks it", on="workspace", about="5", steps=[{"do": "run", "command": f"echo $DEN_WHAT > {out}/reacted"}, {"do": "set", "id": "hypr:decoration:rounding", "value": 3}])
tool("add_reaction", name="No", on="time", steps=[{"do": "notify", "words": "x"}], fails=True)
tool("go_to_workspace", workspace="5"); time.sleep(2)
expect("reaction ran", os.path.exists(out + "/reacted") and open(out + "/reacted").read().strip(), "5"); expect("reaction set", tool("find_settings", words="corner radius")[0]["value"], 3)
tool("remove_reaction", id=r["id"])
tool("show_progress", title="Building", percent=40); time.sleep(.8); subprocess.run(["grim", out + "/mcp-live.png"]); tool("show_progress", done=True)
tool("tell_user", title="Hello", words="<b>from</b> a test")
# The rest of the computer. What the sandbox lacks may say so, but not break.
for part in ["readings", "power", "network", "gaming", "media"]: tool("read_system", part=part)
expect("knows its memory", tool("read_system", part="readings")["memory_total"] > 0, True)
tool("read_system", part="nope", fails=True); tool("set_power", fails=True); tool("set_power", profile="nope", fails=True); tool("control_media", action="explode", fails=True)
for name in ["launcher", "launcher", "quick_settings"]: tool("open_panel", panel=name); time.sleep(.5)
subprocess.run(["grim", out + "/mcp-panel.png"]); tool("open_panel", panel="nope", fails=True); tool("open_panel", panel="quick_settings"); time.sleep(.5)
tool("write_clipboard", text="from an agent"); expect("clipboard", tool("read_clipboard"), "from an agent")
s2 = subprocess.Popen(["wl-copy", "--sensitive", "123456"]); s2.wait(); tool("read_clipboard", fails=True)
subprocess.run(["notify-send", "-a", "Tester", "Look here", "for the agent"]); time.sleep(1)
expect("reads notifications", any(n["title"] == "Look here" for n in tool("read_notifications", most=5)), True)
tool("open_program", command="kitty -o font_size=30 -o background=#ffffff -o foreground=#000000 -o background_opacity=1 -o confirm_os_window_close=0 sh -c 'echo; echo The quick brown fox jumps; sleep 60'"); time.sleep(3)
tool("go_to_workspace", workspace=next(x["workspace"] for x in tool("look_at_desktop")["windows"] if x["class"] == "kitty" and x["address"] != w)); time.sleep(1)
k = next(x["address"] for x in tool("look_at_desktop")["windows"] if x["class"] == "kitty" and x["address"] != w)
subprocess.run(["grim", out + "/mcp-words.png"]); expect("reads the screen", "brown" in tool("read_screen_text", window=k), True); tool("go_to_workspace", workspace="9"); time.sleep(.5); tool("read_screen_text", window=k, fails=True); tool("take_picture", window=k, fails=True); tool("control_window", action="close", window=k)
tool("find_files", words="mirai-no-such-file"); tool("find_files", words="passwd", folder="/etc", fails=True); tool("show_file", path="nope", fails=True)
d = tool("list_addons"); a = d["addons"][0]; tool("set_addon", name=a["name"], on=not a["on"]); expect("add-on switched", tool("list_addons")["addons"][0]["on"], not a["on"]); tool("undo_my_change"); tool("set_addon", name="nope", on=True, fails=True)
tool("start_project", kind="nope", name="x", fails=True); expect("project", os.path.isfile(tool("start_project", kind="addon", name="Agent made")["folder"] + "/addon.json"), True)
tool("try_plugin", name="nope", fails=True); expect("widgets are sound", tool("check_widgets", names=["clock"])["problems"], []); tool("check_widgets", names=["nope"], fails=True)
tool("read_shell_log"); _tool("network_connections", what="nope", fails=True)
used |= {"network_connections", "set_sound", "test_shell"} # no sound server, and no desktop within a desktop
tool("control_window", action="close", window=w); time.sleep(.5); expect("closed", tool("look_at_desktop")["windows"], [])
print("not used:", names - used, " BAD:", bad)
p.stdin.close(); p.wait(5)
sys.exit(bad > 0)
