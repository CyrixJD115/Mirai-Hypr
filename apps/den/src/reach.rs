//! The rest of the computer for agents: sound and media, readings, the user's
//! apps, and what it takes to work on Mirai itself. `mcp` offers these beside
//! its own tools and asks the policy for both.

use crate::mcp::{Said, base64, list, map, need, number, obj, one_of, say, shoot, text, word};
use den_core::agents::Act;
use den_core::settings::{Store, widgets};
use den_core::system::{self, Where};
use den_core::{addons, live, plugins, tuner};
use serde_json::{Value, json};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::Duration;

const PARTS: [&str; 7] = ["readings", "sound", "media", "power", "network", "gaming", "updates"];
/// Name, and how the shell opens it: a call, or a shortcut with a `:`.
const PANELS: [(&str, &[&str]); 14] = [
    ("launcher", &["ui", "launcher"]),
    ("quick_settings", &["ui", "control"]),
    ("themes", &["ui", "themes"]),
    ("chat", &["sidebarLeft", "chat"]),
    ("agents", &["sidebarLeft", "agents"]),
    ("codex_usage", &["sidebarLeft", "usage"]),
    ("claude_usage", &["sidebarLeft", "claude"]),
    ("zcode_usage", &["sidebarLeft", "zcode"]),
    ("workspaces", &["quickshell:overviewWorkspacesToggle"]),
    ("shortcuts", &["quickshell:cheatsheetToggle"]),
    ("game_bar", &["quickshell:overlayToggle"]),
    ("island", &["furarchy:island"]),
    ("panel_editor", &["panels", "edit"]),
    ("panel_keys", &["panels", "walk"]),
];

type Tool = (&'static str, &'static str, Value, bool);

pub fn tools() -> Vec<Tool> {
    let switch = |about: &str| json!({ "type": "boolean", "description": about });
    let place = || (("monitor", text("A screen's name. Without it, the focused one.")), ("window", text("Instead: a window's address from look_at_desktop")));
    let (monitor, window) = place();
    vec![
        ("read_system", "How the computer is doing. readings: processor, memory, heat, graphics, fans, disk, traffic, battery and the busiest programs. sound: outputs, inputs and apps with ids and volumes. media: what plays. power: profile, light, battery. network: Wi-Fi, cable, Bluetooth. gaming: game mode, displays, limits, tuner. updates: packages that wait.", obj(&[("part", one_of("Which", &PARTS))], &["part"]), true),
        ("set_sound", "Volume, mute, or which output or input is used.", obj(&[("id", text("From read_system sound. Without it, the output in use.")), ("volume", number("0 to 100")), ("mute", switch("Silent or not")), ("use", switch("true makes this output or input the one in use"))], &[]), false),
        ("set_power", "Brightness of the screen, or the power profile.", obj(&[("brightness", number("5 to 100")), ("profile", text("From read_system power"))], &[]), false),
        ("control_media", "Act on what plays.", obj(&[("action", one_of("What", &["play", "pause", "play_pause", "next", "previous", "stop"])), ("player", text("From read_system media. Without it, the current one."))], &["action"]), false),
        ("open_panel", "Open one of the desktop's panels, or close it when it is open.", obj(&[("panel", one_of("Which", &PANELS.map(|p| p.0)))], &["panel"]), false),
        ("read_notifications", "The latest notifications, newest first.", obj(&[("most", number("Up to 50; usually 10"))], &[]), true),
        ("read_clipboard", "The text on the clipboard. Passwords and codes are left out.", obj(&[], &[]), true),
        ("write_clipboard", "Put text on the clipboard, for the user to paste.", obj(&[("text", text("All of it"))], &["text"]), false),
        ("read_screen_text", "The words in a window or on a screen. Cheaper than take_picture when only the words matter.", obj(&[monitor, window], &[]), true),
        ("find_files", "Files and folders by name, below the user's home. Hidden ones are left out.", obj(&[("words", text("Part of the name")), ("folder", text("Only below this one")), ("kind", one_of("Only these", &["file", "folder"]))], &["words"]), true),
        ("show_file", "Show a file or folder to the user in Fyzen Explorer.", obj(&[("path", text("The whole path"))], &["path"]), false),
        ("network_connections", "From Skulk. now: programs and the places they talk to. ports: what listens here. tailnet: the user's other computers. past: earlier connections.", obj(&[("what", one_of("Which", &["now", "ports", "tailnet", "past"])), ("words", text("For past: only about this"))], &["what"]), true),
        ("list_addons", "Shell add-ons and Hyprland plugins, their folders and options, and which are on.", obj(&[], &[]), true),
        ("set_addon", "Switch a shell add-on on or off, or set its options.", obj(&[("name", text("From list_addons")), ("on", switch("On or off")), ("set", map("Options by key"))], &["name"]), false),
        ("start_project", "Begin an add-on for the shell (QML) or a plugin for Hyprland (C++) from a template. Answers its folder.", obj(&[("kind", one_of("What", &["addon", "plugin"])), ("name", text("For people"))], &["kind", "name"]), false),
        ("try_plugin", "Build one of the user's Hyprland plugins and load it in a small Hyprland of its own, away from the desktop. Answers the compiler's words when it fails.", obj(&[("name", text("From list_addons"))], &["name"]), false),
        ("check_widgets", "Check widget.json and the QML of widgets for mistakes.", obj(&[("names", list("Only these kinds", json!({ "type": "string" })))], &[]), true),
        ("read_shell_log", "Warnings and errors of the running shell, newest last.", obj(&[("about", text("Only lines with this, such as a file's name")), ("all", switch("Also what is no problem"))], &[]), true),
        ("test_shell", "Start the shell's source in an invisible desktop with copies of the settings, and answer a picture and its errors. Takes up to two minutes; the real desktop is not touched. Only where Mirai runs from its source.", obj(&[], &[]), false),
    ]
}

/// As in `mcp::weigh`. `None` when it is not one of these.
pub fn weigh(tool: &str, a: &Value) -> Option<(Act, String)> {
    let w = |k: &str| word(a, k);
    Some(match tool {
        "read_system" | "list_addons" | "check_widgets" | "read_shell_log" => (Act::Look, tool.replace('_', " ")),
        "set_sound" | "set_power" => (Act::Change, format!("{} {a}", tool.replace('_', " "))),
        "control_media" => (Act::Change, format!("{} what plays", w("action"))),
        "open_panel" => (Act::Windows, format!("open {}", w("panel"))),
        "show_file" => (Act::Windows, format!("show {}", w("path"))),
        // Private things: a picture would show them just as well.
        "read_notifications" => (Act::See, "read your notifications".into()),
        "read_clipboard" => (Act::See, "read the clipboard".into()),
        "read_screen_text" => (Act::See, format!("read the words {}", if a["window"].is_string() { "in a window" } else { "on the screen" })),
        "find_files" => (Act::See, format!("look for files named {}", w("words"))),
        "network_connections" => (Act::See, format!("see your connections ({})", w("what"))),
        // The user will paste it, maybe into a terminal.
        "write_clipboard" => (Act::Run, format!("put on the clipboard: {}", w("text"))),
        "set_addon" => (Act::Build, format!("add-on {} {} {}", w("name"), a["on"], a["set"])),
        "start_project" => (Act::Build, format!("start the {} {}", w("kind"), w("name"))),
        "try_plugin" => (Act::Build, format!("build and try the plugin {}", w("name"))),
        "test_shell" => (Act::Build, "test the shell in an invisible desktop".into()),
        _ => return None,
    })
}

fn output(c: &mut Command) -> Result<String, String> {
    let name = c.get_program().to_string_lossy().into_owned();
    let out = c.stdin(Stdio::null()).output().map_err(|e| if e.kind() == std::io::ErrorKind::NotFound { format!("{name} is not installed") } else { format!("{name}: {e}") })?;
    if out.status.success() { Ok(String::from_utf8_lossy(&out.stdout).into_owned()) } else { Err(format!("{name}: {}", String::from_utf8_lossy(&out.stderr).trim())) }
}

fn sound_json(s: &system::Sound) -> Value {
    let kind = match s.kind { Where::Out => "output", Where::In => "input", Where::App => "app" };
    json!({ "id": format!("{kind}:{}", s.id), "title": s.title, "volume": s.volume, "mute": s.mute, "in_use": s.main })
}

fn read_system(part: &str) -> Said {
    say(&match part {
        "readings" => {
            let mut eye = live::Eye::open();
            eye.look(); // loads are the difference between two looks
            std::thread::sleep(Duration::from_millis(400));
            json!(eye.look())
        }
        "sound" => system::sounds()?.iter().map(sound_json).collect::<Vec<_>>().into(),
        "media" => {
            let form = ["playerName", "status", "title", "artist", "album"].map(|k| format!("{{{{{k}}}}}")).join("\u{1f}");
            let all = output(Command::new("playerctl").args(["-a", "metadata", "--format", &form])).unwrap_or_default();
            all.lines().filter_map(|l| {
                let c: Vec<&str> = l.split('\u{1f}').collect();
                (c.len() == 5).then(|| json!({ "player": c[0], "status": c[1], "title": c[2], "artist": c[3], "album": c[4] }))
            }).collect::<Vec<_>>().into()
        }
        "power" => {
            let p = system::power();
            json!({ "profile": p.profile, "profiles": p.profiles, "brightness": p.light, "battery": p.battery.map(|b| json!({ "charge": b.charge, "state": b.state, "health": b.health, "cycles": b.cycles, "watts": b.watts })) })
        }
        "network" => {
            let n = system::net(false);
            json!({
                "wifi": n.wifi, "cable": n.wires.iter().map(|w| json!({ "device": w.0, "state": w.1 })).collect::<Vec<_>>(), "bluetooth": n.blue,
                "networks": n.near.iter().take(15).map(|w| json!({ "name": w.name, "signal": w.signal, "locked": w.locked, "connected": w.on, "known": w.known })).collect::<Vec<_>>(),
                "devices": n.things.iter().map(|t| json!({ "name": t.name, "connected": t.on, "paired": t.paired, "battery": t.battery })).collect::<Vec<_>>(),
            })
        }
        "gaming" => {
            let mut v = crate::game::state()?;
            let s = Store::open();
            let (t, all) = (tuner::Tuner::read(&s), tuner::levels());
            v["tuner"] = json!({ "on": t.on, "sensor": t.watch, "now": tuner::now().filter(|_| t.on), "levels": all });
            v
        }
        "updates" => system::updates().iter().map(|u| json!({ "name": u.name, "from": u.from, "to": u.to, "source": u.source })).collect::<Vec<_>>().into(),
        x => return Err(format!("there is no part '{x}'; there are: {}", PARTS.join(", "))),
    })
}

fn set_sound(a: &Value) -> Said {
    let all = system::sounds()?;
    let id = word(a, "id");
    let one = all.iter().find(|s| if id.is_empty() { s.main && s.kind == Where::Out } else { sound_json(s)["id"] == id }).ok_or("there is no such sound; see read_system")?;
    if a["volume"].is_null() && a["mute"].is_null() && a["use"] != true {
        return Err("say what to change: volume, mute or use".into());
    }
    if a["use"] == true && one.kind == Where::App {
        return Err("an app cannot be the output".into());
    }
    if let Some(v) = a["volume"].as_f64() {
        system::set_volume(one, v.clamp(0.0, 100.0))?;
    }
    if let Some(m) = a["mute"].as_bool() {
        system::set_mute(one, m)?;
    }
    if a["use"] == true {
        system::set_main(one)?;
    }
    let id = &one.id;
    say(&system::sounds()?.iter().find(|s| s.id == *id && s.kind == one.kind).map_or(Value::Null, sound_json))
}

fn set_power(a: &Value) -> Said {
    let (light, profile) = (a["brightness"].as_f64(), a["profile"].as_str());
    if light.is_none() && profile.is_none() {
        return Err("say what to change: brightness or profile".into());
    }
    if let Some(p) = profile {
        let all = system::power().profiles;
        if !all.iter().any(|x| x == p) {
            return Err(format!("there is no profile '{p}'; there are: {}", all.join(", ")));
        }
        system::set_profile(p)?;
    }
    if let Some(l) = light {
        system::set_light(l.clamp(5.0, 100.0))?; // never a black screen
    }
    read_system("power")
}

fn notifications(most: usize) -> Said {
    let home = std::env::var_os("HOME").map(PathBuf::from).unwrap_or_default();
    let cache = std::env::var_os("XDG_CACHE_HOME").filter(|v| !v.is_empty()).map_or_else(|| home.join(".cache"), PathBuf::from);
    let all: Value = std::fs::read(cache.join("quickshell/notifications/notifications.json")).ok().and_then(|t| serde_json::from_slice(&t).ok()).unwrap_or_default();
    let mut all: Vec<&Value> = all.as_array().into_iter().flatten().collect();
    all.sort_by_key(|n| std::cmp::Reverse(n["time"].as_i64()));
    say(&all.iter().take(most.clamp(1, 50)).map(|n| json!({ "app": n["appName"], "title": n["summary"], "words": n["body"], "time": n["time"], "urgency": n["urgency"] })).collect::<Vec<_>>().into())
}

fn read_clipboard() -> Said {
    let kinds = output(Command::new("wl-paste").arg("--list-types"))?;
    if kinds.lines().any(|k| k == "x-kde-passwordManagerHint") {
        return Err("it is marked as secret".into());
    }
    if !kinds.lines().any(|k| k.starts_with("text/") || k == "UTF8_STRING" || k == "STRING") {
        return Err("there is no text on it".into());
    }
    say(&clip(output(Command::new("wl-paste").args(["--no-newline", "--type", "text"]))?, 40_000).into())
}

fn clip(s: String, most: usize) -> String {
    if s.chars().count() <= most { s } else { s.chars().take(most).chain("\n(cut off)".chars()).collect() }
}

fn write_clipboard(words: &str) -> Said {
    use std::io::Write;
    let mut c = Command::new("wl-copy").args(["--type", "text/plain"]).stdin(Stdio::piped()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(|e| format!("wl-copy: {e}"))?;
    c.stdin.take().ok_or("no way in")?.write_all(words.as_bytes()).map_err(|e| e.to_string())?;
    if c.wait().is_ok_and(|s| s.success()) { say(&"done".into()) } else { Err("the clipboard did not take it".into()) }
}

fn screen_text(a: &Value) -> Said {
    use std::io::Write;
    let picture = shoot(a, "png")?;
    let langs = output(Command::new("tesseract").arg("--list-langs"))?;
    let langs: Vec<&str> = langs.lines().skip(1).filter(|l| *l != "osd" && !l.is_empty()).take(4).collect();
    if langs.is_empty() {
        return Err("tesseract has no language; install tesseract-data-eng".into());
    }
    let mut c = Command::new("tesseract").args(["stdin", "stdout", "-l", &langs.join("+")]).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().map_err(|e| format!("tesseract: {e}"))?;
    let mut to = c.stdin.take().ok_or("no way in")?;
    let feed = std::thread::spawn(move || to.write_all(&picture));
    let out = c.wait_with_output().map_err(|e| e.to_string())?;
    let _ = feed.join();
    let words: Vec<&str> = std::str::from_utf8(&out.stdout).unwrap_or_default().lines().map(str::trim).filter(|l| !l.is_empty()).collect();
    say(&if words.is_empty() { "no words found".into() } else { words.join("\n") }.into())
}

fn find_files(a: &Value) -> Said {
    let home = std::env::var_os("HOME").map(PathBuf::from).ok_or("there is no home")?.canonicalize().map_err(|e| e.to_string())?;
    let below = match word(a, "folder") {
        "" => home.clone(),
        f => f.strip_prefix("~/").map_or_else(|| PathBuf::from(f), |r| home.join(r)).canonicalize().map_err(|e| format!("{f}: {e}"))?,
    };
    if !below.starts_with(&home) {
        return Err("only below the user's home".into());
    }
    let mut c = Command::new("fd");
    c.args(["--fixed-strings", "--ignore-case", "--absolute-path", "--max-results", "60"]);
    match word(a, "kind") {
        "file" => { c.args(["--type", "f"]); }
        "folder" => { c.args(["--type", "d"]); }
        _ => {}
    }
    let found = output(c.arg("--").arg(need(a, "words")?).arg(&below))?;
    say(&if found.is_empty() { "nothing has that in its name".into() } else { found }.trim().into())
}

fn show_file(path: &str) -> Said {
    let p = Path::new(path);
    if !p.is_absolute() || !p.exists() {
        return Err("give the whole path of something that exists".into());
    }
    let mut c = Command::new("fyzen-explorer");
    if !p.is_dir() {
        c.arg("--select");
    }
    let mut child = c.arg("--").arg(p).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(|e| format!("fyzen-explorer: {e}"))?;
    std::thread::spawn(move || child.wait());
    say(&"shown".into())
}

fn connections(a: &Value) -> Said {
    let what = need(a, "what")?;
    if !["now", "ports", "tailnet", "past"].contains(&what) {
        return Err("what is now, ports, tailnet or past".into());
    }
    let mut c = Command::new("timeout");
    c.args(["20", "skulkd", what]);
    if word(a, "what") == "past" && !word(a, "words").is_empty() {
        c.arg(word(a, "words"));
    }
    say(&clip(output(c.arg("--json"))?, 60_000).trim().into())
}

fn list_addons() -> Said {
    let s = Store::open();
    let on = addons::chosen(&s);
    say(&json!({
        "addons": addons::list().iter().map(|t| json!({ "name": t.name, "title": t.title, "about": t.help, "own": t.own, "folder": t.folder, "on": on.get(&t.name).is_some_and(|c| c.on), "set": on.get(&t.name).map(|c| &c.set), "options": t.options })).collect::<Vec<_>>(),
        "plugins": plugins::list().iter().map(|p| json!({ "name": p.name, "folder": p.source, "on": s.plugins().get(&p.name) == Some(&true), "built": p.fits })).collect::<Vec<_>>(),
    }))
}

fn set_addon(a: &Value, by: &str) -> Said {
    let mut s = Store::open();
    s.by = by.into();
    let name = need(a, "name")?;
    for (k, v) in a["set"].as_object().into_iter().flatten() {
        addons::set(&mut s, name, k, v)?;
    }
    if let Some(on) = a["on"].as_bool() {
        addons::switch(&mut s, name, on)?;
    }
    s.flush();
    say(&"done; read_shell_log shows whether it runs".into())
}

fn check_widgets(a: &Value) -> Said {
    let names: Vec<&str> = a["names"].as_array().into_iter().flatten().filter_map(Value::as_str).collect();
    let mut types = widgets::types();
    if let Some(n) = names.iter().find(|n| !types.iter().any(|t| t.name == **n)) {
        return Err(format!("there is no kind '{n}'; see list_widgets"));
    }
    types.retain(|t| names.is_empty() || names.contains(&t.name.as_str()));
    crate::lint_widgets(&mut types)?;
    let bad: Vec<Value> = types.iter().filter_map(|t| Some(json!({ "name": t.name, "problem": t.broken.as_ref()? }))).collect();
    say(&json!({ "checked": types.len(), "problems": bad }))
}

/// Lines that name a problem, without those the shell always has.
fn problems(log: &str, about: &str, all: bool) -> Vec<String> {
    log.lines().filter(|l| (all || l.contains(" WARN") || l.contains(" ERROR")) && l.contains(about)).map(str::to_owned).collect()
}

fn shell_log(a: &Value) -> Said {
    let log = output(Command::new("qs").arg("-p").arg(crate::shell_dir()?).args(["log", "--no-color", "--log-times", "--tail", "2000"]))?;
    let found = problems(&log, word(a, "about"), a["all"] == true);
    say(&if found.is_empty() { "nothing to report".into() } else { found[found.len().saturating_sub(60)..].join("\n") }.into())
}

fn test_shell() -> Said {
    let shell = crate::shell_dir()?.canonicalize().map_err(|e| e.to_string())?;
    let script = shell.parent().map(|r| r.join("tests/shell.sh")).filter(|s| s.is_file()).ok_or("Mirai does not run from its source here")?;
    let out = den_core::state_dir().join("test-shell");
    if out.exists() {
        std::fs::remove_dir_all(&out).map_err(|e| format!("{}: {e}", out.display()))?;
    }
    let run = Command::new("timeout").args(["--kill-after=5", "130"]).arg(&script).arg(&out).env("PART", "run").env("RUN", "true").env_remove("INNER").stdin(Stdio::null()).output().map_err(|e| e.to_string())?;
    let log = std::fs::read_to_string(out.join("shell.log")).unwrap_or_default();
    let found = problems(&log, "", false);
    let mut answer = vec![json!({ "type": "text", "text": json!({ "started": run.status.success(), "problems": found.iter().take(60).collect::<Vec<_>>(), "folder": out }).to_string() })];
    // Smaller: it is sent to a model.
    if let Ok(p) = image::open(out.join("desktop.png")) {
        let mut small = std::io::Cursor::new(vec![]);
        p.thumbnail(1280, 1280).to_rgb8().write_to(&mut small, image::ImageFormat::Jpeg).map_err(|e| e.to_string())?;
        answer.push(json!({ "type": "image", "mimeType": "image/jpeg", "data": base64(small.get_ref()) }));
    }
    Ok(answer)
}

/// `None` when it is not one of these tools.
pub fn run(tool: &str, a: &Value, by: &str) -> Option<Said> {
    let made = |p: Result<PathBuf, String>| p.and_then(|p| say(&json!({ "folder": p })));
    Some(match tool {
        "read_system" => need(a, "part").and_then(read_system),
        "set_sound" => set_sound(a),
        "set_power" => set_power(a),
        "control_media" => need(a, "action").and_then(|act| {
            let act = match act {
                "play" | "pause" | "next" | "previous" | "stop" => act,
                "play_pause" => "play-pause",
                x => return Err(format!("there is no action '{x}'")),
            };
            let mut c = Command::new("playerctl");
            if !word(a, "player").is_empty() {
                c.arg(format!("--player={}", word(a, "player")));
            }
            output(c.arg(act)).and_then(|_| say(&"done".into()))
        }),
        "open_panel" => need(a, "panel").and_then(|p| {
            let how = PANELS.iter().find(|x| x.0 == p).ok_or("there is no such panel")?.1;
            match how {
                [key] => den_core::hypr::eval(&format!("hl.dispatch(hl.dsp.global({}))", den_core::hypr::quote(key)))?,
                call => crate::tell_shell(call)?,
            }
            say(&"done".into())
        }),
        "read_notifications" => notifications(a["most"].as_u64().unwrap_or(10) as usize),
        "read_clipboard" => read_clipboard(),
        "write_clipboard" => need(a, "text").and_then(write_clipboard),
        "read_screen_text" => screen_text(a),
        "find_files" => find_files(a),
        "show_file" => need(a, "path").and_then(show_file),
        "network_connections" => connections(a),
        "list_addons" => list_addons(),
        "set_addon" => set_addon(a, by),
        "start_project" => match word(a, "kind") {
            "addon" => made(need(a, "name").and_then(addons::create)),
            "plugin" => made(need(a, "name").and_then(plugins::create)),
            _ => Err("kind is addon or plugin".into()),
        },
        "try_plugin" => need(a, "name").and_then(|n| plugins::build(n).and_then(|()| plugins::attempt(n))).and_then(|()| say(&"it builds and loads".into())),
        "check_widgets" => check_widgets(a),
        "read_shell_log" => shell_log(a),
        "test_shell" => test_shell(),
        _ => return None,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_tool_is_weighed() {
        for (name, ..) in tools() {
            assert!(weigh(name, &json!({})).is_some(), "{name}");
        }
        assert!(weigh("look_at_desktop", &json!({})).is_none());
    }

    #[test]
    fn private_things_are_no_mere_look() {
        for name in ["read_notifications", "read_clipboard", "read_screen_text", "find_files", "network_connections"] {
            assert_eq!(weigh(name, &json!({})).unwrap().0, Act::See, "{name}");
        }
    }

    #[test]
    fn stays_at_home() {
        for a in [json!({ "words": "passwd", "folder": "/etc" }), json!({ "words": "x", "folder": "~/../../etc" })] {
            assert!(find_files(&a).is_err(), "{a}");
        }
        assert!(show_file("relative").is_err() && show_file("/no/such/thing").is_err());
    }

    #[test]
    fn finds_problems() {
        let log = " INFO a\n WARN scene: @widgets/x/Widget.qml: b\n ERROR c";
        assert_eq!(problems(log, "", false).len(), 2);
        assert_eq!(problems(log, "widgets/x", false).len(), 1);
        assert_eq!(problems(log, "", true).len(), 3);
    }
}
