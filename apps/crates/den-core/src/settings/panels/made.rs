//! Parts people build themselves, as data: a list of pieces that say what they
//! show. The shell draws them (`shell/panel/parts/Made.qml`); here is what holds
//! for them, and those kept under a name in `~/.config/furarchy/parts`.

use super::super::widgets::{self, Opt};
use super::{Catalog, Part, put};
use crate::settings::Kind;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use std::collections::HashSet;
use std::fs;
use std::path::{Path, PathBuf};

pub const MADE: &str = "made";
pub const WIDGET: &str = "widget";
/// Options of a widget, or those the maker of a part offers.
pub const OWN: &str = "own.";
const MOST: usize = 24;
const OFFERS: usize = 12;
const LARGEST: usize = 64 * 1024;

/// Something a text can name, as `{cpu}`.
#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Source {
    pub name: String,
    pub title: String,
}

/// One kept under a name.
#[derive(Clone, Default, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Made {
    #[serde(skip_deserializing)]
    pub name: String,
    pub title: String,
    pub help: String,
    pub symbol: String,
    pub pieces: Vec<Value>,
    /// Options of the part, with only what differs.
    pub set: Map<String, Value>,
    /// What it lets one set, for texts as `{own.city}` and commands as `$OWN_CITY`.
    pub options: Vec<Opt>,
    /// Where it came from, if from somebody else. Its commands wait then.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub from: String,
    #[serde(skip_deserializing, skip_serializing_if = "Option::is_none")]
    pub broken: Option<String>,
    /// The user's, and not one that comes with the shell.
    #[serde(skip_deserializing)]
    pub own: bool,
}

pub fn own_dir() -> PathBuf {
    crate::config_dir().join("furarchy/parts")
}

fn folders() -> [(PathBuf, bool); 2] {
    [(own_dir(), true), (crate::shell_dir().join("panel/made"), false)]
}

// ---- what texts may say ----

fn is_name(s: &str) -> bool {
    s.starts_with(|c: char| c.is_ascii_lowercase()) && s.chars().all(|c| c.is_ascii_alphanumeric() || "._-".contains(c))
}

/// The names in `Now {cpu} at {time:HH:mm}`. `{{` is a brace.
fn named(text: &str) -> Result<Vec<String>, String> {
    let mut out = vec![];
    let mut rest = text;
    while let Some(i) = rest.find(['{', '}']) {
        let (sign, after) = (&rest[i..=i], &rest[i + 1..]);
        if after.starts_with(sign) { rest = &after[1..]; continue }
        let end = after.find('}').filter(|_| sign == "{").ok_or_else(|| format!("a lone {sign} in \"{text}\"; write {sign}{sign} to show one"))?;
        let name = after[..end].split(':').next().unwrap_or_default();
        if !is_name(name) { return Err(format!("{{{}}} is no name", &after[..end])); }
        out.push(name.to_owned());
        rest = &after[end + 1..];
    }
    Ok(out)
}

/// The names in `cpu > 80 and not muted`. Each is a name alone, or compared
/// with a number, a word or "some words"; `and` binds more than `or`.
fn asked(text: &str) -> Result<Vec<String>, String> {
    let bad = |why: &str| format!("\"{text}\": {why}; it goes like: cpu > 80 and not muted");
    let mut words: Vec<String> = vec![];
    let mut rest = text.trim_start();
    while let Some(c) = rest.chars().next() {
        let n = match c {
            '"' | '\'' => rest[1..].find(c).ok_or_else(|| bad("a quote is not closed"))? + 2,
            '<' | '>' | '=' | '!' => 1 + usize::from(rest[1..].starts_with('=')),
            _ => rest.find(|c: char| c.is_whitespace() || "<>=!\"'".contains(c)).unwrap_or(rest.len()),
        };
        words.push(rest[..n].to_owned());
        rest = rest[n..].trim_start();
    }
    let sign = |w: &str| ["<", ">", "<=", ">=", "=", "==", "!="].contains(&w);
    let mut names = vec![];
    let mut it = words.into_iter().peekable();
    loop {
        if it.peek().is_some_and(|w| w == "not") { it.next(); }
        let name = it.next().ok_or_else(|| bad("something is missing at the end"))?;
        if !is_name(&name) || ["and", "or", "not"].contains(&name.as_str()) { return Err(bad(&format!("{name} is no name"))); }
        names.push(name);
        if it.peek().is_some_and(|w| sign(w)) {
            it.next();
            let to = it.next().ok_or_else(|| bad("there is nothing to compare with"))?;
            if sign(&to) || to == "!" || ["and", "or", "not"].contains(&to.as_str()) { return Err(bad(&format!("{to} is nothing to compare with"))); }
        }
        match it.next() {
            None => return Ok(names),
            Some(w) if w == "and" || w == "or" => {}
            Some(w) => return Err(bad(&format!("{w} does not belong there"))),
        }
    }
}

/// Whether all that a text names is there. `key` says how the text is read.
fn sound(c: &Catalog, own: &[Opt], key: &str, text: &str) -> Result<(), String> {
    if text.len() > 1000 { return Err("that is too long".into()); }
    let names = match key {
        _ if text.trim().is_empty() => return Ok(()),
        "words" | "file" => named(text)?,
        "value" => vec![text.trim().to_owned()],
        "if" | "alarm" => asked(text)?,
        _ => return Ok(()),
    };
    for n in names {
        let there = n == "out" || n.starts_with("out.") || c.sources.iter().any(|s| s.name == n) || n.strip_prefix(OWN).is_some_and(|k| own.iter().any(|o| o.key == k));
        if !there {
            let all: Vec<&str> = c.sources.iter().map(|s| s.name.as_str()).collect();
            return Err(format!("there is no '{n}'; there are: {}, and out for what the command prints", all.join(", ")));
        }
    }
    Ok(())
}

// ---- checking ----

/// The pieces with only what differs from the catalog.
fn pieces(c: &Catalog, own: &[Opt], v: &Value) -> Result<Value, String> {
    let all = v.as_array().ok_or("pieces must be a list")?;
    if all.len() > MOST { return Err(format!("a part can have {MOST} pieces, not {}", all.len())); }
    let one = |(i, v): (usize, &Value)| {
        let kind = v["kind"].as_str().unwrap_or_default();
        let say = |e: String| format!("piece {}{}: {e}", i + 1, if kind.is_empty() { String::new() } else { format!(" ({kind})") });
        let sort = c.pieces.iter().find(|s| s.name == kind).ok_or_else(|| say(format!("its kind must be one of: {}", c.pieces.iter().map(|s| s.name.as_str()).collect::<Vec<_>>().join(", "))))?;
        let can: Vec<&Opt> = sort.options.iter().chain(&c.piece).collect();
        let mut set = Map::new();
        set.insert("kind".into(), json!(kind));
        for (k, v) in v.as_object().into_iter().flatten().filter(|(k, _)| *k != "kind") {
            put(&mut set, &can, k, v).map_err(say)?;
            if let Some(text) = v.as_str() { sound(c, own, k, text).map_err(|e| say(format!("{k}: {e}")))?; }
        }
        Ok(Value::Object(set))
    };
    all.iter().enumerate().map(one).collect::<Result<Vec<_>, String>>().map(Value::Array)
}

/// What the maker offers to set.
fn offers(v: &Value) -> Result<Vec<Opt>, String> {
    let all: Vec<Opt> = serde_json::from_value(v.clone()).map_err(|e| format!("options: {e}"))?;
    if all.len() > OFFERS { return Err(format!("a part can offer {OFFERS} options, not {}", all.len())); }
    let mut keys = HashSet::new();
    for o in &all {
        let k = &o.key;
        if !is_name(k) || k.contains(['.', '-']) { return Err(format!("option '{k}': its key must be small letters and digits")); }
        if !keys.insert(k) { return Err(format!("option '{k}' is there twice")); }
        if o.title.trim().is_empty() { return Err(format!("option '{k}' needs a title")); }
        if matches!(o.kind, Kind::Places | Kind::Curve) { return Err(format!("option '{k}' must be a switch, number, choice, color or text")); }
        o.check(&o.default).map_err(|e| format!("option '{k}': its default {e}"))?;
    }
    Ok(all)
}

impl Part {
    /// What it offers by itself: the options of its widget, or of its maker.
    pub fn own(&self) -> Vec<Opt> {
        match self.kind.as_str() {
            WIDGET => self.set.get("widget").and_then(Value::as_str).and_then(widgets::named).map(|t| t.options).unwrap_or_default(),
            MADE => self.set.get("offers").and_then(|v| offers(v).ok()).unwrap_or_default(),
            _ => vec![],
        }
    }

    /// The keys that are not in the catalog. None: it is not one of them.
    pub(super) fn put_own(&mut self, c: &Catalog, key: &str, v: &Value) -> Option<Result<(), String>> {
        let kind = self.kind.as_str();
        if let Some(k) = key.strip_prefix(OWN).filter(|_| [WIDGET, MADE].contains(&kind)) {
            let all = self.own();
            let mut set = Map::new();
            return Some(put(&mut set, &all.iter().collect::<Vec<_>>(), k, v).map(|()| match set.remove(k) {
                Some(v) => { self.set.insert(key.into(), v); }
                None => { self.set.remove(key); }
            }));
        }
        let new = match (kind, key) {
            (WIDGET, "widget") => {
                let name = v.as_str().unwrap_or_default().trim();
                if name == self.set.get("widget").and_then(Value::as_str).unwrap_or_default() { return Some(Ok(())); }
                if !name.is_empty() && widgets::named(name).is_none() { return Some(Err(format!("there is no widget '{name}'; see: den widget types"))); }
                // The options were those of another widget.
                self.set.retain(|k, _| !k.starts_with(OWN));
                Ok(json!(name))
            }
            (MADE, "pieces") if v.is_null() => Ok(json!([])),
            (MADE, "pieces") => pieces(c, &self.own(), v),
            (MADE, "offers") if v.is_null() => Ok(json!([])),
            (MADE, "offers") => offers(v).map(|o| json!(o)),
            (MADE, "from" | "saved") => v.as_str().or(v.is_null().then_some("")).map(|s| json!(s.trim())).ok_or_else(|| format!("{key} must be text")),
            (MADE, "allowed") => v.as_bool().or(v.is_null().then_some(false)).map(|b| json!(b)).ok_or_else(|| "allowed must be true or false".into()),
            _ => return None,
        };
        Some(new.map(|v| if v == json!("") || v == json!([]) || v == json!(false) { self.set.remove(key); } else { self.set.insert(key.into(), v); }))
    }
}

/// All commands in the options of a part that was made.
pub fn commands(set: &Map<String, Value>) -> Vec<String> {
    let of = |v: Option<&Value>| v.and_then(Value::as_str).map(str::trim).filter(|s| !s.is_empty()).map(str::to_owned);
    let pieces = set.get("pieces").and_then(Value::as_array).into_iter().flatten().filter_map(|p| of(p.get("run")));
    ["reads", "click", "right", "up", "down"].iter().filter_map(|k| of(set.get(*k))).chain(pieces).collect()
}

/// What a recipe may set: not what every part can do with a click, as that
/// would run without being asked about.
fn may(c: &Catalog, key: &str) -> bool {
    key.starts_with(OWN) || ["frame", "tone", "strength", "before", "after"].contains(&key) || c.sort(MADE).is_ok_and(|s| s.options.iter().any(|o| o.key == key))
}

impl Made {
    /// As a part has it.
    pub fn placed(&self) -> Map<String, Value> {
        let mut set = self.set.clone();
        set.insert("pieces".into(), json!(self.pieces));
        if !self.options.is_empty() { set.insert("offers".into(), json!(self.options)); }
        if !self.name.is_empty() { set.insert("saved".into(), json!(self.name)); }
        if !self.from.is_empty() { set.insert("from".into(), json!(self.from)); }
        set
    }

    pub fn commands(&self) -> Vec<String> {
        commands(&self.placed())
    }

    /// Everything in it is known and in bounds. Answers it without what is usual.
    pub fn checked(self, c: &Catalog) -> Result<Self, String> {
        if self.title.trim().is_empty() || self.title.len() > 60 { return Err("it needs a title of up to 60 letters".into()); }
        if self.pieces.is_empty() { return Err("it has no pieces".into()); }
        let mut part = Part { kind: MADE.into(), ..Part::default() };
        part.put(c, "offers", &json!(self.options))?;
        part.put(c, "pieces", &json!(self.pieces))?;
        for (k, v) in &self.set {
            if !may(c, k) { return Err(format!("it can't set '{k}'")); }
            part.put(c, k, v)?;
        }
        for p in &self.pieces {
            if let Some(f) = p["file"].as_str().filter(|f| f.contains("..")) { return Err(format!("the picture {f} must not lead elsewhere")); }
        }
        let pieces = part.set.remove("pieces").and_then(|v| v.as_array().cloned()).unwrap_or_default();
        part.set.remove("offers");
        Ok(Self { pieces, set: part.set, ..self })
    }

    pub fn parse(c: &Catalog, text: &[u8]) -> Result<Self, String> {
        if text.len() > LARGEST { return Err("it is larger than 64 kB".into()); }
        serde_json::from_slice::<Self>(text).map_err(|e| e.to_string())?.checked(c)
    }

    /// What a part shows and does, to be kept or given away.
    pub fn of(c: &Catalog, part: &Part, title: &str) -> Result<Self, String> {
        if part.kind != MADE { return Err(format!("{} is no part you made; only those can be kept", part.id)); }
        let get = |k: &str| part.set.get(k).cloned().unwrap_or_default();
        let old = get("saved").as_str().and_then(find);
        let waits = get("allowed") != true && !commands(&part.set).is_empty();
        Self {
            title: title.trim().into(),
            help: old.as_ref().map(|o| o.help.clone()).unwrap_or_default(),
            symbol: get("pieces").as_array().and_then(|p| p.iter().find_map(|p| p["symbol"].as_str().map(str::to_owned))).or(old.map(|o| o.symbol)).unwrap_or_default(),
            pieces: get("pieces").as_array().cloned().unwrap_or_default(),
            set: part.set.iter().filter(|(k, _)| may(c, k)).map(|(k, v)| (k.clone(), v.clone())).collect(),
            options: part.own(),
            // Keeping it under a new name is not a way around being asked.
            from: get("from").as_str().filter(|_| waits).unwrap_or_default().into(),
            ..Self::default()
        }.checked(c)
    }

    /// Pictures in its folder.
    fn pictures(&self) -> Vec<&str> {
        self.pieces.iter().filter_map(|p| p["file"].as_str()).filter(|f| !f.is_empty() && !f.starts_with(['/', '~', '{'])).collect()
    }

    /// Nothing in it that only this computer has.
    pub fn portable(&self) -> Result<(), String> {
        match self.pieces.iter().enumerate().find_map(|(i, p)| p["file"].as_str().filter(|f| f.starts_with(['/', '~'])).map(|f| (i, f))) {
            Some((i, f)) => Err(format!("piece {} shows {f}, which others don't have", i + 1)),
            None => Ok(()),
        }
    }

    fn write(&self, dir: &Path) -> Result<(), String> {
        let mut v = json!(self);
        for k in ["name", "own"] { v.as_object_mut().expect("a struct").remove(k); }
        crate::desktop::write(&dir.join("part.json"), &serde_json::to_vec_pretty(&v).map_err(|e| e.to_string())?).map_err(|e| format!("{}: {e}", dir.display()))
    }
}

fn read(c: &Catalog, dir: &Path, own: bool) -> Option<Made> {
    let name = dir.file_name()?.to_str()?.to_owned();
    let file = dir.join("part.json");
    if !file.is_file() { return None; }
    let made = fs::read(&file).map_err(|e| e.to_string()).and_then(|t| Made::parse(c, &t));
    let made = made.unwrap_or_else(|e| Made { title: name.clone(), broken: Some(e), ..Made::default() });
    Some(Made { name, own, ..made })
}

/// The user's own first, then those that come with the shell.
pub fn list(c: &Catalog) -> Vec<Made> {
    let mut all: Vec<Made> = vec![];
    for (dir, own) in folders() {
        let mut here: Vec<Made> = fs::read_dir(dir).into_iter().flatten().flatten().filter_map(|e| read(c, &e.path(), own)).collect();
        here.retain(|m| !all.iter().any(|o| o.name == m.name));
        here.sort_by(|a, b| a.title.cmp(&b.title));
        all.extend(here);
    }
    all
}

pub fn find(name: &str) -> Option<Made> {
    let c = Catalog::read().ok()?;
    if crate::plain_name(name).as_deref() != Some(name) { return None; }
    folders().iter().find_map(|(dir, own)| read(&c, &dir.join(name), *own))
}

pub fn need(name: &str) -> Result<Made, String> {
    let m = find(name).ok_or_else(|| format!("there is no part '{name}' of your own; see: den panel own"))?;
    m.broken.clone().map_or(Ok(m), |e| Err(format!("{name}: {e}")))
}

/// Keeps it under its title. Answers its name.
pub fn save(made: &Made, pictures: Option<&str>) -> Result<String, String> {
    let name = crate::plain_name(&made.title).ok_or("give it a name with letters or numbers")?;
    let dir = own_dir().join(&name);
    if dir.exists() { return Err(format!("there is already a part '{name}'; take another name, or: den panel forget {name}")); }
    if let Some(from) = pictures.filter(|n| crate::plain_name(n).as_deref() == Some(n)).and_then(|n| folders().into_iter().map(|(d, _)| d.join(n)).find(|d| d.is_dir())) {
        for file in made.pictures() {
            let (a, b) = (from.join(file), dir.join(file));
            let plain = a.symlink_metadata().is_ok_and(|m| m.is_file());
            let done = plain.then(|| fs::create_dir_all(b.parent().unwrap_or(&dir)).and_then(|()| fs::copy(&a, &b)));
            if let Some(Err(e)) = done { return Err(format!("{}: {e}", a.display())); }
        }
    }
    made.write(&dir)?;
    Ok(name)
}

/// Checks a project somebody else made before anything of it is copied.
pub fn check_folder(folder: &Path, from: &str) -> Result<Made, String> {
    let file = folder.join("part.json");
    if !file.symlink_metadata().is_ok_and(|m| m.is_file()) { return Err("a part needs a plain part.json file".into()); }
    let made = Made::parse(&Catalog::read()?, &fs::read(&file).map_err(|e| e.to_string())?).map_err(|e| format!("part.json: {e}"))?;
    made.portable()?;
    for p in made.pictures().into_iter().filter(|p| !p.contains('{')) {
        if !folder.join(p).symlink_metadata().is_ok_and(|m| m.is_file()) { return Err(format!("the picture {p} is not there")); }
    }
    Ok(Made { from: from.into(), ..made })
}

/// Marks what was copied as somebody else's, whatever its file said.
pub fn mark(made: &Made, folder: &Path) -> Result<(), String> {
    made.write(folder)
}

/// Only the user's. Parts that were made from it stay as they are.
pub fn forget(name: &str) -> Result<(), String> {
    let m = find(name).filter(|m| m.own).ok_or_else(|| format!("there is no part '{name}' of your own; see: den panel own"))?;
    fs::remove_dir_all(own_dir().join(m.name)).map_err(|e| format!("{name}: {e}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn part(kind: &str) -> Part {
        Part { id: "x".into(), kind: kind.into(), ..Part::default() }
    }

    /// The shell's parser is held to the same ones: `tests/made.js`.
    #[test]
    fn texts_and_conditions() {
        let c = Catalog::read().unwrap();
        let own = offers(&json!([{ "key": "city", "title": "City", "kind": "text", "default": "Oslo" }])).unwrap();
        let cases: Vec<Value> = serde_json::from_str(include_str!("../../../../../../tests/made.json")).unwrap();
        assert!(cases.len() > 40);
        for case in cases {
            let (key, text) = (case["key"].as_str().unwrap(), case["text"].as_str().unwrap());
            assert_eq!(sound(&c, &own, key, text).is_ok(), case["bad"] != true, "{key}: {text}: {:?}", sound(&c, &own, key, text));
        }
    }

    #[test]
    fn pieces_are_checked() {
        let c = Catalog::read().unwrap();
        for s in &c.pieces {
            for o in s.options.iter().chain(&c.piece) {
                assert_eq!(o.check(&o.default).as_ref(), Ok(&o.default), "{}: {}", s.name, o.key);
                if let Some(t) = o.default.as_str() { assert_eq!(sound(&c, &[], &o.key, t), Ok(()), "{}: {}", s.name, o.key); }
            }
        }
        let mut p = part(MADE);
        p.put(&c, "pieces", &json!([{ "kind": "icon", "symbol": "bolt" }, { "kind": "text", "words": "{memory}", "if": "cpu > 50", "bold": false }])).unwrap();
        assert_eq!(p.set["pieces"][1], json!({ "kind": "text", "words": "{memory}", "if": "cpu > 50" }), "the default is not written");
        let mut bad = |v: Value| p.put(&c, "pieces", &v).unwrap_err();
        assert!(bad(json!([{ "kind": "icon" }, { "kind": "window" }])).starts_with("piece 2 (window): its kind must be one of: icon"));
        assert!(bad(json!([{ "kind": "text", "colour": "red" }])).contains("'colour' can't be set"));
        assert!(bad(json!([{ "kind": "text", "words": "{cpux}" }])).contains("there is no 'cpux'"));
        assert!(bad(json!([{ "kind": "text", "size": 9000 }])).starts_with("piece 1 (text): Size: must be from"));
        assert!(bad(json!(vec![json!({ "kind": "icon" }); 25])).contains("24 pieces"));
        assert!(bad(json!({ "kind": "icon" })).contains("a list") && bad(json!(["icon"])).starts_with("piece 1: its kind"));
        assert_eq!(p.set["pieces"].as_array().unwrap().len(), 2, "what was there stays");
        p.put(&c, "pieces", &Value::Null).unwrap();
        assert!(p.set.is_empty());
        assert!(part("clock").put(&c, "pieces", &json!([])).is_err());
    }

    #[test]
    fn a_widget_brings_its_options() {
        let c = Catalog::read().unwrap();
        let mut p = part(WIDGET);
        assert!(p.put(&c, "own.monday", &json!(true)).is_err() && p.put(&c, "widget", &json!("nope")).is_err() && p.put(&c, "widget", &json!("../core")).is_err());
        p.put(&c, "widget", &json!("calendar")).unwrap();
        let o = p.own().into_iter().find(|o| o.key == "monday").unwrap();
        let other = json!(o.default != true);
        p.put(&c, "own.monday", &other).unwrap();
        assert_eq!(p.set["own.monday"], other);
        assert!(p.put(&c, "own.monday", &json!("x")).is_err() && p.put(&c, "own.nope", &json!(1)).is_err());
        p.put(&c, "widget", &json!("calendar")).unwrap();
        assert!(p.set.contains_key("own.monday"), "the same one again");
        p.put(&c, "widget", &json!("clock")).unwrap();
        assert_eq!(p.set.keys().collect::<Vec<_>>(), ["widget"]);
    }

    #[test]
    fn what_comes_with_the_shell_is_sound() {
        let c = Catalog::read().unwrap();
        let all: Vec<Made> = fs::read_dir(crate::shell_dir().join("panel/made")).unwrap().flatten().filter_map(|e| read(&c, &e.path(), false)).collect();
        assert!(all.len() >= 6);
        for m in &all {
            assert_eq!(m.broken, None, "{}", m.name);
            assert!(!m.help.is_empty() && !m.symbol.is_empty() && m.from.is_empty(), "{}", m.name);
            assert_eq!(m.portable(), Ok(()));
        }
    }

    #[test]
    fn from_somebody_else() {
        let c = Catalog::read().unwrap();
        let dir = std::env::temp_dir().join(format!("den-made-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let file = dir.join("part.json");
        let mut text = json!({ "title": "Load", "from": "", "pieces": [{ "kind": "text", "words": "{out} {own.unit}" }, { "kind": "button", "run": "notify-send hi" }],
            "set": { "reads": "uptime", "own.unit": "min" }, "options": [{ "key": "unit", "title": "Unit", "kind": "text", "default": "s" }] });
        let mut attempt = |f: &dyn Fn(&mut Value)| { f(&mut text); fs::write(&file, text.to_string()).unwrap(); check_folder(&dir, "https://example.org/a/b") };
        let m = attempt(&|_| {}).unwrap();
        assert_eq!((m.from.as_str(), m.commands()), ("https://example.org/a/b", vec!["uptime".to_owned(), "notify-send hi".into()]));
        let set = m.placed();
        assert!(set["from"] == "https://example.org/a/b" && !set.contains_key("allowed"));
        // Kept again before it was allowed, it is still somebody else's.
        let mut p = Part { set, ..part(MADE) };
        assert_eq!(Made::of(&c, &p, "Mine").unwrap().from, "https://example.org/a/b");
        p.put(&c, "allowed", &json!(true)).unwrap();
        assert_eq!(Made::of(&c, &p, "Mine").unwrap().from, "");
        // It can neither allow itself, nor hide a command where nobody asks.
        for (k, v) in [("allowed", json!(true)), ("from", json!("")), ("onClick", json!("command")), ("command", json!("rm"))] {
            assert!(attempt(&|t| t["set"] = json!({ k: v })).unwrap_err().contains(k));
        }
        attempt(&|t| t["set"] = json!({})).unwrap();
        assert!(attempt(&|t| t["pieces"][0] = json!({ "kind": "picture", "file": "/etc/passwd" })).is_err());
        assert!(attempt(&|t| t["pieces"][0] = json!({ "kind": "picture", "file": "../x.png" })).is_err());
        assert!(attempt(&|t| t["pieces"][0] = json!({ "kind": "picture", "file": "x.png" })).unwrap_err().contains("not there"));
        std::os::unix::fs::symlink("/etc/passwd", dir.join("x.png")).unwrap();
        assert!(attempt(&|_| {}).is_err(), "a link could lead anywhere");
        assert!(Made::parse(&c, &vec![b' '; LARGEST + 1]).is_err() && Made::parse(&c, b"[]").is_err() && Made::parse(&c, b"{}").is_err());
        fs::remove_dir_all(dir).unwrap();
    }
}
