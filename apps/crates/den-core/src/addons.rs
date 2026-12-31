//! Add-ons for the shell: a folder of QML with an `addon.json`. `Main.qml` is
//! loaded once and may do anything; `Bar.qml` is shown in the bar. The
//! built-in ones are in the shell, the user's own in
//! `~/.config/furarchy/addons`.

use crate::job::{Ear, Nobody};
use crate::settings::panels::made;
use crate::settings::Store;
use crate::settings::widgets::{Type, read_kind};
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

/// What the user chose for one.
#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Chosen {
    pub on: bool,
    pub set: Map<String, Value>,
}

pub fn own_dir() -> PathBuf {
    crate::config_dir().join("furarchy/addons")
}

pub fn list() -> Vec<Type> {
    let built_in = crate::shell_dir().join("addons");
    let built_in = built_in.canonicalize().unwrap_or(built_in);
    let mut all: Vec<Type> = vec![];
    for (dir, own) in [(own_dir(), true), (built_in, false)] {
        for e in std::fs::read_dir(dir).into_iter().flatten().flatten() {
            if let Some(t) = read_kind(&e.path(), own, "addon.json", &["Main.qml", "Bar.qml"]).filter(|t| !all.iter().any(|a| a.name == t.name)) {
                all.push(t);
            }
        }
    }
    all.sort_by(|a, b| a.title.cmp(&b.title));
    all
}

pub fn chosen(s: &Store) -> BTreeMap<String, Chosen> {
    serde_json::from_value(s.desktop_value("addons")).unwrap_or_default()
}

fn save(s: &mut Store, title: &str, all: &BTreeMap<String, Chosen>) -> Result<(), String> {
    s.change("desktop:addons", title, serde_json::to_value(all).map_err(|e| e.to_string())?)
}

fn find(name: &str) -> Result<Type, String> {
    list().into_iter().find(|t| t.name == name).ok_or_else(|| format!("there is no add-on '{name}'"))
}

pub fn switch(s: &mut Store, name: &str, on: bool) -> Result<(), String> {
    let t = find(name)?;
    let mut all = chosen(s);
    all.entry(name.into()).or_default().on = on;
    save(s, &format!("{} {}", t.title, if on { "on" } else { "off" }), &all)
}

pub fn set(s: &mut Store, name: &str, key: &str, v: &Value) -> Result<(), String> {
    let t = find(name)?;
    let o = t.options.iter().find(|o| o.key == key).ok_or_else(|| format!("{name} has no '{key}'; there are: {}", t.options.iter().map(|o| o.key.as_str()).collect::<Vec<_>>().join(", ")))?;
    let mut all = chosen(s);
    all.entry(name.into()).or_default().set.insert(key.into(), o.kind.check(v).map_err(|e| format!("{}: {e}", o.title))?);
    save(s, &format!("{}: {}", t.title, o.title), &all)
}

/// Start one of the user's own. Returns its folder.
pub fn create(name: &str) -> Result<PathBuf, String> {
    let id = crate::plain_name(name).ok_or("give it a name with letters or numbers")?;
    if list().iter().any(|t| t.name == id) {
        return Err(format!("there is already an add-on '{id}'"));
    }
    let dir = own_dir().join(&id);
    let about = json!({ "title": name.trim(), "help": "", "options": [{ "key": "words", "title": "Words", "kind": "text", "hint": "anything", "default": "Hello" }] });
    for (file, text) in [("addon.json", serde_json::to_string_pretty(&about).expect("plain data")), ("Bar.qml", include_str!("start/Bar.qml").into()), ("Main.qml", include_str!("start/Main.qml").into())] {
        crate::desktop::write(&dir.join(file), text.as_bytes()).map_err(|e| format!("{}: {e}", dir.display()))?;
    }
    Ok(dir)
}

/// Something from the net: a plugin, an add-on, a widget, a panel part or a theme. Says
/// what it was and its name.
pub fn get(url: &str, name: &str) -> Result<(&'static str, String), String> {
    get_heard(url, name, &Nobody)
}

pub fn get_heard(url: &str, name: &str, ear: &dyn Ear) -> Result<(&'static str, String), String> {
    let (url, folder) = crate::plugins::address(url)?;
    let work = std::env::temp_dir().join(format!("den-get-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&work);
    let result = crate::plugins::fetch(&url, &work, ear).and_then(|()| {
        if work.join("hyprpm.toml").is_file() {
            return crate::plugins::install_heard(&url, name, ear).map(|n| ("plugin", n));
        }
        let id = crate::plain_name(folder.rsplit_once('-').map_or(folder.as_str(), |_| url.rsplit('/').next().unwrap_or(&folder))).ok_or("it has no name")?;
        let (what, to) = [("add-on", "addon.json", own_dir()), ("widget", "widget.json", crate::settings::widgets::own_dir()), ("part", "part.json", made::own_dir()), ("theme", "colors.toml", crate::theme::folders()[0].clone())]
            .into_iter()
            .find(|(_, f, _)| work.join(f).is_file())
            .map(|(w, _, d)| (w, d.join(&id)))
            .ok_or("Den does not know what this is: it needs a hyprpm.toml, addon.json, widget.json, part.json or colors.toml")?;
        if to.exists() {
            return Err(format!("{} is already there", to.display()));
        }
        if what == "widget" {
            // copy() skips links. Both entry files must survive installation.
            for file in ["widget.json", "Widget.qml"] {
                if !work.join(file).symlink_metadata().is_ok_and(|m| m.is_file()) {
                    return Err(format!("widget needs a plain {file} file"));
                }
            }
            crate::settings::widgets::check_folder(&work)?.ensure_ready()?;
        }
        let part = if what == "part" { Some(made::check_folder(&work, &url)?) } else { None };
        copy(&work, &to, 0).map_err(|e| format!("{}: {e}", to.display()))?;
        if let Some(part) = part { made::mark(&part, &to)?; }
        Ok((what, id))
    });
    let _ = std::fs::remove_dir_all(&work);
    result
}

/// Plain files only: a link could lead anywhere.
fn copy(from: &Path, to: &Path, deep: u8) -> std::io::Result<()> {
    std::fs::create_dir_all(to)?;
    for e in std::fs::read_dir(from)?.flatten() {
        let kind = e.file_type()?;
        if kind.is_file() {
            std::fs::copy(e.path(), to.join(e.file_name()))?;
        } else if kind.is_dir() && e.file_name() != ".git" && deep < 8 {
            copy(&e.path(), &to.join(e.file_name()), deep + 1)?;
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    #[test]
    fn the_built_in_ones_are_sound() {
        let all: Vec<_> = super::list().into_iter().filter(|t| !t.own).collect();
        assert!(all.len() >= 4, "{}", all.len());
        for t in &all {
            assert_eq!(t.broken, None, "{}", t.name);
            for o in &t.options {
                assert!(o.kind.check(&o.default).is_ok(), "{}: {} does not take its own default", t.name, o.key);
            }
        }
    }
}
