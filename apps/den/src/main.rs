//! Den: control the Mirai desktop. With no command it opens the window.

mod agent;
mod app;
mod game;
mod appearance;
mod animations;
mod helpers;
mod home;
mod extract;
mod fyzen;
mod spots;
mod keys;
mod login;
mod looks;
mod plugs;
mod mcp;
mod panel;
mod performance;
mod reach;
mod rules;
mod rows;
mod studio;
mod extras;
mod system;
mod themes;
mod things;
mod thumbs;
mod walls;
mod watch;

use den_core::settings::{Kind, Setting, Store, widgets};
use den_core::walls::SOURCES;
use den_core::{packs, plugins};
use serde_json::{Value, json};
use std::process::ExitCode;

const HELP: &str = "\
den: control the Mirai desktop

  den                     open the window, Mirai Den
  den open PAGE           open it there: den open widgets, den open displays
  den legacy [PAGE]       the window from before, for what the new one cannot do yet
  den theme list|next|NAME [PACK_WALLPAPER]
  den theme template|prompt
  den theme check FILE | import FILE | export NAME NEW_DIRECTORY
  den fetch [THEME] [OPTIONS…]    fastfetch in the theme's look, its logo in letters
  den wall FILE|LINK [SCREEN] | next | own (the theme's)
  den wall find mine|wallhaven|e926|motion WORDS
  den look save NAME | list | NAME    the whole desktop at once
  den backup | backup list | backup restore NAME
  den search WORDS        find settings
  den get ID              a setting's value (add --json for everything about it)
  den set ID VALUE        change it, at once; VALUE is JSON or plain text
  den reset ID            back to the default
  den undo | den redo     also what the window changed
  den history             what was changed
  den widget list|types   what is on the desktop, and what there is (also --json)
  den widget add KIND [X Y SCREEN] | remove ID | set ID KEY VALUE | place ID X Y [SCALE]
  den widget copy ID [SCREEN] | change ID KEY VALUE [ID KEY VALUE…]
  den widget reset ID [KEY] | undo | redo | refresh
  den widget edit         drag them around; again to stop
  den widget new NAME     start one of your own | den widget reload
  den widget fork KIND NAME   make an editable copy under a new name
  den widget check [KIND|FOLDER]   check all widgets or just one (also --json)
  den panel list|kinds    the panels with their parts, and what there is (also --json)
  den panel add NAME | copy ID | remove ID    a panel; the last two also a part
  den panel part PANEL KIND [PLACE] | move PART PANEL [PLACE]    places count from 0
  den panel set ID KEY VALUE [ID KEY VALUE…] | reset ID [KEY]    of a panel or a part
  den panel main [SCREEN] | undo | redo       no screen: the largest
  den panel own           parts of your own, and those to begin with (also --json)
  den panel save PART NAME | place NAME PANEL [PLACE] | forget NAME    keep one you built, use it
  den panel share PART|NAME | paste           one as JSON, to give away; paste reads it (stdin)
  den panel profile [NAME|next|previous]      whole arrangements: which there are, or go to one
  den panel profile add NAME | remove NAME | set NAME name|symbol|when VALUE    when: conditions as JSON
  den panel signal NAME [on|off]              switch a signal that rules listen to
  den panel edit          arrange them with the mouse; again to stop
  den plugin list|on NAME|off NAME|build NAME|offers|get NAME|remove NAME
  den plugin new NAME | try NAME (in a window) | dev NAME (each time you save)
  den addon list|on NAME|off NAME|set NAME KEY VALUE|new NAME
  den get https://…       a plugin, add-on, widget, part or theme from the net
  den live ID TITLE [PERCENT] | live ID done    show in the island what goes on
  den do COMMAND…         run it, and show it in the island until it ends
  den mcp                 for agents: the desktop as tools (Model Context Protocol)
  den agent list          agents on this computer, and whether they know the desktop
  den agent connect [NAME…] | disconnect NAME  give agents Den's tools and guide; no name: all that are here
  den agent run [--with NAME] [--model M] [--trust safe|ask|trust] [--minutes N]
                [--resume CHAT] [--in FOLDER] TASK    (--json tells each step)
  den agent runs          tasks that were given, and their answers
  den agent plan WHEN [--with …] TASK     at 14:30, 'mon-fri 9:00', 'every 2h' or '2026-12-30 9:00'
  den agent plans | on ID | off ID | now ID | forget ID    planned tasks
  den agent board | stop ID    what agents do right now, and an end to it
  den agents              what agents did on the desktop
  den about               what Mirai is, where it comes from and who makes it
  den lock                lock the screen | den lock preview    see it in a window
  den startup             play the power-up again
  den preview             open and close a sample window
  den game [doctor]       display, cooling, profiles and launch checks (doctor adds local package updates)
  den game run -- CMD…    launch a game with the settings from Gaming
  den tuner               how busy it is, and how smooth everything runs
  den voice [say WORDS]   which voice there is, or let it speak
  den shell restart       start the bar and panels again

  For the desktop itself:
  den packs               every theme as JSON
  den settings            every setting as JSON
  den setup               take over the shortcuts, once
  den panel adopt         make panels of the old bar and dock, once
  den panel replace       save what the shell's editor made (JSON on stdin)
  den dress               recolour programs after a theme change
  den watch               do what the reactions say
";

fn main() -> ExitCode {
    // Preserve every game argument, including --json and non-UTF-8 paths.
    let mut launch = std::env::args_os().skip(1);
    if launch.by_ref().take(3).eq(["game", "run", "--"]) {
        return match game::run(&launch.collect::<Vec<_>>()) {
            Ok(()) => ExitCode::SUCCESS,
            Err(e) => { eprintln!("den: {e}"); ExitCode::FAILURE }
        };
    }
    let mut fetch = std::env::args_os().skip(1);
    if fetch.next().is_some_and(|a| a == "fetch") {
        eprintln!("den: {}", den_core::fetch::run(&fetch.collect::<Vec<_>>()));
        return ExitCode::FAILURE;
    }
    let mut args: Vec<String> = std::env::args().skip(1).collect();
    let json = args.iter().position(|a| a == "--json").map(|i| args.remove(i)).is_some();
    let words: Vec<&str> = args.iter().map(String::as_str).collect();
    // `mirai-den-legacy` is a link to this program.
    let legacy = std::env::args_os().next().is_some_and(|p| std::path::Path::new(&p).file_name().is_some_and(|n| n == "mirai-den-legacy"));
    match words[..] {
        _ if legacy => return window(&words),
        ["legacy", ref page @ ..] => return window(page),
        [] => return mirai(&[]).unwrap_or_else(|| window(&[])),
        ["open", page] => return mirai(&[page]).unwrap_or_else(|| window(&[page])),
        _ => {}
    }
    if let ["do", command @ ..] = &words[..] && !command.is_empty() {
        return follow(command);
    }
    match act(&words, json) {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("den: {e}");
            ExitCode::FAILURE
        }
    }
}

fn act(words: &[&str], json: bool) -> Result<(), String> {
    match *words {
        ["-h" | "--help" | "help"] => {
            print!("{HELP}");
            Ok(())
        }
        ["about"] => {
            if json { return show(&den_core::about::page()); }
            print!("{}", den_core::about::text(80));
            Ok(())
        }
        ["theme", "list"] => {
            packs::list().iter().filter(|p| !p.auto).for_each(|p| println!("{}", packs::short_name(&p.name)));
            Ok(())
        }
        ["theme", "template"] => { print!("{}", den_core::theme_file::template()); Ok(()) }
        ["theme", "prompt"] => { print!("{}", den_core::theme_file::PROMPT); Ok(()) }
        ["theme", action @ ("check" | "import"), file] => {
            let draft = den_core::theme_file::from_file(std::path::Path::new(file))?;
            if action == "import" {
                println!("{}", packs::save(&den_core::theme::folders(), &draft)?);
            } else {
                println!("{} · {} · {} wallpapers", draft.title, draft.effect, draft.wallpapers.len());
            }
            Ok(())
        }
        ["theme", "export", name, dir] => {
            let pack = packs::resolve(&den_core::theme::folders(), name).ok_or("Unknown theme")?;
            println!("{}", den_core::theme_file::export(&pack, std::path::Path::new(dir))?.display());
            Ok(())
        }
        ["theme", name] => theme(name, ""),
        ["theme", name, picture] => {
            let pack = packs::resolve(&den_core::theme::folders(), name).ok_or("Unknown theme")?;
            Store::open().choose_theme(&pack, Some(picture))
        }
        ["packs"] => show(&packs::list()),
        ["settings"] => {
            let store = Store::open();
            show(&described(&store, &store.all))
        }
        ["search", ..] => {
            let s = Store::open();
            let hits: Vec<_> = s.search(&words[1..].join(" ")).into_iter().take(20).cloned().collect();
            if json { show(&described(&s, &hits)) } else { hits.iter().for_each(|h| println!("{:<46} {:<10} {}", h.id, brief(&s.get(&h.id)), h.title)); Ok(()) }
        }
        ["get", id] if !id.starts_with("https://") => {
            let s = Store::open();
            match s.setting(id) {
                Some(one) if json => show(&described(&s, std::slice::from_ref(one))[0]),
                Some(_) => { println!("{}", brief(&s.get(id))); Ok(()) }
                None => Err(format!("{}; try: den search", s.missing(id))),
            }
        }
        ["set", id, value] => {
            let mut s = Store::open();
            // Text needs no quotes, unless the setting is a number or switch.
            let value = serde_json::from_str(value).ok().filter(|v: &Value| !matches!(s.setting(id).map(|s| &s.kind), Some(Kind::Text { .. } | Kind::Color)) || v.is_string()).unwrap_or_else(|| value.into());
            s.set(id, value)
        }
        ["reset", id] => Store::open().reset(id),
        ["undo"] => Store::open().undo().map(|n| println!("undone: {n}")),
        ["redo"] => Store::open().redo().map(|n| println!("redone: {n}")),
        ["history"] => {
            let s = Store::open();
            if json { show(&s.past()) } else { s.past().iter().rev().take(30).for_each(|c| println!("{:<32} {} -> {}", c.name, brief(&c.before), brief(&c.after))); Ok(()) }
        }
        ["plugin", "list"] => {
            let s = Store::open();
            for p in plugins::list() {
                let on = s.plugins().get(&p.name) == Some(&true);
                println!("{:<14} {:<4} {}", p.name, if on { "on" } else { "off" }, if p.held { "left out: Hyprland ended soon after loading it" } else if p.fits { "ready" } else if p.built_for.is_some() { "built for another Hyprland" } else { "not built" });
            }
            Ok(())
        }
        ["plugin", "build", name] => plugins::build(name).map(|()| plugins::renew(name)),
        ["plugin", "try", name] => {
            plugins::build(name)?;
            plugins::attempt(name).map(|()| println!("{name} works"))
        }
        ["plugin", "dev", name] => develop(name),
        ["plugin", "new", name] => plugins::create(name).map(|d| println!("{}", d.display())),
        ["plugin", "remove", name] => plugins::remove(name),
        ["plugin", "offers"] => {
            plugins::OFFERS.iter().for_each(|o| println!("{:<18} {}\n{:<18} {}", o.name, o.help, "", o.url));
            Ok(())
        }
        ["plugin", "get", name] => {
            let o = plugins::OFFERS.iter().find(|o| o.name == name).ok_or("that is not offered; try: den plugin offers, or den get <address>")?;
            plugins::install(o.url, o.name).map(|n| println!("{n} is ready; switch it on with: den plugin on {n}"))
        }
        ["get", at, ref name @ ..] if at.starts_with("https://") => den_core::addons::get(at, name.first().unwrap_or(&"")).map(|(what, n)| {
            let _ = match what { "widget" => tell_shell(&["widgets", "refresh"]), "part" => tell_shell(&["panelParts", "reload"]), _ => tell_shell(&["addons", "reload"]) };
            println!("{what} {n}");
            if what == "part" { panel::warn(&n); }
        }),
        ["addon", "list"] => {
            let (s, all) = (Store::open(), den_core::addons::list());
            if json {
                return show(&all.iter().map(|t| { let mut v = json!(t); (v["folder"], v["own"], v["files"]) = (json!(t.folder), json!(t.own), json!(["Main.qml", "Bar.qml"].iter().filter(|f| t.folder.join(f).is_file()).collect::<Vec<_>>())); v }).collect::<Vec<_>>());
            }
            let on = den_core::addons::chosen(&s);
            all.iter().for_each(|t| println!("{:<14} {:<4} {}", t.name, if on.get(&t.name).is_some_and(|c| c.on) { "on" } else { "off" }, t.title));
            Ok(())
        }
        ["addon", state @ ("on" | "off"), name] => den_core::addons::switch(&mut Store::open(), name, state == "on"),
        ["addon", "set", name, key, value] => den_core::addons::set(&mut Store::open(), name, key, &serde_json::from_str(value).unwrap_or_else(|_| value.into())),
        ["addon", "new", name] => den_core::addons::create(name).map(|d| println!("{}", d.display())),
        ["addon", "reload"] => tell_shell(&["addons", "reload"]),
        ["plugin", state @ ("on" | "off"), name] => plugin(name, state == "on", ""),
        ["widget", ref rest @ ..] => widget(rest, json),
        ["panel", ref rest @ ..] => panel::act(rest, json),
        ["dress", ..] => Store::open().redress(),
        ["wall", "sort", file] => spots::sort(std::path::Path::new(file)).map(|s| println!("{s}")),
        ["wall", "next"] => walls::next(&mut Store::open(), false).map(|p| println!("{p}")),
        ["wall", "own"] => walls::wear(&mut Store::open(), "", "", false),
        ["wall", at] => wall(at, ""),
        ["wall", at, screen] if at != "find" => wall(at, screen),
        ["wall", "find", from, ref more @ ..] => {
            let source = SOURCES.iter().find(|s| s.1 == from).ok_or_else(|| format!("look in one of: {}", SOURCES.map(|s| s.1).join(", ")))?.0;
            let found = den_core::walls::search(source, &more.join(" "), 1, &Store::open().wallpaper_folder())?;
            if json { show(&found) } else { found.iter().for_each(|f| println!("{:<24} {}", f.words, f.at)); Ok(()) }
        }
        ["look", "list"] => {
            looks::list().iter().for_each(|(n, about)| println!("{n:<24} {about}"));
            Ok(())
        }
        ["backup"] => den_core::system::back_up(&den_core::config_dir(), &den_core::system::backup_dir(), "mine").map(|n| println!("{n}")),
        ["backup", "list"] => {
            den_core::system::backups(&den_core::system::backup_dir()).iter().for_each(|(n, size)| println!("{n:<40} {:.1} MB", *size as f64 / 1e6));
            Ok(())
        }
        ["backup", "restore", name] => den_core::system::restore(&den_core::config_dir(), &den_core::system::backup_dir(), name).and_then(|()| {
            den_core::hypr::request("reload")?;
            restart_shell()
        }),
        ["look", "save", name] => looks::save(&Store::open(), name),
        ["look", name] => looks::wear(&mut Store::open(), name),
        ["apply-as-root"] => den_core::greet::apply_as_root(),
        ["lock", "preview"] => tell_shell(&["lock", "preview"]),
        ["mcp"] => mcp::serve(),
        ["watch"] => watch::run(),
        ["game"] | ["game", "doctor"] => game::report(words.len() == 2, json),
        ["game", ..] => Err("Usage: den game [doctor] [--json] or den game run -- PROGRAM [ARG ...]".into()),
        ["voice", "say", said] => den_core::voice::say(&Store::open(), said),
        ["pad"] => den_core::pad::run(false),
        ["pad", "all"] => den_core::pad::run(true),
        ["ambience", folder] => den_core::ambience::play(std::path::Path::new(folder)),
        ["voice"] => den_core::voice::found(&Store::open()).map(|e| println!("{e:?}")),
        ["startup"] => tell_shell(&["startup", "play"]),
        ["preview"] => appearance::sample_window().map_err(|e| e.to_string()),
        ["readings"] => den_core::live::stream(1.0),
        ["readings", pause] => den_core::live::stream(pause.parse().map_err(|_| "say the pause in seconds")?),
        ["tuner"] => {
            let (s, now) = (Store::open(), den_core::tuner::now());
            let (t, all) = (den_core::tuner::Tuner::read(&s), den_core::tuner::levels());
            let now = now.filter(|_| t.on);
            if !json {
                match now {
                    Some(n) => {
                        let unit = if t.watch == "heat" { "°C" } else { "%" };
                        println!("{:<16} {:.0}{unit} current, {:.0}{unit} smoothed", t.watch, n.load, n.held);
                    }
                    None => println!("{}", if t.on { "Waiting for den watch" } else { "Automatic tuning off" }),
                }
            }
            let mut targets = serde_json::Map::new();
            for (key, name, id) in den_core::tuner::PARTS {
                let level = if t.on { all.levels.get(key).copied().unwrap_or(100.0) } else { 100.0 };
                let full = den_core::tuner::full(&s, id, all.hz());
                let fps = t.fps(full, level);
                targets.insert(key.to_owned(), json!(fps));
                if !json { println!("{name:<16} {fps:.0} fps ({level:.0}%)"); }
            }
            if json {
                return show(&json!({ "on": t.on, "sensor": t.watch, "now": now, "levels": all, "target_fps": targets }));
            }
            Ok(())
        }
        ["agent", ref rest @ ..] => agent::act(rest, json),
        ["agents"] => {
            den_core::agents::seen(40).iter().for_each(|e| println!("{:<16} {:<10} {}", e.agent, e.end.split(':').next().unwrap_or_default(), e.what));
            Ok(())
        }
        ["live", id, "done"] => tell_shell(&["live", "done", id]),
        ["live", id, title] => tell_shell(&["live", "task", id, title, "-1"]),
        ["live", id, title, at] => tell_shell(&["live", "task", id, title, at]),
        ["lock"] => lock(),
        ["shell", "restart"] => restart_shell(),
        ["setup"] => {
            Store::open().adopt_binds();
            Ok(())
        }
        _ => Err("I don't know that; try: den --help".into()),
    }
}

fn wall(at: &str, screen: &str) -> Result<(), String> {
    let mut s = Store::open();
    let path = if at.starts_with("https://") { den_core::walls::get(at, &s.wallpaper_folder())? } else { std::path::absolute(at).map_err(|e| e.to_string())? };
    walls::wear(&mut s, &path.to_string_lossy(), screen, false)
}

fn hypr_screens() -> Vec<String> {
    let all = den_core::hypr::json("monitors").ok().and_then(|v| Some(v.as_array()?.iter().filter_map(|m| m["name"].as_str().map(str::to_owned)).collect()));
    all.unwrap_or_default()
}

pub fn show(v: &impl serde::Serialize) -> Result<(), String> {
    println!("{}", serde_json::to_string(v).map_err(|e| e.to_string())?);
    Ok(())
}

/// Settings with their values, for programs that read them.
fn described(s: &Store, some: &[Setting]) -> Vec<Value> {
    let one = |x: &Setting| {
        let mut v = serde_json::to_value(x).expect("plain data");
        v["value"] = s.get(&x.id);
        v["changed"] = s.is_set(&x.id).into();
        v
    };
    some.iter().map(one).collect()
}

fn brief(v: &Value) -> String {
    let s = v.as_str().map_or_else(|| v.to_string(), str::to_owned);
    if s.chars().count() > 40 { format!("{}…", s.chars().take(39).collect::<String>()) } else { s }
}

fn theme(name: &str, by: &str) -> Result<(), String> {
    let mut s = Store::open();
    s.by = by.into();
    let pack = if name == "next" {
        let mut all = packs::list();
        all.retain(|p| !p.auto);
        let now = s.look().theme;
        let at = all.iter().position(|p| p.name == now).map_or(0, |i| i + 1);
        let count = all.len().max(1);
        all.into_iter().nth(at % count)
    } else {
        packs::resolve(&den_core::theme::folders(), name)
    };
    let pack = pack.ok_or_else(|| format!("there is no theme '{name}'; try: den theme list"))?;
    s.choose_theme(&pack, None)
}

/// Marks those with mistakes as broken. False without a linter.
pub fn lint_widgets(types: &mut [widgets::Type]) -> Result<bool, String> {
    // Quickshell provides qs.* imports at runtime. Only ask Qt 6 for syntax,
    // without instantiating a widget or reading settings from its folder.
    let lint = std::path::Path::new("/usr/lib/qt6/bin/qmllint");
    if !lint.is_file() {
        return Ok(false);
    }
    for t in types.iter_mut().filter(|t| t.broken.is_none()) {
        let out = std::process::Command::new(lint)
            .args(["--bare", "--ignore-settings", "--only-explicit-categories"])
            .arg(t.folder.join("Widget.qml"))
            .output().map_err(|e| format!("qmllint: {e}"))?;
        if !out.status.success() {
            let msg = String::from_utf8_lossy(&out.stderr);
            t.broken = Some(msg.trim().lines().next().unwrap_or("Widget.qml failed qmllint").into());
        }
    }
    Ok(true)
}

fn widget_check(mut types: Vec<widgets::Type>, target: Option<&str>, json: bool) -> Result<(), String> {
    if let Some(name) = target {
        types.retain(|t| t.name == name);
        if types.is_empty() {
            let path = std::path::Path::new(name);
            if !path.is_dir() {
                return Err(format!("no widget or folder '{name}'"));
            }
            types.push(widgets::check_folder(path)?);
        }
    }
    if !lint_widgets(&mut types)? {
        eprintln!("Qt 6 qmllint unavailable, skipping QML syntax checks");
    }
    if json {
        show(&types)?;
    } else {
        for t in &types {
            println!("{:<16} {}", t.name, t.broken.as_deref().unwrap_or("OK"));
        }
    }
    let count = types.iter().filter(|t| t.broken.is_some()).count();
    if count > 0 {
        return Err(format!("{count} of {} widgets failed validation", types.len()));
    }
    Ok(())
}

fn widget(args: &[&str], json: bool) -> Result<(), String> {
    // Discovery runs whenever a user plugin changes. It needs neither
    // Hyprland queries nor a copy of the entire Den undo history.
    let types = widgets::types();
    match *args {
        ["refresh"] => return tell_shell(&["widgets", "refresh"]),
        ["list"] => {
            let all = Store::list_widgets()?;
            if json { return show(&all); }
            for w in all {
                let screen = if w.screen.is_empty() { "all" } else { &w.screen };
                println!("{:<18} {:<12} {:.2} {:.2}  x{:.2}  {screen}", w.id, w.kind, w.x, w.y, w.scale);
            }
            return Ok(());
        }
        ["types"] if json => return show(&types),
        ["check"] | ["check", _] => return widget_check(types, args.get(1).copied(), json),
        ["types"] => {
            types.iter().for_each(|t| println!("{:<14} {}{}", t.name, t.title, t.broken.as_ref().map_or(String::new(), |e| format!("  ({e})"))));
            return Ok(());
        }
        ["edit"] => return den_core::hypr::eval("hl.dispatch(hl.dsp.global('furarchy:widgets'))"),
        ["reload"] => return restart_shell(),
        ["new", name] => {
            println!("{}", widgets::create(name)?.display());
            return Ok(());
        }
        ["fork", kind, name] => {
            println!("{}", widgets::fork(&types, kind, name)?.display());
            return Ok(());
        }
        ["fork", ..] => return Err("usage: den widget fork KIND \"New name\"".into()),
        _ => {}
    }
    let mut s = Store::widget_editor()?;
    let mut all = s.widgets().to_vec();
    let mut added = None;
    let at = |id: &str| s.widgets().iter().position(|w| w.id == id).ok_or_else(|| format!("no widget instance '{id}'"));
    let number = |t: &str| t.parse::<f64>().ok().filter(|n| n.is_finite()).ok_or_else(|| format!("'{t}' is not a finite number"));
    match *args {
        ["adopt"] => {
            let filled = den_core::state_dir().join("gamebar-filled");
            if !filled.exists() {
                for (kind, x, y) in [("capture", 0.135, 0.18), ("mixer", 0.335, 0.32), ("ambience", 0.135, 0.5), ("perf", 0.86, 0.2), ("playtime", 0.86, 0.45), ("switches", 0.86, 0.72)] {
                    if let Some(t) = types.iter().find(|t| t.name == kind && t.broken.is_none()) {
                        let new = widgets::Widget { x, y, screen: "gamebar".into(), ..widgets::fresh(t, &all) };
                        all.push(new);
                    }
                }
                s.set_widgets("Widgets for the game bar", &all)?;
                den_core::desktop::write(&filled, b"").map_err(|e| e.to_string())?;
            }
            // Once: what end-4's own widgets were becomes two of ours.
            let done = den_core::state_dir().join("widgets-adopted");
            if done.exists() {
                return Ok(());
            }
            let old = std::fs::read(den_core::config_dir().join("furarchy/shell/config.json")).ok().and_then(|t| serde_json::from_slice(&t).ok()).unwrap_or_default();
            let size = den_core::system::plugged().first().map_or((1920.0, 1080.0), |p| (f64::from(p.now.width) / p.now.scale, f64::from(p.now.height) / p.now.scale));
            if widgets::adopt(&old, size, &mut all) {
                s.set_widgets("The clock and weather are widgets now", &all)?;
            }
            return den_core::desktop::write(&done, b"").map_err(|e| e.to_string());
        }
        ["add", kind] | ["add", kind, _, _, _] => {
            let t = types.iter().find(|t| t.name == kind).ok_or_else(|| format!("there is no widget '{kind}'; try: den widget types"))?;
            t.ensure_ready()?;
            let mut new = widgets::fresh(t, &all);
            if let [_, _, x, y, screen] = *args {
                (new.x, new.y) = (number(x)?.clamp(0.0, 1.0), number(y)?.clamp(0.0, 1.0));
                new.screen = screen.into();
            }
            added = Some(new.id.clone());
            all.push(new);
        }
        [action @ ("undo" | "redo")] => {
            let name = s.widget_history(action == "redo")?;
            s.flush_checked()?;
            println!("{name}");
            return Ok(());
        }
        ["reset", id] | ["reset", id, _] => {
            let options = &mut all[at(id)?].set;
            if let Some(key) = args.get(2) {
                options.remove(*key).ok_or_else(|| format!("no override for '{key}'"))?;
            } else {
                options.clear();
            }
        }
        ["copy", id] | ["copy", id, _] => {
            let old = &all[at(id)?];
            let t = types.iter().find(|t| t.name == old.kind).ok_or("its kind is gone")?;
            t.ensure_ready()?;
            let new = widgets::duplicate(t, &all, old, args.get(2).copied());
            added = Some(new.id.clone());
            all.push(new);
        }
        // Several at once: ID KEY VALUE, again and again.
        ["set", _, _, _] | ["change", ..] if args.len() > 1 && args.len() % 3 == 1 => {
            for c in args[1..].as_chunks::<3>().0 {
                let w = &mut all[at(c[0])?];
                let text = types.iter().find(|t| t.name == w.kind)
                    .and_then(|t| t.options.iter().find(|o| o.key == c[1]))
                    .is_some_and(|o| matches!(o.kind, Kind::Text { .. }));
                let value = if text {
                    serde_json::from_str::<String>(c[2]).unwrap_or_else(|_| c[2].into()).into()
                } else {
                    serde_json::from_str(c[2]).unwrap_or_else(|_| number(c[2]).map_or_else(|_| c[2].into(), Value::from))
                };
                widgets::set(w, &types, c[1], value)?;
            }
        }
        ["remove", id] => {
            all.remove(at(id)?);
        }
        ["place", id, x, y] | ["place", id, x, y, _] => {
            let i = at(id)?;
            widgets::set(&mut all[i], &types, "x", number(x)?.into())?;
            widgets::set(&mut all[i], &types, "y", number(y)?.into())?;
            if let Some(scale) = args.get(4) {
                widgets::set(&mut all[i], &types, "scale", number(scale)?.into())?;
            }
        }
        // ID, its size as parts of the screen, the wallpaper, quiet or busy, and
        // where others are: [[x, y, width, height], ...].
        ["spot", id, w, h, wallpaper, how, ref others @ ..] => {
            let i = at(id)?;
            let (x, y) = spots::find(std::path::Path::new(wallpaper), number(w)?, number(h)?, how == "busy", &others.first().and_then(|t| serde_json::from_str::<Vec<[f64; 4]>>(t).ok()).unwrap_or_default())?;
            (all[i].x, all[i].y) = (x, y);
        }
        _ => return Err("I don't know that; try: den --help".into()),
    }
    let name = args.get(1).map_or("Widgets", |n| n);
    s.set_widgets(&format!("Widget {name}"), &all)?;
    s.flush_checked()?;
    if let Some(id) = added { println!("{id}"); }
    Ok(())
}

fn plugin(name: &str, on: bool, by: &str) -> Result<(), String> {
    let mut s = Store::open();
    s.by = by.into();
    plugins::switch(&mut s, name, on)
}

/// Build and try a plugin each time its source changes.
fn develop(name: &str) -> Result<(), String> {
    let p = plugins::find(name)?;
    let newest = || std::fs::read_dir(&p.source).into_iter().flatten().flatten().filter(|e| e.path().is_file()).filter_map(|e| e.metadata().ok()?.modified().ok()).max();
    let mut last = None;
    println!("watching {}; stop with Ctrl+C", p.source.display());
    loop {
        let now = newest();
        if now != last {
            last = now;
            match plugins::build(name).and_then(|()| plugins::attempt(name)) {
                Ok(()) => {
                    plugins::renew(name);
                    println!("{name} works");
                }
                Err(e) => eprintln!("{e}"),
            }
        }
        std::thread::sleep(std::time::Duration::from_millis(500));
    }
}

fn shell_dir() -> Result<std::path::PathBuf, String> {
    // Quickshell derives its instance ID from the path as launched.
    // Resolving symlinks here would address a different instance.
    let dir = std::path::absolute(den_core::shell_dir()).map_err(|e| format!("the shell is gone: {e}"))?;
    if !dir.join("shell.qml").is_file() {
        return Err(format!("no shell.qml in {}", dir.display()));
    }
    Ok(dir)
}

/// Call a function of the shell.
fn tell_shell(call: &[&str]) -> Result<(), String> {
    let out = std::process::Command::new("qs").arg("-p").arg(shell_dir()?).args(["ipc", "call", "--"]).args(call).output().map_err(|e| format!("qs: {e}"))?;
    if out.status.success() { Ok(()) } else { Err("the shell does not answer".into()) }
}

/// Run a command, with a sign in the island until it is over.
fn follow(command: &[&str]) -> ExitCode {
    let id = format!("do-{}", std::process::id());
    let title = command.join(" ");
    let _ = tell_shell(&["live", "task", &id, &title, "-1"]);
    let since = std::time::Instant::now();
    let end = std::process::Command::new(command[0]).args(&command[1..]).status();
    let _ = tell_shell(&["live", "done", &id]);
    let code = match end {
        Ok(s) => s.code().unwrap_or(1),
        Err(e) => {
            eprintln!("den: {}: {e}", command[0]);
            127
        }
    };
    // Short ones were watched.
    if since.elapsed().as_secs() >= 10 {
        let _ = den_core::agents::notify(if code == 0 { "Finished" } else { "Failed" }, &title, &[], code != 0, std::time::Duration::ZERO);
    }
    ExitCode::from(u8::try_from(code).unwrap_or(1))
}

fn restart_shell() -> Result<(), String> {
    let shell = shell_dir()?;
    let qs = |args: &[&str]| std::process::Command::new("qs").args(args).arg("-p").arg(&shell).output();
    let _ = qs(&["kill"]); // it may not be running
    // One that hangs does not listen, and a second beside it helps nobody.
    let mine = format!("^qs -d -p {}$", shell.display());
    let signal = |how: &str| std::process::Command::new("pkill").args([how, "-f", &mine]).status().is_ok_and(|s| s.success());
    for how in ["-0", "-0", "-0", "-0", "-TERM", "-0", "-0", "-KILL"] {
        std::thread::sleep(std::time::Duration::from_millis(250));
        if !signal(how) {
            break;
        }
    }
    let out = qs(&["-d"]).map_err(|e| format!("cannot start the shell: {e}"))?;
    if out.status.success() { Ok(()) } else { Err("the shell does not start; see: qs log".into()) }
}

fn lock() -> Result<(), String> {
    den_core::hypr::eval("hl.dispatch(hl.dsp.global('quickshell:lock'))")
}

/// The window is Mirai Den, the one beside this program or in PATH. It takes this
/// program's place, so this only comes back when it is not here.
fn mirai(page: &[&str]) -> Option<ExitCode> {
    use std::os::unix::process::CommandExt;
    let beside = std::env::current_exe().ok().map(|p| p.with_file_name("mirai-den")).filter(|p| p.is_file());
    let e = std::process::Command::new(beside.unwrap_or_else(|| "mirai-den".into())).args(page).exec();
    if e.kind() != std::io::ErrorKind::NotFound {
        eprintln!("den: Mirai Den does not start: {e}");
    }
    None
}

/// The window from before.
fn window(page: &[&str]) -> ExitCode {
    let at = if page.is_empty() { Ok(()) } else { app::open_at(&page.join(" ")) };
    match at.and_then(|()| app::run().map_err(|e| e.to_string())) {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("den: {e}");
            ExitCode::FAILURE
        }
    }
}
