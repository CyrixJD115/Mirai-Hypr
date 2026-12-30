//! `den panel`: the panels at the edges of the screens. The shell's editor saves
//! through here as well, so that all of it has a step back.

use crate::{show, tell_shell};
use den_core::settings::panels::made::{self, Made};
use den_core::settings::panels::{Catalog, Layout, rules};
use den_core::settings::{Kind, Store};
use serde_json::Value;

pub fn act(args: &[&str], json: bool) -> Result<(), String> {
    match *args {
        ["list"] => return list(json),
        ["kinds"] => return kinds(json),
        ["edit"] => return tell_shell(&["panels", "edit"]),
        ["adopt"] => {
            let on = || den_core::system::plugged().iter().filter(|p| p.now.on && p.now.mirror.is_empty()).map(|p| p.now.name.clone()).collect();
            return Store::adopt_panels(&den_core::config_dir(), on).map(|new| println!("{}", if new { "The bar and the dock are panels now" } else { "There are panels already" }));
        }
        ["replace"] => return replace(),
        ["own"] => return own(json),
        ["profile"] => return profiles(json),
        ["profile", name] => { reach(name)?; return tell_shell(&["panels", "profile", name]) }
        ["signal", name] | ["signal", name, _] => return tell_shell(&["panels", "tell", name, args.get(2).copied().unwrap_or("switch")]),
        ["forget", name] => { made::forget(name)?; reload(); return Ok(()) }
        ["share", name] => return share(name),
        ["paste"] => return paste(),
        ["save", id, name] => {
            let (c, mut all) = (Catalog::read()?, Store::list_panels()?.in_use());
            let part = all.part(id)?;
            let new = made::save(&Made::of(&c, part, name)?, part.set.get("saved").and_then(Value::as_str))?;
            reload();
            println!("{new}");
            return Ok(());
        }
        _ => {}
    }
    let mut s = Store::panel_editor()?;
    if let [action @ ("undo" | "redo")] = *args {
        let name = s.panel_history(action == "redo")?;
        s.flush_checked()?;
        println!("{name}");
        return Ok(());
    }
    let (c, mut all) = (Catalog::read()?, s.panels().clone());
    if let ["profile", ref rest @ ..] = *args {
        let name = profile(&c, &mut all, rest)?;
        s.set_panels(&name, &all)?;
        return s.flush_checked();
    }
    // The arrangement in use is the one that is meant.
    let at = rules::active(&all);
    all.swap(&at)?;
    let place = |t: Option<&&str>| t.map(|t| t.parse::<usize>().map_err(|_| format!("'{t}' is not a place; they count from 0"))).transpose();
    let mut new = None;
    let name = match *args {
        ["add", name] => {
            new = Some(all.add(name));
            format!("New panel {name}")
        }
        ["copy", id] => {
            new = Some(all.copy(id)?);
            format!("{} copied", all.called(&c, id))
        }
        ["remove", id] => {
            let name = all.called(&c, id);
            all.remove(&c, id)?;
            format!("{name} removed")
        }
        // Several at once: ID KEY VALUE, again and again.
        ["set", ref rest @ ..] if !rest.is_empty() && rest.len().is_multiple_of(3) => {
            let each = rest.as_chunks::<3>().0.iter().map(|[id, key, value]| {
                let v = read(&c, &all, id, key, value);
                all.change(&c, id, key, &v)
            });
            step_name(each.collect::<Result<_, _>>()?)
        }
        ["reset", id] | ["reset", id, _] => {
            all.reset(id, args.get(2).copied())?;
            format!("{}: as it was made", all.called(&c, id))
        }
        ["part", panel, kind] | ["part", panel, kind, _] => {
            let id = all.insert(&c, panel, kind, place(args.get(3))?)?;
            let name = format!("{} added", all.called(&c, &id));
            new = Some(id);
            name
        }
        ["place", name, panel] | ["place", name, panel, _] => {
            let id = place_made(&c, &mut all, name, panel, place(args.get(3))?)?;
            new = Some(id);
            format!("{} added", made::need(name)?.title)
        }
        ["move", id, panel] | ["move", id, panel, _] => {
            all.shift(id, panel, place(args.get(3))?)?;
            format!("{} moved", all.called(&c, id))
        }
        ["main"] | ["main", _] => {
            all.main = args.get(1).copied().unwrap_or_default().trim().into();
            "Main screen".into()
        }
        _ => return Err("I don't know that; try: den --help".into()),
    };
    all.swap(&at)?;
    s.set_panels(&name, &all)?;
    s.flush_checked()?;
    if let Some(id) = new { println!("{id}"); }
    Ok(())
}

fn reach(name: &str) -> Result<(), String> {
    if ["next", "previous", rules::FIRST].contains(&name) { Ok(()) } else { Store::list_panels()?.profile(name).map(|_| ()) }
}

fn profiles(json: bool) -> Result<(), String> {
    let all = Store::list_panels()?;
    let now = rules::active(&all);
    if json {
        let list: Vec<Value> = all.profiles.iter().map(|p| serde_json::json!({ "name": p.name, "symbol": p.symbol, "when": p.when, "panels": p.panels.len() })).collect();
        return show(&serde_json::json!({ "now": now, "profiles": list }));
    }
    for name in std::iter::once(rules::FIRST).chain(all.profiles.iter().map(|p| p.name.as_str())) {
        println!("{} {name}", if name == now { "*" } else { " " });
    }
    Ok(())
}

fn profile(c: &Catalog, all: &mut Layout, args: &[&str]) -> Result<String, String> {
    match *args {
        ["add", name] => {
            // Like the one that is shown.
            let at = rules::active(all);
            all.swap(&at)?;
            all.add_profile(name)?;
            all.swap(&at)?;
            Ok(format!("New profile {name}"))
        }
        ["remove", name] => { all.remove_profile(name)?; Ok(format!("Profile {name} removed")) }
        ["set", name, key, value] => {
            let v = serde_json::from_str(value).ok().filter(|_| key == "when").unwrap_or_else(|| value.into());
            all.change_profile(c, name, key, &v)?;
            Ok(format!("Profile {name}"))
        }
        _ => Err("usage: den panel profile [NAME|next|previous] | add NAME | remove NAME | set NAME name|symbol|when VALUE".into()),
    }
}

/// One kept under a name, as a part of its own that can be changed freely.
pub fn place_made(c: &Catalog, all: &mut Layout, name: &str, panel: &str, place: Option<usize>) -> Result<String, String> {
    let set = made::need(name)?.placed();
    let id = all.insert(c, panel, made::MADE, place)?;
    all.part(&id)?.set = set;
    Ok(id)
}

fn reload() {
    let _ = tell_shell(&["panelParts", "reload"]);
}

fn own(json: bool) -> Result<(), String> {
    let all = made::list(&Catalog::read()?);
    if json {
        return show(&all.iter().map(|m| {
            let mut v = serde_json::json!(m);
            (v["placed"], v["commands"]) = (m.placed().into(), serde_json::json!(m.commands()));
            v
        }).collect::<Vec<_>>());
    }
    for m in all {
        println!("{:<14} {:<18} {}", m.name, m.title, m.broken.map_or(m.help, |e| format!("broken: {e}")));
    }
    Ok(())
}

fn share(name: &str) -> Result<(), String> {
    let (c, mut all) = (Catalog::read()?, Store::list_panels()?.in_use());
    let mut one = match all.part(name) {
        Ok(part) => { let title = made_title(part); Made::of(&c, part, &title)? }
        Err(_) => made::need(name)?,
    };
    one.portable()?;
    one.from.clear();
    let mut v = serde_json::json!(one);
    for k in ["name", "own"] { v.as_object_mut().expect("a struct").remove(k); }
    println!("{}", serde_json::to_string_pretty(&v).map_err(|e| e.to_string())?);
    Ok(())
}

fn made_title(part: &den_core::settings::panels::Part) -> String {
    part.set.get("saved").and_then(Value::as_str).and_then(made::find).map_or_else(|| "My part".into(), |m| m.title)
}

fn paste() -> Result<(), String> {
    use std::io::Read;
    let mut text = vec![];
    std::io::stdin().lock().take(70 * 1024).read_to_end(&mut text).map_err(|e| e.to_string())?;
    let one = Made { from: "pasted".into(), ..Made::parse(&Catalog::read()?, &text)? };
    one.portable()?;
    let name = made::save(&one, None)?;
    reload();
    println!("{name}");
    warn(&name);
    Ok(())
}

/// The commands of a part from somebody else.
pub fn warn(name: &str) {
    let all = made::find(name).map(|m| m.commands()).unwrap_or_default();
    if all.is_empty() { return; }
    println!("It has commands. They run only after you allow them, for each part you make of it:");
    all.iter().for_each(|c| println!("  {}", c.replace(|c: char| c.is_control(), " ")));
}

/// Many changes at once are one step: named after the first.
pub fn step_name(mut each: Vec<String>) -> String {
    each.dedup();
    let first = each.first().cloned().unwrap_or_else(|| "Panels".into());
    if each.len() < 2 { first } else { format!("{first} and {} more", each.len() - 1) }
}

/// Text needs no quotes, unless the option is a number or switch.
fn read(c: &Catalog, all: &Layout, id: &str, key: &str, value: &str) -> Value {
    let text = matches!(key, "name" | "screens" | "from" | "saved") || c.option(all, id, key).is_some_and(|o| matches!(o.kind, Kind::Text { .. }));
    if text && !(key == "screens" && value.starts_with('[')) {
        return serde_json::from_str::<String>(value).unwrap_or_else(|_| value.into()).into();
    }
    serde_json::from_str(value).unwrap_or_else(|_| value.into())
}

fn list(json: bool) -> Result<(), String> {
    let all = Store::list_panels()?.in_use();
    if json {
        return show(&all);
    }
    if !all.main.is_empty() {
        println!("main screen: {}", all.main);
    }
    let words = |set: &serde_json::Map<String, Value>| set.iter().map(|(k, v)| format!("{k}={}", v.as_str().map_or_else(|| v.to_string(), str::to_owned))).collect::<Vec<_>>().join(" ");
    for p in &all.panels {
        let where_ = if p.within.is_empty() { p.screens.join(", ") } else { format!("in {}", p.within) };
        println!("{:<20} {}{}  {}", p.id, p.name, if where_.is_empty() { where_ } else { format!(" ({where_})") }, words(&p.set));
        p.parts.iter().enumerate().for_each(|(i, q)| println!("{:>4} {:<15} {:<12} {}", i, q.id, q.kind, words(&q.set)));
    }
    Ok(())
}

fn kinds(json: bool) -> Result<(), String> {
    if json {
        // As the shell reads it: it has more there than Den needs to know.
        let path = den_core::shell_dir().join("panel/catalog.json");
        let text = std::fs::read(&path).map_err(|e| format!("{}: {e}", path.display()))?;
        return show(&serde_json::from_slice::<Value>(&text).map_err(|e| format!("{}: {e}", path.display()))?);
    }
    let c = Catalog::read()?;
    println!("a panel: {}", keys(&c.panel));
    println!("every part: {}", keys(&c.part));
    c.parts.iter().for_each(|s| println!("{:<12} {:<16} {}", s.name, s.title, keys(&s.options)));
    Ok(())
}

fn keys(all: &[den_core::settings::widgets::Opt]) -> String {
    all.iter().map(|o| o.key.as_str()).collect::<Vec<_>>().join(", ")
}

/// What the shell's editor made of it, unless somebody else was faster:
/// `{"was": …, "now": …, "name": "Clock moved"}`.
fn replace() -> Result<(), String> {
    #[derive(serde::Deserialize)]
    struct New {
        was: Value,
        now: Value,
        #[serde(default)]
        name: String,
    }
    let new: New = serde_json::from_reader(std::io::stdin().lock()).map_err(|e| format!("replace: {e}"))?;
    let read = |v: &Value| Layout::from_json(v.to_string().as_bytes());
    let mut s = Store::panel_editor()?;
    if *s.panels() != read(&new.was)? {
        return Err("the panels were changed elsewhere meanwhile; nothing was saved".into());
    }
    s.set_panels(if new.name.trim().is_empty() { "Panels" } else { new.name.trim() }, &read(&new.now)?)?;
    s.flush_checked()
}
