//! Every setting of the desktop behind one door: read, change, reset, search,
//! undo and redo. Den's window, the `den` command and agents all use this.

mod merge;
pub mod catalog;
pub mod desk;
mod layout;
pub mod panels;
pub mod widgets;

use crate::desktop::{self, Look};
use crate::{hypr, packs, style, theme};
pub use catalog::{Kind, PAGES, Setting, catalog};
use desk::{Anim, Bind, Desk, Rule};
use panels::Layout;
use widgets::Widget;
use crate::agents::Policy;
use crate::events::Reaction;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use std::collections::HashMap;
use std::path::PathBuf;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

/// One thing that was done, with the way back. Ids are those of settings, or
/// `look`, `animations`, `binds`, `rules`, `plugins`, `widgets`, `panels`,
/// `agents` and `reactions` for whole parts, and `style` for the place on the
/// scale with what goes with it.
#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Change {
    pub id: String,
    pub name: String,
    /// `null` is "not set": the default applies.
    pub before: Value,
    pub after: Value,
    pub at: u64,
}

impl Change {
    /// Whether taking one back would touch what the other set.
    pub fn touches(&self, other: &Self) -> bool {
        let what = |c: &Self| if of_the_style(&c.id) { "style".to_owned() } else { c.id.clone() };
        what(self) == what(other) || self.id == "several" || other.id == "several"
    }
}

/// How things were when they were last the same as on the disk; each part
/// only from its first change on.
#[derive(Default)]
struct Base {
    shell: Option<Value>,
    desktop: Option<Map<String, Value>>,
    desk: Option<Value>,
    policy: Option<Value>,
    reactions: Option<Vec<Reaction>>,
    history: Option<History>,
}

#[derive(Clone, Default, Serialize, Deserialize)]
#[serde(default)]
struct History {
    done: Vec<Change>,
    undone: Vec<Change>,
}

/// The place on the scale, on or off, and the reveal: one step together.
fn of_the_style(id: &str) -> bool {
    id.strip_prefix("desktop:").is_some_and(style::goes_together)
}

/// Whether two values say the same. The shell writes 1.0 as 1.
fn same(a: &Value, b: &Value) -> bool {
    a == b || a.as_f64().is_some() && a.as_f64() == b.as_f64()
}

const KEPT: usize = 200;
/// Changes to the same thing within this time are one step to undo.
const TOGETHER: Duration = Duration::from_millis(1200);

pub struct Store {
    config: PathBuf,
    state: PathBuf,
    /// Tell Hyprland. Off in tests.
    live: bool,
    /// Recolour other programs beside us, for windows that must not wait.
    pub aside: bool,
    pub all: Vec<Setting>,
    /// What Hyprland says: value now, and what it would be without anyone.
    hypr: HashMap<String, (Value, Value)>,
    desk: Desk,
    shell: Value,
    desktop: Map<String, Value>,
    widgets: Vec<Widget>,
    widget_lock: Option<std::fs::File>,
    panels: Layout,
    panel_lock: Option<std::fs::File>,
    policy: Policy,
    reactions: Vec<Reaction>,
    /// An agent that is at work; its changes carry its name.
    pub by: String,
    history: History,
    last: Option<(String, Instant)>,
    /// When our files last changed by our own hand.
    seen: Vec<Option<SystemTime>>,
    unsaved: [bool; 8],
    base: Base,
    reload: bool,
    /// Colour the programs again once this is saved.
    redress: bool,
    /// The same for the hologram in kitty alone, which takes longer.
    kitty: bool,
}

const DESK: usize = 0;
const SHELL: usize = 1;
const DESKTOP: usize = 2;
const HISTORY: usize = 3;
const WIDGETS: usize = 4;
const AGENTS: usize = 5;
const REACTIONS: usize = 6;
const PANELS: usize = 7;

fn dig<'a>(v: &'a Value, path: &str) -> Option<&'a Value> {
    path.split('.').try_fold(v, |v, k| v.get(k))
}

fn plant(v: &mut Value, path: &str, new: Value) {
    let (last, way) = path.split('.').collect::<Vec<_>>().split_last().map(|(l, w)| ((*l).to_owned(), w.iter().map(|s| (*s).to_owned()).collect::<Vec<_>>())).unwrap_or_default();
    let mut at = v;
    for k in way {
        if !at.is_object() {
            *at = json!({});
        }
        at = at.as_object_mut().expect("just made").entry(k).or_insert_with(|| json!({}));
    }
    if !at.is_object() {
        *at = json!({});
    }
    let o = at.as_object_mut().expect("just made");
    if new.is_null() {
        o.remove(&last);
    } else {
        o.insert(last, new);
    }
}

/// The shell's own defaults, for settings nobody changed.
fn shell_default(id: &str) -> Value {
    match id {
        "desktop:clock24" | "desktop:motion" | "desktop:ambient" | "desktop:parallax" => json!(true),
        "desktop:ambientBehindWindows" | "desktop:launcherGrid" => json!(false),
        "desktop:colorsFromWallpaper" | "desktop:dressGtk" | "desktop:dressKde" | "desktop:dressDiscord" | "desktop:dressFetch" => json!(false),
        "desktop:rotate" | "desktop:idleLock" | "desktop:idleScreen" | "desktop:idleSleep" => json!(0),
        "desktop:lockSleep" | "desktop:lockColors" | "desktop:dailyBackup" | "desktop:gameMode" | "desktop:lights" => json!(false),
        "desktop:gameApps" | "desktop:gameIgnore" | "desktop:gameMonitor" => json!(""),
        "desktop:gameProfile" => json!("system"),
        "desktop:gameBattery" => json!("same"),
        "desktop:gameEffects" => json!(true),
        "desktop:gameWindowed" | "desktop:gameHide" | "desktop:gameScope" | "desktop:gameFeral" | "desktop:gamePrime" => json!(false),
        "desktop:gameHud" | "desktop:gameCap" => json!("off"),
        "desktop:gameFps" => json!(60),
        "desktop:gameThermal" => json!(false),
        "desktop:gameCurve" => crate::tuner::to_json(crate::gaming::thermal::DEFAULT),
        "desktop:wallpaperFolder" => json!("~/Pictures/Wallpapers"),
        "desktop:addons" => json!({}),
        "desktop:ambientFps" => json!(24),
        "desktop:hologram" | "desktop:holoDots" | "desktop:motionGames" | "desktop:startupParts" => json!(true),
        "desktop:holoGlow" | "desktop:holoLine" | "desktop:motionSpeed" | "desktop:readingsEvery" | "desktop:voiceSpeed" => json!(1.0),
        "desktop:motionFps" => json!(30),
        "desktop:fpsLimit" | "desktop:panelFps" => json!(240),
        "desktop:barsFps" => json!(24),
        "desktop:appFps" => json!(60),
        "hypr:plugin:vortex:fps" => json!(0),
        "desktop:tuner" => json!(true),
        "desktop:tunerWatch" => json!("cpu"),
        "desktop:tunerRise" => json!(2.0),
        "desktop:tunerFall" => json!(6.0),
        "desktop:tunerDetail" => json!(50),
        "desktop:tunerFloor" | "desktop:tunerBand" => json!(5),
        "desktop:tunerSteps" => json!(false),
        "desktop:tunerStill" => json!(0),
        "desktop:tunerEvery" => json!(1.0),
        s if s.starts_with("desktop:tunerCurve") => crate::tuner::to_json(crate::tuner::BALANCED),
        s if s.starts_with("desktop:tuner") => json!("shared"),
        "desktop:motionBehind" => json!("still"),
        "desktop:motionBattery" => json!("slow"),
        "desktop:startup" => json!("full"),
        "desktop:voice" => json!("auto"),
        "desktop:voiceWords" => json!("Good {part}. It is {time}. {weather}. {battery}."),
        "desktop:voiceName" => json!(""),
        "desktop:soundSet" => json!("drone"),
        "desktop:ambience" | "desktop:soundsHover" | "desktop:termDark" => json!(false),
        "desktop:ambienceSet" => json!(""),
        "desktop:ambienceVolume" => json!(0.5),
        "desktop:ambienceOthers" => json!("softer"),
        "desktop:ambienceLive" => json!(false),
        "desktop:ambienceLow" => json!(1.0),
        "desktop:ambienceMid" | "desktop:ambienceHigh" => json!(0.8),
        "desktop:ambienceGames" | "desktop:dressTerminals" => json!(true),
        "desktop:termHarmony" | "desktop:termBoost" => json!(0.0),
        "desktop:termHarmonyMost" => json!(100.0),
        "desktop:holoReveal" => json!("auto"),
        "desktop:holoStyle" => json!(-1),
        s if s.starts_with("desktop:style") => json!(-1),
        "desktop:holoDuration" => json!(520),
        "desktop:holoFrame" => json!("fine"),
        "desktop:soundVolume" => json!(0.5),
        s if s.starts_with("desktop:soundVolume") => json!(1.0),
        s if s.starts_with("desktop:sounds") => json!(true),
        "desktop:terminal" => json!("kitty"),
        s if s.starts_with("desktop:kitty") => crate::kitty::default(s),
        s if s.starts_with("desktop:paw") => crate::paw::default(s),
        "desktop:fyzenTheme" => json!("desktop"),
        "desktop:fyzenMotion" => json!("full"),
        "desktop:fyzenSpeed" | "desktop:fyzenScrollSpeed" => json!(1.0),
        "desktop:fyzenFileStyle" | "desktop:fyzenFolderStyle" => json!("holo"),
        "desktop:fyzenThumbnails" => json!("color"),
        "desktop:fyzenView" => json!("last"),
        "desktop:fyzenTerminalFont" => json!(13),
        "desktop:fyzenPlaces" | "desktop:fyzenDetails" => json!(true),
        "shell:island.enable" => json!(false),
        "shell:island.screens" => json!("all"),
        "shell:island.noteWidth" => json!(440),
        "shell:island.tuckAfter" => json!(6),
        "shell:overlay.compact" | "shell:tray.filterPassive" => json!(true),
        s if s.starts_with("shell:island.") => json!(true),
        _ => Value::Null,
    }
}

impl Store {
    pub fn open() -> Self {
        Self::at(crate::config_dir(), crate::state_dir(), true)
    }

    fn at(config: PathBuf, state: PathBuf, live: bool) -> Self {
        let mut s = Self {
            config, state, live, aside: false, all: catalog(), hypr: HashMap::new(), desk: Desk::default(), shell: json!({}), desktop: Map::new(),
            history: History::default(), last: None, seen: vec![], widgets: vec![], widget_lock: None, panels: Layout::default(), panel_lock: None, policy: Policy::default(), reactions: vec![], by: String::new(), unsaved: [false; 8], base: Base::default(), reload: false, redress: false, kitty: false,
        };
        s.read_again();
        s.add_the_rest();
        s
    }

    fn desk_file(&self) -> PathBuf {
        self.config.join("furarchy/hyprland.json")
    }

    fn shell_file(&self) -> PathBuf {
        self.config.join("furarchy/shell/config.json")
    }

    fn desktop_file(&self) -> PathBuf {
        self.config.join("furarchy/hypr-shell.json")
    }

    fn widgets_file(&self) -> PathBuf {
        self.config.join("furarchy/widgets.json")
    }

    fn panels_file(&self) -> PathBuf {
        self.config.join("furarchy/panels.json")
    }

    fn agents_file(&self) -> PathBuf {
        self.config.join("furarchy/agents.json")
    }

    fn reactions_file(&self) -> PathBuf {
        self.config.join("furarchy/reactions.json")
    }

    fn history_file(&self) -> PathBuf {
        self.state.join("den-history.json")
    }

    /// The Lua file Hyprland reads.
    pub fn lua_file(&self) -> PathBuf {
        self.config.join("hypr/den.lua")
    }

    fn stamps(&self) -> Vec<Option<SystemTime>> {
        let time = |p: PathBuf| p.metadata().and_then(|m| m.modified()).ok();
        vec![time(self.desk_file()), time(self.shell_file()), time(self.desktop_file()), time(self.history_file()), time(self.widgets_file()), time(self.agents_file()), time(self.reactions_file()), time(self.panels_file())]
    }

    /// Whether another program changed something since we last looked.
    pub fn is_stale(&self) -> bool {
        self.is_saved() && self.stamps() != self.seen
    }

    /// Follow a theme that the shell itself put on.
    pub fn redress(&mut self) -> Result<(), String> {
        let folders = [self.config.join("furarchy/themes"), theme::folders()[1].clone()];
        let pack = packs::resolve(&folders, &self.theme()).ok_or("the theme is gone")?;
        self.unsaved[DESK] = true;
        self.flush();
        if self.live {
            self.theme_colors(&pack);
            if self.aside {
                std::thread::spawn(move || packs::dress_programs(&pack));
            } else {
                packs::dress_programs(&pack);
            }
        }
        Ok(())
    }

    /// Take in what other programs changed. Saves our own changes first.
    pub fn read_again(&mut self) {
        self.flush();
        // Before reading: what changes meanwhile is then seen as new.
        let seen = self.stamps();
        let read = |p: PathBuf| std::fs::read(p).ok();
        if let Some(d) = read(self.desk_file()).and_then(|t| serde_json::from_slice(&t).ok()) {
            self.desk = d;
        }
        if let Some(v) = read(self.shell_file()).and_then(|t| serde_json::from_slice(&t).ok()) {
            self.shell = v;
        }
        self.desktop = desktop::read(&self.desktop_file()).unwrap_or_default();
        if let Ok(w) = Self::read_layout(&self.widgets_file()) {
            self.widgets = w;
        }
        if let Ok(p) = Self::read_panels(&self.panels_file()) {
            self.panels = p;
        }
        // A missing file is no wishes, but a broken one must not mean "do it".
        if let Some(text) = read(self.agents_file()) {
            self.policy = serde_json::from_slice(&text).unwrap_or_else(|e| {
                eprintln!("den: agents.json: {e}; asking for everything");
                Policy { mode: crate::agents::Mode::Ask, ..Default::default() }
            });
        }
        if let Some(r) = read(self.reactions_file()).and_then(|t| serde_json::from_slice(&t).ok()) {
            self.reactions = r;
        }
        if let Some(h) = read(self.history_file()).and_then(|t| serde_json::from_slice(&t).ok()) {
            self.history = h;
        }
        (self.seen, self.base) = (seen, Base::default());
        self.ask_hyprland();
    }

    /// Before a change: how it was.
    fn remember(&mut self) {
        let b = &mut self.base;
        b.shell.get_or_insert_with(|| self.shell.clone());
        b.desktop.get_or_insert_with(|| self.desktop.clone());
        b.desk.get_or_insert_with(|| serde_json::to_value(&self.desk).unwrap_or_default());
        b.policy.get_or_insert_with(|| serde_json::to_value(&self.policy).unwrap_or_default());
        b.reactions.get_or_insert_with(|| self.reactions.clone());
        b.history.get_or_insert_with(|| self.history.clone());
    }

    /// Take in what another program saved since, below our own changes.
    fn join(&mut self, was: &[bool; 8]) {
        fn read<T: serde::de::DeserializeOwned>(p: PathBuf) -> Option<T> {
            serde_json::from_slice(&std::fs::read(p).ok()?).ok()
        }
        fn mix<T: Serialize + serde::de::DeserializeOwned>(base: &Value, mine: &mut T, theirs: Value) {
            if let Some(both) = serde_json::to_value(&*mine).ok().and_then(|m| serde_json::from_value(merge::values(base, &m, theirs)).ok()) {
                *mine = both;
            }
        }
        let now = self.stamps();
        // In the order of `stamps`.
        let other = |i: usize| self.seen.get(i).is_some_and(|s| *s != now[i]);
        let changed = [other(0), other(1), other(2), other(3), other(5), other(6)];
        let base = std::mem::take(&mut self.base);
        if was[DESK] && changed[0] && let (Some(b), Some(t)) = (&base.desk, read(self.desk_file())) {
            mix(b, &mut self.desk, t);
        }
        if was[SHELL] && changed[1] && let (Some(b), Some(t)) = (&base.shell, read(self.shell_file())) {
            self.shell = merge::values(b, &self.shell, t);
        }
        if was[DESKTOP] && changed[2] && let (Some(b), Ok(mut t)) = (&base.desktop, desktop::read(&self.desktop_file())) {
            merge::objects(b, &self.desktop, &mut t);
            self.desktop = t;
        }
        if was[HISTORY] && changed[3] && let (Some(b), Some(t)) = (&base.history, read(self.history_file())) {
            self.history = merge::history(b, &self.history, t);
        }
        if was[AGENTS] && changed[4] && let (Some(b), Some(t)) = (&base.policy, read(self.agents_file())) {
            mix(b, &mut self.policy, t);
        }
        if was[REACTIONS] && changed[5] && let (Some(b), Some(t)) = (&base.reactions, read(self.reactions_file())) {
            self.reactions = merge::reactions(b, &self.reactions, t);
        }
        // What is not saved now still needs it.
        self.base.history = base.history.filter(|_| !was[HISTORY]);
    }

    fn ask_hyprland(&mut self) {
        let Some(Value::Array(all)) = self.live.then(|| hypr::json("descriptions").ok()).flatten() else { return };
        self.hypr = all
            .iter()
            .filter_map(|o| {
                // Named numbers go by their names, which is what it takes back.
                let named = |v: &Value| {
                    let map = o["map"].as_array()?;
                    let hit = map.iter().find_map(|m| m.as_object()?.iter().find(|(_, n)| *n == v).map(|(k, _)| k.clone()))?;
                    Some(Value::from(hit))
                };
                let name = o["name"].as_str()?;
                let say = |v: &Value| if name == "decoration:blur:variant" { named(v).unwrap_or_else(|| "kawase".into()) } else { hypr::plain(v) };
                Some((name.to_owned(), (say(&o["current"]), say(&o["default"]))))
            })
            .collect();
        self.learn_plugins();
    }

    /// What plugins let you set, as far as Den could read it.
    pub fn learn_plugins(&mut self) {
        for o in self.live.then(crate::plugins::all_options).into_iter().flatten().flat_map(|p| p.1) {
            let id = format!("hypr:{}", o.key);
            self.hypr.insert(o.key, (o.default.clone(), o.default));
            if !self.all.iter().any(|s| s.id == id) {
                self.all.push(Setting { id, page: "plugins", section: "", title: o.title, help: String::new(), kind: o.kind, deep: false, words: "plugin" });
            }
        }
    }

    /// One of the shell's own notes, or `null`.
    pub fn desktop_value(&self, key: &str) -> Value {
        self.desktop.get(key).cloned().unwrap_or_default()
    }

    /// Options without a place of their own still can be searched and changed.
    fn add_the_rest(&mut self) {
        let Some(Value::Array(all)) = self.live.then(|| hypr::json("descriptions").ok()).flatten() else { return };
        for o in &all {
            let (Some(name), Some(about)) = (o["name"].as_str(), o["description"].as_str()) else { continue };
            let id = format!("hypr:{name}");
            // Two that can only do harm.
            if self.all.iter().any(|s| s.id == id) || name.starts_with("debug:manual_crash") || name == "xwayland:enabled" {
                continue;
            }
            let default = hypr::plain(&o["default"]);
            let kind = match (&default, o["map"].as_array()) {
                (_, Some(map)) => Kind::Choice {
                    of: map.iter().filter_map(|m| m.as_object()?.iter().next().map(|(k, v)| (v.clone(), k.replace('_', " ")))).collect(),
                },
                (Value::Bool(_), _) => Kind::Switch,
                (Value::Number(n), _) => {
                    let (min, max) = (o["min"].as_f64().unwrap_or(0.0), o["max"].as_f64().filter(|m| *m < 1e6).unwrap_or(1000.0));
                    let whole = n.as_f64().is_some_and(|d| d.fract() == 0.0) && min.fract() == 0.0 && max - min > 2.0;
                    Kind::Number { min, max, step: if whole { 1.0 } else { 0.01 }, unit: String::new() }
                }
                (Value::String(s), _) if theme::is_color(s) || (s == "-1" && name.contains("color")) => Kind::Color,
                (Value::String(_), _) => Kind::Text { hint: String::new() },
                _ => continue,
            };
            let title = name.rsplit(':').next().unwrap_or(name).replace(['_', '.', '-'], " ");
            self.all.push(Setting { id, page: "everything", section: "", title, help: about.to_owned(), kind, deep: false, words: "" });
        }
    }

    pub fn setting(&self, id: &str) -> Option<&Setting> {
        self.all.iter().find(|s| s.id == id)
    }

    /// Why there is no such setting, and where it went.
    pub fn missing(&self, id: &str) -> String {
        if id.starts_with("shell:bar.") || id.starts_with("shell:dock.") || id == "shell:island.replaceBarMiddle" {
            return format!("'{id}' is set for each panel now: with den panel, or the tools list_panels and change_panel");
        }
        format!("there is no setting '{id}'")
    }

    /// What was chosen, or `null`.
    fn chosen(&self, id: &str) -> Value {
        let kept = match id {
            "look" => serde_json::to_value(self.look()).ok(),
            "animations" => serde_json::to_value(&self.desk.animations).ok(),
            "binds" => serde_json::to_value(&self.desk.binds).ok(),
            "rules" => serde_json::to_value(&self.desk.rules).ok(),
            "plugins" => serde_json::to_value(&self.desk.plugins).ok(),
            "screens" => serde_json::to_value(&self.desk.screens).ok(),
            "widgets" => serde_json::to_value(&self.widgets).ok(),
            "panels" => serde_json::to_value(&self.panels).ok(),
            "whole" => Some(self.whole()),
            "style" => Some(style::together(&self.desktop)),
            "agents" => serde_json::to_value(&self.policy).ok(),
            "reactions" => serde_json::to_value(&self.reactions).ok(),
            _ => match id.split_once(':') {
                Some(("hypr", o)) => self.desk.options.get(o).cloned(),
                Some(("shell", p)) => dig(&self.shell, p).cloned(),
                Some(("desktop", k)) => self.desktop.get(k).cloned(),
                _ => None,
            },
        };
        kept.unwrap_or(Value::Null)
    }

    /// The value in force.
    pub fn get(&self, id: &str) -> Value {
        match id {
            "desktop:holoStyle" => return json!(style::position(&self.desktop).round() as i64),
            // In a profile from before the scale nobody chose this.
            "desktop:holoReveal" if style::together(&self.desktop)["holoStyle"].is_null() && self.chosen(id) == "unfold" => return json!("auto"),
            _ => {}
        }
        let v = self.chosen(id);
        if !v.is_null() {
            return v;
        }
        match id.strip_prefix("hypr:") {
            Some(o) => self.hypr.get(o).map_or_else(|| shell_default(id), |(now, _)| now.clone()),
            None => shell_default(id),
        }
    }

    /// Whether Den set it, so it can go back to the default.
    pub fn is_set(&self, id: &str) -> bool {
        match id {
            "desktop:holoStyle" => self.get(id) != 100,
            _ if id.starts_with("hypr:") => !self.chosen(id).is_null(),
            _ => ["fyzen", "game", "holo", "paw", "style"].iter().any(|k| id.strip_prefix("desktop:").is_some_and(|i| i.starts_with(k))) && !same(&self.get(id), &shell_default(id)),
        }
    }

    fn theme(&self) -> String {
        self.desktop.get("theme").and_then(Value::as_str).unwrap_or(theme::DEFAULT).to_owned()
    }

    /// How modern or futuristic all of it is, as it is drawn: see [`style::of`].
    pub fn style(&self) -> Map<String, Value> {
        style::of(&self.desktop)
    }

    /// All that is chosen in `hypr-shell.json`, as it stands there.
    pub fn desktop_values(&self) -> &Map<String, Value> {
        &self.desktop
    }

    /// What the hologram in kitty takes of it: see [`crate::kitty::shares`].
    pub fn kitty_shares(&self) -> Map<String, Value> {
        crate::kitty::shares(&self.desktop)
    }

    pub fn look(&self) -> Look {
        let screens = self.desktop.get("screens").and_then(|v| serde_json::from_value(v.clone()).ok()).unwrap_or_default();
        Look { theme: self.theme(), wallpaper: self.desktop.get("wallpaper").and_then(Value::as_str).unwrap_or_default().into(), screens }
    }

    pub fn animations(&self) -> &std::collections::BTreeMap<String, Anim> {
        &self.desk.animations
    }

    pub fn binds(&self) -> &[Bind] {
        self.desk.binds.as_deref().unwrap_or_default()
    }

    pub fn rules(&self) -> &[Rule] {
        &self.desk.rules
    }

    pub fn screens(&self) -> &[crate::system::Screen] {
        &self.desk.screens
    }

    pub fn set_screens(&mut self, all: &[crate::system::Screen]) -> Result<(), String> {
        self.change("screens", "Screens", serde_json::to_value(all).map_err(|e| e.to_string())?)
    }

    pub fn plugins(&self) -> &std::collections::BTreeMap<String, bool> {
        &self.desk.plugins
    }

    /// Change a setting. It shows at once; [`flush`](Self::flush) keeps it.
    pub fn set(&mut self, id: &str, value: Value) -> Result<(), String> {
        let s = self.setting(id).ok_or_else(|| self.missing(id))?;
        let value = s.kind.check(&Self::meant(id, &value)).map_err(|e| format!("{}: {e}", s.title))?;
        let name = self.called(s);
        // Hyprland has no word for "nothing chosen"; the default is that.
        let value = if id.starts_with("hypr:") && value == "" { Value::Null } else { value };
        self.change(id, &name, value)
    }

    /// A place on the scale may be called by its name.
    fn meant(id: &str, v: &Value) -> Value {
        let scale = id == "desktop:holoStyle" || id.starts_with("desktop:style");
        v.as_str().filter(|_| scale).and_then(style::find).map_or_else(|| v.clone(), |at| json!(at))
    }

    /// Several settings as one step to undo.
    pub fn set_several(&mut self, name: &str, all: &[(String, Value)]) -> Result<(), String> {
        let mut new = Map::new();
        for (id, v) in all {
            let s = self.setting(id).ok_or_else(|| self.missing(id))?;
            new.insert(id.clone(), s.kind.check(&Self::meant(id, v)).map_err(|e| format!("{}: {e}", s.title))?);
        }
        let mut before: Map<String, Value> = new.keys().map(|id| (id.clone(), self.chosen(id))).collect();
        if !new.keys().any(|id| of_the_style(id)) {
            return self.record("several", name, before.into(), new.into());
        }
        // What these move besides themselves belongs to the way back.
        let was = self.chosen("style");
        self.apply("several", &new.clone().into())?;
        for (all, style) in [(&mut before, was), (&mut new, self.chosen("style"))] {
            all.retain(|id, _| !of_the_style(id));
            all.insert("style".into(), style);
        }
        self.note("several", name, before.into(), new.into());
        Ok(())
    }

    /// Its name in the history. "Length" or "Panels" alone say too little there.
    fn called(&self, s: &Setting) -> String {
        let vague = !s.title.trim().contains(' ') || self.all.iter().filter(|o| o.title == s.title).count() > 1;
        if vague && !s.section.is_empty() { format!("{} ({})", s.title, s.section) } else { s.title.clone() }
    }

    /// Back to what it is without Den.
    pub fn reset(&mut self, id: &str) -> Result<(), String> {
        let s = self.setting(id).ok_or_else(|| self.missing(id))?;
        let name = self.called(s);
        if id == "desktop:holoStyle" {
            // All of it, as if nobody had ever moved it.
            return self.record("style", &name, self.chosen("style"), style::together(&Map::new()));
        }
        self.change(id, &name, Value::Null)
    }

    pub fn set_animations(&mut self, name: &str, a: &std::collections::BTreeMap<String, Anim>) -> Result<(), String> {
        self.change("animations", name, serde_json::to_value(a).map_err(|e| e.to_string())?)
    }

    pub fn set_binds(&mut self, name: &str, b: &[Bind]) -> Result<(), String> {
        self.change("binds", name, serde_json::to_value(b).map_err(|e| e.to_string())?)
    }

    pub fn set_rules(&mut self, name: &str, r: &[Rule]) -> Result<(), String> {
        self.change("rules", name, serde_json::to_value(r).map_err(|e| e.to_string())?)
    }

    pub fn set_plugin(&mut self, name: &str, on: bool) -> Result<(), String> {
        let mut all = self.desk.plugins.clone();
        all.insert(name.into(), on);
        self.change("plugins", &format!("Plugin {name}"), serde_json::to_value(all).map_err(|e| e.to_string())?)
    }

    pub fn widgets(&self) -> &[Widget] {
        &self.widgets
    }

    pub fn set_widgets(&mut self, name: &str, w: &[Widget]) -> Result<(), String> {
        self.change("widgets", name, serde_json::to_value(w).map_err(|e| e.to_string())?)
    }

    pub fn panels(&self) -> &Layout {
        &self.panels
    }

    pub fn set_panels(&mut self, name: &str, p: &Layout) -> Result<(), String> {
        self.change("panels", name, serde_json::to_value(p).map_err(|e| e.to_string())?)
    }

    pub fn policy(&self) -> &Policy {
        &self.policy
    }

    pub fn set_policy(&mut self, name: &str, p: &Policy) -> Result<(), String> {
        self.change("agents", name, serde_json::to_value(p).map_err(|e| e.to_string())?)
    }

    pub fn reactions(&self) -> &[Reaction] {
        &self.reactions
    }

    pub fn set_reactions(&mut self, name: &str, r: &[Reaction]) -> Result<(), String> {
        self.change("reactions", name, serde_json::to_value(r).map_err(|e| e.to_string())?)
    }

    /// A new wallpaper by itself: no step to undo.
    pub fn wear_quietly(&mut self, look: &Look) -> Result<(), String> {
        self.apply("look", &serde_json::to_value(look).map_err(|e| e.to_string())?)
    }

    pub fn wallpaper_folder(&self) -> PathBuf {
        let text = self.get("desktop:wallpaperFolder").as_str().unwrap_or_default().trim().to_owned();
        let home = std::env::var_os("HOME").map(PathBuf::from).unwrap_or_default();
        match text.strip_prefix("~/") {
            Some(rest) => home.join(rest),
            None if text.starts_with('/') => text.into(),
            None => home.join("Pictures/Wallpapers"),
        }
    }

    /// How the whole desktop looks, for keeping: no shortcuts, no input, no
    /// permissions.
    pub fn whole(&self) -> Value {
        let ids = self.all.iter().filter(|s| Self::is_shape(s)).map(|s| (s.id.clone(), self.chosen(&s.id))).filter(|(_, v)| !v.is_null());
        json!({ "look": self.chosen("look"), "animations": self.chosen("animations"), "widgets": self.chosen("widgets"), "panels": self.chosen("panels"), "plugins": self.chosen("plugins"), "settings": ids.collect::<Map<_, _>>() })
    }

    fn is_shape(s: &Setting) -> bool {
        ["windows", "bar", "island", "launcher", "sidebars", "widgets", "wallpapers"].contains(&s.page) && !["desktop:wallpaperFolder", "desktop:rotate"].contains(&s.id.as_str())
    }

    /// All of it at once, as one step to undo.
    pub fn set_whole(&mut self, name: &str, all: &Value) -> Result<(), String> {
        self.change("whole", name, all.clone())
    }

    /// Remember only a pack's own wallpaper, by file name so the checkout can move.
    /// Picking the current theme again preserves personal and per-monitor images.
    pub fn choose_theme(&mut self, pack: &packs::Pack, picture: Option<&str>) -> Result<(), String> {
        let path = if let Some(path) = picture {
            if !pack.wallpapers.iter().any(|p| p == path) {
                return Err("This wallpaper does not belong to the theme".into());
            }
            path
        } else if pack.name == self.theme() {
            return self.redress();
        } else {
            let saved = self.desktop.get("themeWallpapers").and_then(|m| m[&pack.name].as_str());
            pack.wallpapers.iter().find(|p| {
                saved.is_some_and(|name| std::path::Path::new(p).file_name().is_some_and(|f| f == name))
            }).map_or("", String::as_str)
        };
        let wallpaper = if path == pack.wallpaper { String::new() } else { path.into() };
        self.set_look(&pack.title, &Look { theme: pack.name.clone(), wallpaper, ..Default::default() })
    }

    pub fn set_look(&mut self, name: &str, look: &Look) -> Result<(), String> {
        self.change("look", name, serde_json::to_value(look).map_err(|e| e.to_string())?)
    }

    pub(crate) fn change(&mut self, id: &str, name: &str, after: Value) -> Result<(), String> {
        self.record(id, name, self.chosen(id), after)
    }

    fn record(&mut self, id: &str, name: &str, before: Value, after: Value) -> Result<(), String> {
        if of_the_style(id) {
            let was = self.chosen("style");
            self.apply(id, &after)?;
            self.note("style", name, was, self.chosen("style"));
            return Ok(());
        }
        if before == after {
            return Ok(());
        }
        self.apply(id, &after)?;
        self.note(id, name, before, after);
        Ok(())
    }

    /// Something is done: it can be undone.
    fn note(&mut self, id: &str, name: &str, before: Value, after: Value) {
        if before == after {
            return;
        }
        let name = &if self.by.is_empty() { name.to_owned() } else { format!("{}: {name}", self.by) };
        self.remember();
        let at = SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs());
        let again = self.last.as_ref().is_some_and(|(i, t)| i == id && t.elapsed() < TOGETHER) && !matches!(id, "binds" | "look" | "plugins" | "screens" | "several");
        match self.history.done.last_mut().filter(|c| again && c.id == id && c.name == *name) {
            Some(c) => c.after = after,
            None => self.history.done.push(Change { id: id.into(), name: name.clone(), before, after, at }),
        }
        // There and back again: nothing happened.
        if self.history.done.last().is_some_and(|c| c.before == c.after) {
            self.history.done.pop();
        }
        let extra = self.history.done.len().saturating_sub(KEPT);
        self.history.done.drain(..extra);
        self.history.undone.clear();
        self.last = Some((id.into(), Instant::now()));
        self.unsaved[HISTORY] = true;
    }

    pub fn can_undo(&self) -> Option<&str> {
        self.history.done.last().map(|c| c.name.as_str())
    }

    pub fn can_redo(&self) -> Option<&str> {
        self.history.undone.last().map(|c| c.name.as_str())
    }

    pub fn past(&self) -> &[Change] {
        &self.history.done
    }

    pub fn undo(&mut self) -> Result<String, String> {
        self.remember();
        let c = self.history.done.pop().ok_or("nothing to undo")?;
        self.step(c, true)
    }

    /// Take back one change from further ago, as a new step.
    pub fn take_back(&mut self, id: &str, at: u64) -> Result<String, String> {
        let i = self.history.done.iter().rposition(|c| c.id == id && c.at == at && !c.name.starts_with("Back: ")).ok_or("there is no such change")?;
        if self.history.done[i + 1..].iter().any(|c| c.touches(&self.history.done[i])) {
            return Err("something was changed there since; use Den's history".into());
        }
        let c = self.history.done[i].clone();
        self.record(id, &format!("Back: {}", c.name), c.after, c.before)?;
        Ok(c.name)
    }

    pub fn redo(&mut self) -> Result<String, String> {
        self.remember();
        let c = self.history.undone.pop().ok_or("nothing to redo")?;
        self.step(c, false)
    }

    fn step(&mut self, c: Change, back: bool) -> Result<String, String> {
        let result = self.apply(&c.id, if back { &c.before } else { &c.after });
        let name = c.name.clone();
        // One that no longer works, such as a deleted theme, is dropped.
        if result.is_ok() {
            if back { self.history.undone.push(c) } else { self.history.done.push(c) }
        }
        self.last = None;
        self.unsaved[HISTORY] = true;
        result.map(|()| name)
    }

    /// Make it so, here and on the desktop.
    fn apply(&mut self, id: &str, v: &Value) -> Result<(), String> {
        let read = |e: serde_json::Error| format!("{id}: {e}");
        self.remember();
        match id {
            "look" => {
                let look: Look = serde_json::from_value(v.clone()).map_err(read)?;
                let folders = [self.config.join("furarchy/themes"), theme::folders()[1].clone()];
                let pack = packs::resolve(&folders, &look.theme).ok_or_else(|| format!("there is no theme '{}'", look.theme))?;
                let other = pack.name != self.theme();
                self.desktop.insert("screens".into(), serde_json::to_value(&look.screens).map_err(read)?);
                self.desktop.insert("theme".into(), pack.name.clone().into());
                if look.wallpaper.is_empty() || pack.wallpapers.contains(&look.wallpaper) {
                    let mut choices = self.desktop.remove("themeWallpapers").filter(Value::is_object).unwrap_or_else(|| json!({}));
                    let file = std::path::Path::new(&look.wallpaper).file_name().and_then(|n| n.to_str()).unwrap_or_default();
                    choices[&pack.name] = json!(file);
                    self.desktop.insert("themeWallpapers".into(), choices);
                }
                self.desktop.insert("wallpaper".into(), look.wallpaper.into());
                self.unsaved[DESKTOP] = true;
                self.flush(); // the shell and the Lua file must have it first
                if other {
                    self.unsaved[DESK] = true;
                    self.flush();
                    if self.live {
                        self.theme_colors(&pack);
                        if self.aside {
                            std::thread::spawn(move || packs::dress_programs(&pack));
                        } else {
                            packs::dress_programs(&pack);
                        }
                    }
                }
            }
            "animations" => {
                let new: std::collections::BTreeMap<String, Anim> = serde_json::from_value(v.clone()).map_err(read)?;
                let lua: Vec<String> = new.iter().filter(|(k, a)| self.desk.animations.get(*k) != Some(a)).map(|(k, a)| desk::anim_lua(k, a)).collect();
                // Ones that are gone need the user's own file again.
                self.reload |= self.desk.animations.keys().any(|k| !new.contains_key(k));
                self.tell(&lua.join("\n"))?;
                self.desk.animations = new;
                self.unsaved[DESK] = true;
            }
            "binds" => {
                let new: Option<Vec<Bind>> = serde_json::from_value(v.clone()).map_err(read)?;
                let (old, now) = (self.desk.binds.clone().unwrap_or_default(), new.clone().unwrap_or_default());
                let gone = old.iter().filter(|b| !now.contains(b) && !b.keys.is_empty()).map(|b| format!("hl.unbind({})", hypr::quote(&b.keys)));
                // Taking keys away also takes them from an equal one that stays.
                let lost: Vec<String> = old.iter().filter(|b| !now.contains(b)).map(|b| desk::normal(&b.keys)).collect();
                let come = now.iter().filter(|b| !b.keys.is_empty() && (!old.contains(b) || lost.contains(&desk::normal(&b.keys)))).map(desk::bind_lua);
                let lua: Vec<String> = gone.chain(come).collect();
                self.tell(&lua.join("\n"))?;
                self.desk.binds = new;
                self.unsaved[DESK] = true;
            }
            "rules" => {
                self.desk.rules = serde_json::from_value(v.clone()).map_err(read)?;
                (self.unsaved[DESK], self.reload) = (true, true);
            }
            "whole" => {
                // The one part that can fail goes first.
                for part in ["look", "plugins", "animations", "widgets", "panels"] {
                    // One from before there were panels must not take them away.
                    let none = part == "panels" && v[part]["panels"].as_array().is_none_or(Vec::is_empty);
                    if !none && v.get(part).is_some_and(|new| *new != self.chosen(part)) {
                        self.apply(part, &v[part])?;
                    }
                }
                let ids: Vec<String> = self.all.iter().filter(|s| Self::is_shape(s)).map(|s| s.id.clone()).collect();
                for id in ids {
                    let new = v["settings"].get(&id).cloned().unwrap_or_default();
                    // A look from another version may have what is no more.
                    if new != self.chosen(&id) && let Err(e) = self.apply(&id, &new) {
                        eprintln!("den: {e}");
                    }
                }
            }
            "several" | "style" => {
                for (k, v) in v.as_object().into_iter().flatten() {
                    if id == "style" { self.apply(&format!("desktop:{k}"), v)? } else { self.apply(k, v)? }
                }
            }
            "widgets" => {
                let items: Vec<Widget> = serde_json::from_value(v.clone()).map_err(read)?;
                layout::validate(&items)?;
                self.begin_layout_change()?;
                self.widgets = items;
                self.unsaved[WIDGETS] = true;
            }
            "panels" => {
                let new: Layout = serde_json::from_value(v.clone()).map_err(read)?;
                new.validate()?;
                self.begin_panel_change()?;
                self.panels = new;
                self.unsaved[PANELS] = true;
            }
            "agents" => {
                self.policy = serde_json::from_value(v.clone()).map_err(read)?;
                self.unsaved[AGENTS] = true;
            }
            "reactions" => {
                self.reactions = serde_json::from_value(v.clone()).map_err(read)?;
                self.unsaved[REACTIONS] = true;
            }
            "screens" => {
                let new: Vec<crate::system::Screen> = if v.is_null() { vec![] } else { serde_json::from_value(v.clone()).map_err(read)? };
                if !new.is_empty() && !new.iter().any(|s| s.on) {
                    return Err("one screen must stay on".into());
                }
                self.desk.screens = new;
                (self.unsaved[DESK], self.reload) = (true, true);
            }
            "plugins" => {
                self.desk.plugins = if v.is_null() { Default::default() } else { serde_json::from_value(v.clone()).map_err(read)? };
                // One loaded by hand while it was made would be there twice.
                for p in self.live.then(crate::plugins::list).into_iter().flatten() {
                    let _ = hypr::request(&format!("plugin unload {}", p.source.join(format!("build/furarchy-{}.so", p.name)).display()));
                    // One that was built again meanwhile is no longer Hyprland's own to unload.
                    if self.desk.plugins.get(&p.name) != Some(&true) {
                        crate::plugins::unload(&p.name);
                    }
                }
                (self.unsaved[DESK], self.reload) = (true, true);
            }
            _ => match id.split_once(':') {
                Some(("hypr", o)) => {
                    if v.is_null() {
                        self.desk.options.remove(o);
                        self.reload = true;
                    } else {
                        self.tell(&hypr::config(o, v))?;
                        self.desk.options.insert(o.into(), v.clone());
                    }
                    self.unsaved[DESK] = true;
                }
                Some(("shell", p)) => {
                    // The shell writes this file too (weather, widget places).
                    if let Some(now) = std::fs::read(self.shell_file()).ok().and_then(|t| serde_json::from_slice(&t).ok()).filter(|_| !self.unsaved[SHELL]) {
                        self.shell = now;
                    }
                    plant(&mut self.shell, p, v.clone());
                    self.unsaved[SHELL] = true;
                }
                Some(("desktop", k)) => {
                    if k.starts_with("dress") {
                        self.redress = true;
                    }
                    self.kitty |= crate::kitty::cares(k) && (k.starts_with("kitty") || self.get("desktop:kittyHolo") == true);
                    // The file keeps keys it is not told about, so going
                    // back to "not set" has to write the default.
                    match if v.is_null() { shell_default(id) } else { v.clone() } {
                        Value::Null => { self.desktop.remove(k); }
                        v => style::put(&mut self.desktop, k, v),
                    }
                    self.unsaved[DESKTOP] = true;
                }
                _ => return Err(format!("there is no setting '{id}'")),
            },
        }
        Ok(())
    }

    fn theme_colors(&self, pack: &packs::Pack) {
        let p = theme::Palette::from_colors(&pack.colors);
        let own = [("general:col.active_border", format!("{}EE", &p.accent[..7])), ("general:col.inactive_border", format!("{}AA", &p.line[..7])), ("decoration:glow:color", format!("{}99", &p.accent[..7]))];
        for (k, v) in own.into_iter().filter(|(k, _)| !self.desk.options.contains_key(*k)) {
            let _ = hypr::eval(&hypr::config(k, &v.into()));
        }
    }

    fn tell(&self, lua: &str) -> Result<(), String> {
        // `eval` runs one expression; a function makes many of them one.
        if self.live && !lua.is_empty() { hypr::eval(&format!("(function() {lua} end)()")) } else { Ok(()) }
    }

    pub fn is_saved(&self) -> bool {
        self.unsaved == [false; 8] && !self.reload && !self.kitty
    }

    /// Only files the shell reads: cheap enough to write while something is
    /// being dragged, so that it shows.
    pub fn is_light(&self) -> bool {
        !self.reload && !self.unsaved[DESK]
    }

    /// The same as [`flush`](Self::flush) while something is still being
    /// dragged: kitty, which takes seconds, waits for the end.
    pub fn flush_light(&mut self) {
        let kitty = std::mem::take(&mut self.kitty);
        self.flush();
        self.kitty |= kitty;
    }

    /// Write what changed. Call it when things have calmed down.
    pub fn flush(&mut self) {
        if let Err(error) = self.flush_checked() { eprintln!("den: {error}"); }
    }

    /// The widget command must return a failure to its optimistic shell editor
    /// when saving fails, before printing an ID or reporting a successful undo.
    pub fn flush_checked(&mut self) -> Result<(), String> {
        let text = |v: &dyn erased::Json| v.text();
        let trouble = std::cell::RefCell::new(None::<String>);
        let missed = std::cell::Cell::new([false; 8]);
        // What could not be written is said, and stays to be written.
        let failed = |part: usize, words: String| {
            let mut all = missed.get();
            all[part] = true;
            missed.set(all);
            trouble.borrow_mut().get_or_insert(words);
        };
        let keep = |part: usize, path: PathBuf, text: Vec<u8>| {
            if let Err(e) = desktop::write(&path, &text) {
                failed(part, format!("{}: {e}", path.display()));
            }
        };
        let was = std::mem::take(&mut self.unsaved);
        // One at a time, from looking to the last file.
        let lock = (was != [false; 8]).then(|| {
            let _ = std::fs::create_dir_all(&self.state);
            let f = std::fs::File::create(self.state.join("settings.lock")).ok()?;
            f.lock().ok().map(|()| f)
        });
        if lock.is_some() {
            self.join(&was);
        }
        if was[SHELL] {
            keep(SHELL, self.shell_file(), text(&self.shell));
        }
        if was[DESKTOP] {
            // Only our keys: the shell keeps others there.
            let set: Vec<(&str, Value)> = self.desktop.iter().map(|(k, v)| (k.as_str(), v.clone())).collect();
            if let Err(e) = desktop::change(&self.desktop_file(), &set) {
                failed(DESKTOP, e.to_string());
            }
        }
        if was[DESK] {
            keep(DESK, self.desk_file(), text(&self.desk));
            let folders = [self.config.join("furarchy/themes"), theme::folders()[1].clone()];
            keep(DESK, self.lua_file(), self.desk.lua(&theme::palette_of(&folders, &self.theme())).into_bytes());
        }
        let layout = if was[WIDGETS] {
            desktop::write(&self.widgets_file(), &text(&self.widgets)).map_err(|e| format!("widgets.json: {e}"))
        } else { Ok(()) };
        let layout = if was[PANELS] {
            layout.and(desktop::write(&self.panels_file(), &text(&self.panels)).map_err(|e| format!("panels.json: {e}")))
        } else { layout };
        if was[AGENTS] {
            keep(AGENTS, self.agents_file(), text(&self.policy));
        }
        if was[REACTIONS] {
            keep(REACTIONS, self.reactions_file(), text(&self.reactions));
        }
        if was[HISTORY] && layout.is_ok() {
            keep(HISTORY, self.history_file(), text(&self.history));
        }
        if was[WIDGETS] { self.widget_lock = None; }
        if was[PANELS] { self.panel_lock = None; }
        let now = self.stamps();
        if self.seen.len() == now.len() {
            // Only what was written here is known. What another program wrote meanwhile is still to be read.
            (0..now.len()).filter(|i| was[*i]).for_each(|i| self.seen[i] = now[i]);
        } else if was != [false; 8] {
            self.seen = now;
        }
        drop(lock);
        let (trouble, missed) = (trouble.into_inner(), missed.get());
        (0..missed.len()).filter(|i| missed[*i]).for_each(|i| self.unsaved[i] = true);
        if std::mem::take(&mut self.redress) && self.live {
            let folders = [self.config.join("furarchy/themes"), theme::folders()[1].clone()];
            if let Some(pack) = packs::resolve(&folders, &self.theme()) {
                if self.aside { drop(std::thread::spawn(move || packs::dress_programs(&pack))) } else { packs::dress_programs(&pack) }
            }
        }
        if std::mem::take(&mut self.kitty) && self.live {
            crate::kitty::dress(self.aside);
        }
        if std::mem::take(&mut self.reload) && self.live {
            let _ = hypr::request("reload");
            std::thread::sleep(Duration::from_millis(60));
            self.ask_hyprland();
        }
        if layout.is_err() {
            self.seen.clear(); // reload the last successful edit on the next poll
        }
        layout.and(trouble.map_or(Ok(()), Err))
    }

    /// Take over the shortcuts, for a desktop that starts with Den.
    pub fn adopt_binds(&mut self) {
        if self.desk.binds.is_none() {
            self.desk.binds = Some(desk::default_binds());
            self.unsaved[DESK] = true;
        }
    }

    /// Settings that match all words, best first.
    pub fn search(&self, query: &str) -> Vec<&Setting> {
        let words: Vec<String> = query.to_lowercase().split_whitespace().map(str::to_owned).collect();
        if words.is_empty() {
            return vec![];
        }
        let score = |s: &Setting| -> Option<i32> {
            let (title, more) = (s.title.to_lowercase(), format!("{} {} {}", s.section, s.help, s.words).to_lowercase());
            let mut sum = if s.page == "everything" { 0 } else { 6 };
            for w in &words {
                sum += if title.starts_with(w.as_str()) { 12 } else if title.split(' ').any(|t| t.starts_with(w.as_str())) { 9 } else if title.contains(w.as_str()) { 6 }
                    else if more.split([' ', ',']).any(|t| t.starts_with(w.as_str())) { 4 } else if s.id.to_lowercase().contains(w.as_str()) { 3 } else if more.contains(w.as_str()) { 2 } else { return None };
            }
            Some(sum)
        };
        let mut hits: Vec<(i32, &Setting)> = self.all.iter().filter_map(|s| Some((score(s)?, s))).collect();
        hits.sort_by(|a, b| b.0.cmp(&a.0));
        hits.into_iter().map(|(_, s)| s).collect()
    }
}

mod erased {
    pub trait Json {
        fn text(&self) -> Vec<u8>;
    }
    impl<T: serde::Serialize> Json for T {
        fn text(&self) -> Vec<u8> {
            serde_json::to_vec_pretty(self).expect("plain data")
        }
    }
}

impl Drop for Store {
    fn drop(&mut self) {
        self.flush();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn store(test: &str) -> (Store, PathBuf) {
        let d = std::env::temp_dir().join(format!("den-settings-{}-{test}", std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        (Store::at(d.join("config"), d.join("state"), false), d)
    }

    #[test]
    fn the_first_add_on_can_be_undone_for_good() {
        let (mut s, d) = store("addons");
        s.change("desktop:addons", "Snow on", json!({ "snow": { "on": true, "set": {} } })).unwrap();
        s.flush();
        s.undo().unwrap();
        s.read_again();
        assert_eq!(s.desktop_value("addons"), json!({}), "the file keeps what it is not told about");
        drop(s);
        std::fs::remove_dir_all(d).unwrap();
    }

    #[test]
    fn changes_can_be_undone_and_redone() {
        let (mut s, d) = store("undo");
        s.set("hypr:general:gaps_in", json!(9)).unwrap();
        s.last = None; // as if time had passed
        s.set("hypr:general:gaps_in", json!(12)).unwrap();
        s.set("shell:bar.swapSides", json!(true)).unwrap();
        assert_eq!(s.undo().unwrap(), "Swap the sidebars");
        assert_eq!(s.undo().unwrap(), "Gap between windows");
        assert_eq!(s.get("hypr:general:gaps_in"), json!(9));
        s.undo().unwrap();
        assert!(!s.is_set("hypr:general:gaps_in") && s.undo().is_err());
        s.redo().unwrap();
        s.redo().unwrap();
        assert_eq!(s.get("hypr:general:gaps_in"), json!(12));
        s.set("desktop:parallax", json!(false)).unwrap();
        assert!(s.redo().is_err(), "a new change ends the old future");
        drop(s);
        // Another program sees all of it, and may undo it too.
        let mut again = Store::at(d.join("config"), d.join("state"), false);
        assert_eq!((again.get("hypr:general:gaps_in"), again.get("desktop:parallax")), (json!(12), json!(false)));
        assert_eq!(again.undo().unwrap(), "Let it slide");
        assert!(std::fs::read_to_string(again.lua_file()).unwrap().contains(r#"["gaps_in"] = 12"#));
    }

    #[test]
    fn the_scale_moves_as_one() {
        // A profile from before the scale, as an older Den and the shell wrote it.
        for (was, at) in [(json!({ "hologram": true, "holoReveal": "unfold" }), 100), (json!({ "hologram": false, "holoReveal": "unfold" }), 0), (json!({ "hologram": false, "holoReveal": "scan" }), 0), (json!({}), 100)] {
            let (mut s, _d) = store("scale");
            s.desktop = was.as_object().unwrap().clone();
            let drawn = s.style();
            assert_eq!((s.get("desktop:holoStyle"), s.is_set("desktop:holoStyle")), (json!(at), at != 100));
            if was["holoReveal"] != "scan" {
                assert_eq!((s.get("desktop:holoReveal"), s.is_set("desktop:holoReveal")), (json!("auto"), false));
            }
            // Dragged: many values, one step.
            for p in [80, 60, 38] {
                s.set("desktop:holoStyle", json!(p)).unwrap();
            }
            assert_eq!((s.get("desktop:hologram"), s.get("desktop:holoStyle"), s.past().len()), (json!(false), json!(38), 1));
            s.last = None;
            s.set("desktop:holoStyle", json!("half")).unwrap();
            assert_eq!((s.get("desktop:hologram"), s.get("desktop:holoStyle")), (json!(true), json!(50)));
            s.last = None;
            // Whoever knows only on and off.
            s.set("desktop:hologram", json!(true)).unwrap();
            assert_eq!((s.get("desktop:holoStyle"), s.past().len()), (json!(50), 2), "it is on already");
            s.set("desktop:hologram", json!(false)).unwrap();
            assert_eq!((s.get("desktop:holoStyle"), s.past().len()), (json!(0), 3));
            // A reveal of one's own, here where everything else fades.
            s.set("desktop:holoReveal", json!("unfold")).unwrap();
            assert_eq!(s.style()["reveal"], "unfold");
            // With others at once, and back to how it is without anyone.
            s.set_several("Mine", &[("desktop:holoGlow".into(), json!(0.5)), ("desktop:holoStyle".into(), json!(62)), ("desktop:styleType".into(), json!("modern"))]).unwrap();
            assert_eq!((s.get("desktop:hologram"), s.get("desktop:styleType"), s.is_set("desktop:styleType"), &s.style()["fonts"]["main"]), (json!(true), json!(0), true, &json!("Space Grotesk")));
            s.reset("desktop:styleType").unwrap();
            assert!(!s.is_set("desktop:styleType") && s.get("desktop:styleType") == -1);
            s.reset("desktop:holoStyle").unwrap();
            assert_eq!((s.get("desktop:holoStyle"), s.get("desktop:hologram"), s.is_set("desktop:holoStyle"), s.style()["reveal"].clone()), (json!(100), json!(true), false, json!("unfold")));
            let end = s.style();
            let steps = s.past().len();
            for _ in 0..steps {
                s.undo().unwrap();
            }
            assert_eq!((s.style(), s.get("desktop:holoStyle")), (drawn, json!(at)), "all the way back");
            for _ in 0..steps {
                s.redo().unwrap();
            }
            assert_eq!((steps, s.style()), (7, end));
            assert!(s.set("desktop:holoStyle", json!("baroque")).is_err() && s.set("desktop:holoStyle", json!(101)).is_err());
        }
    }

    #[test]
    fn a_step_of_the_scale_is_taken_back_by_itself() {
        let (mut s, _d) = store("scale-back");
        s.set("desktop:hologram", json!(false)).unwrap();
        let at = s.past()[0].at;
        s.set("desktop:holoGlow", json!(0.5)).unwrap();
        s.take_back("style", at).unwrap();
        assert_eq!((s.get("desktop:hologram"), s.get("desktop:holoGlow")), (json!(true), json!(0.5)));
        // One that an older Den wrote down, which knew only on and off.
        let old = Change { id: "desktop:hologram".into(), name: "Hologram".into(), before: json!(true), after: json!(false), at: 1 };
        assert!(old.touches(s.past().last().unwrap()));
        s.set("desktop:holoStyle", json!(30)).unwrap();
        s.history.done = vec![old];
        s.undo().unwrap();
        assert_eq!(s.get("desktop:holoStyle"), 100);
    }

    #[test]
    fn two_at_once_lose_nothing() {
        let (mut a, d) = store("two");
        let mut b = Store::at(d.join("config"), d.join("state"), false);
        a.set("shell:bar.swapSides", json!(true)).unwrap();
        a.set("desktop:motionFps", json!(50)).unwrap();
        a.set("hypr:general:gaps_in", json!(9)).unwrap();
        b.set("shell:resources.updateInterval", json!(5000)).unwrap();
        b.set("desktop:parallax", json!(false)).unwrap();
        b.set("hypr:general:gaps_out", json!(30)).unwrap();
        a.flush();
        b.flush();
        let mut c = Store::at(d.join("config"), d.join("state"), false);
        let want = [("shell:bar.swapSides", json!(true)), ("desktop:motionFps", json!(50)), ("hypr:general:gaps_in", json!(9)), ("shell:resources.updateInterval", json!(5000)), ("desktop:parallax", json!(false)), ("hypr:general:gaps_out", json!(30))];
        for (id, v) in want {
            assert_eq!(c.get(id), v, "{id}");
        }
        assert_eq!(c.past().len(), 6);
        // Taking one back while another goes on.
        a.read_again();
        a.set("desktop:dailyBackup", json!(true)).unwrap();
        c.undo().unwrap();
        c.flush();
        a.flush();
        let (config, state) = (d.join("config"), d.join("state"));
        let d = Store::at(config.clone(), state.clone(), false);
        assert_eq!((d.past().len(), d.is_set("hypr:general:gaps_out")), (6, false));
        // One writes a file while the other has something to save in another file, and then something in that one.
        let (mut a, mut b) = (d, Store::at(config.clone(), state.clone(), false));
        a.set("desktop:motionFps", json!(45)).unwrap();
        b.set("hypr:general:border_size", json!(7)).unwrap();
        b.flush();
        a.flush();
        assert!(a.is_stale(), "what the other wrote is still to be read");
        a.set("hypr:decoration:rounding", json!(3)).unwrap();
        a.flush();
        let c = Store::at(config, state, false);
        assert_eq!((c.get("hypr:general:border_size"), c.get("hypr:decoration:rounding"), c.get("desktop:motionFps")), (json!(7), json!(3), json!(45)));
    }

    #[test]
    fn what_cannot_be_written_is_said_and_kept() {
        let (mut s, d) = store("full");
        s.set("desktop:motionFps", json!(50)).unwrap();
        s.flush_checked().unwrap();
        s.set("shell:bar.swapSides", json!(true)).unwrap();
        let file = d.join("config/furarchy/shell/config.json");
        let _ = std::fs::remove_file(&file);
        std::fs::create_dir_all(file.join("in the way")).unwrap();
        assert!(s.flush_checked().unwrap_err().contains("config.json") && !s.is_saved());
        std::fs::remove_dir_all(&file).unwrap();
        s.flush_checked().unwrap();
        assert!(s.is_saved() && Store::at(d.join("config"), d.join("state"), false).get("shell:bar.swapSides") == json!(true));
    }

    #[test]
    fn names_say_enough_in_the_history() {
        let (mut s, _d) = store("twins");
        s.set("desktop:motionFps", json!(50)).unwrap();
        s.set("shell:bar.swapSides", json!(true)).unwrap();
        assert_eq!(s.past().iter().map(|c| c.name.as_str()).collect::<Vec<_>>(), ["Widgets (Frames per second)", "Swap the sidebars"]);
    }

    #[test]
    fn several_are_one_step() {
        let (mut s, _d) = store("several");
        s.set("hypr:decoration:rounding", json!(4)).unwrap();
        let all = [("hypr:decoration:rounding".to_owned(), json!(9)), ("desktop:motionFps".to_owned(), json!(50))];
        s.set_several("Both", &all).unwrap();
        assert_eq!((s.get("hypr:decoration:rounding"), s.get("desktop:motionFps"), s.past().len()), (json!(9), json!(50), 2));
        assert_eq!(s.undo().unwrap(), "Both");
        assert_eq!((s.get("hypr:decoration:rounding"), s.get("desktop:motionFps")), (json!(4), json!(30)));
        s.redo().unwrap();
        assert_eq!(s.get("desktop:motionFps"), json!(50));
        assert!(s.set_several("No", &[("desktop:motionFps".to_owned(), json!(20)), ("desktop:nope".to_owned(), json!(1))]).is_err());
        assert_eq!(s.get("desktop:motionFps"), json!(50), "all or none");
    }

    #[test]
    fn a_curve_is_a_setting_like_others() {
        let (mut s, d) = store("curve");
        s.set("desktop:tunerCurve", json!([[80, 10], [30.4, 100]])).unwrap();
        assert_eq!(s.get("desktop:tunerCurve"), json!([[30, 100], [80, 10]]));
        assert!(s.set("desktop:tunerCurve", json!([])).is_err());
        s.undo().unwrap();
        drop(s);
        let s = Store::at(d.join("config"), d.join("state"), false);
        assert_eq!(s.get("desktop:tunerCurve"), crate::tuner::to_json(crate::tuner::BALANCED), "also in the file");
        assert_eq!(s.search("fan curve").first().map(|s| s.page), Some("performance"));
    }

    #[test]
    fn dragging_is_one_step() {
        let (mut s, _d) = store("drag");
        for n in 1..=30 {
            s.set("hypr:decoration:rounding", json!(n)).unwrap();
        }
        assert_eq!(s.past().len(), 1);
        s.undo().unwrap();
        assert!(!s.is_set("hypr:decoration:rounding"));
        s.set("shell:bar.swapSides", json!(false)).unwrap();
        s.last = None;
        s.set("shell:bar.swapSides", json!(true)).unwrap();
        s.set("shell:bar.swapSides", json!(false)).unwrap();
        assert_eq!(s.past().len(), 1, "on and off again is nothing");
    }

    #[test]
    fn refuses_nonsense_and_keeps_strangers() {
        let (mut s, d) = store("nonsense");
        std::fs::create_dir_all(d.join("config/furarchy/shell")).unwrap();
        std::fs::write(d.join("config/furarchy/shell/config.json"), r#"{"bar":{"mine":1}}"#).unwrap();
        s.read_again();
        assert!(s.set("hypr:general:gaps_in", json!(999)).is_err());
        assert!(s.set("hypr:nope", json!(1)).unwrap_err().contains("no setting"));
        s.set("shell:bar.swapSides", json!(true)).unwrap();
        s.flush();
        let v: Value = serde_json::from_slice(&std::fs::read(d.join("config/furarchy/shell/config.json")).unwrap()).unwrap();
        assert_eq!((&v["bar"]["mine"], &v["bar"]["swapSides"]), (&json!(1), &json!(true)));
    }

    #[test]
    fn fyzen_defaults_search_and_shared_settings() {
        let (mut s, dir) = store("fyzen");
        let file = dir.join("config/furarchy/hypr-shell.json");
        let choices = [
            ("fyzenTheme", json!("desktop"), json!("furarchy-ember")),
            ("fyzenMotion", json!("full"), json!("subtle")),
            ("fyzenSpeed", json!(1.0), json!(1.25)),
            ("fyzenScrollSpeed", json!(1.0), json!(1.75)),
            ("fyzenFileStyle", json!("holo"), json!("native")),
            ("fyzenFolderStyle", json!("holo"), json!("native")),
            ("fyzenThumbnails", json!("color"), json!("icons")),
            ("fyzenView", json!("last"), json!("grid")),
            ("fyzenTerminalFont", json!(13), json!(17)),
            ("fyzenPlaces", json!(true), json!(false)),
            ("fyzenDetails", json!(true), json!(false)),
        ];
        let hits = s.search("fyzen explorer");
        assert_eq!(hits.len(), choices.len());
        assert!(hits.iter().all(|x| x.page == "fyzen"));
        assert_eq!(s.search("file manager grid")[0].id, "desktop:fyzenView");
        assert!(!file.exists(), "viewing defaults should not write them");
        desktop::change(&file, &[("theme", json!("my-theme"))]).unwrap();
        for (key, default, value) in &choices {
            let id = format!("desktop:{key}");
            assert_eq!(&s.get(&id), default);
            s.set(&id, value.clone()).unwrap();
            assert!(s.is_set(&id));
        }
        s.flush();
        let saved = desktop::read(&file).unwrap();
        assert_eq!(saved["theme"], "my-theme");
        let mut again = Store::at(dir.join("config"), dir.join("state"), false);
        for (key, default, value) in choices {
            let id = format!("desktop:{key}");
            assert_eq!(saved[key], value);
            assert_eq!(again.get(&id), value);
            again.reset(&id).unwrap();
            assert_eq!(again.get(&id), default);
            assert!(!again.is_set(&id));
        }
        again.undo().unwrap();
        assert_eq!(again.get("desktop:fyzenDetails"), false);
    }

    #[test]
    fn fyzen_rejects_unknown_modes_and_out_of_range_values() {
        let (mut s, _) = store("fyzen-checks");
        for (key, bad) in [
            ("fyzenTheme", json!("red")), ("fyzenMotion", json!(true)), ("fyzenView", json!("columns")),
            ("fyzenSpeed", json!(0.49)), ("fyzenSpeed", json!(2.01)), ("fyzenTerminalFont", json!(8)),
            ("fyzenTerminalFont", json!(23)), ("fyzenDetails", json!(1)), ("fyzenPlaces", json!("yes")),
        ] {
            assert!(s.set(&format!("desktop:{key}"), bad).is_err(), "{key}");
        }
        assert!(s.past().is_empty());
    }

    #[test]
    fn what_panels_took_over_says_where_it_went() {
        let (mut s, _d) = store("gone");
        for id in ["shell:bar.thickness", "shell:dock.enable"] {
            assert!(s.set(id, json!(true)).unwrap_err().contains("den panel") && s.reset(id).unwrap_err().contains("den panel"));
        }
        assert!(!s.set("shell:nope", json!(1)).unwrap_err().contains("den panel"));
    }

    #[test]
    fn a_look_from_before_panels_leaves_them_alone() {
        let (mut s, _d) = store("old-look");
        let mut l = Layout::default();
        l.add("Bar");
        s.set_panels("Add", &l).unwrap();
        let mut old = s.whole();
        old.as_object_mut().unwrap().remove("panels");
        old["settings"]["shell:bar.thickness"] = json!(50);
        old["settings"]["shell:bar.swapSides"] = json!(true);
        s.set_whole("Look old", &old).unwrap();
        assert_eq!((s.panels(), s.get("shell:bar.swapSides")), (&l, json!(true)));
        // Nor may one that was kept before there were any.
        old["panels"] = json!({ "main": "", "panels": [] });
        s.set_whole("Look none", &old).unwrap();
        assert_eq!(s.panels(), &l);
        // A new one brings its own.
        let mut other = l.clone();
        other.add("Second");
        old["panels"] = json!(other);
        s.set_whole("Look new", &old).unwrap();
        assert_eq!(s.panels().panels.len(), 2);
        s.undo().unwrap();
        assert_eq!(s.panels().panels.len(), 1);
    }

    #[test]
    fn new_shell_settings_have_defaults() {
        let (s, _d) = store("defaults");
        for x in s.all.iter().filter(|x| x.id.starts_with("shell:island") || x.id.starts_with("desktop:")) {
            assert!(x.kind.check(&s.get(&x.id)).is_ok(), "{}", x.id);
        }
    }

    #[test]
    fn each_pack_remembers_its_picture_and_reselection_keeps_monitors() {
        let (mut s, _) = store("pack-images");
        let all = packs::list_in(&[theme::folders()[1].clone()]);
        let (m, f) = (packs::find(&all, "mirai").unwrap(), packs::find(&all, "furarchy").unwrap());
        assert_eq!(s.look().theme, "mirai");
        assert!(s.choose_theme(m, Some(&f.wallpaper)).is_err());
        s.choose_theme(m, Some(&m.wallpapers[1])).unwrap();
        s.choose_theme(f, None).unwrap();
        assert_eq!(s.look().wallpaper, "");
        s.choose_theme(f, Some(&f.wallpapers[2])).unwrap();
        s.choose_theme(m, None).unwrap();
        assert_eq!(s.look().wallpaper, m.wallpapers[1]);
        s.choose_theme(m, Some(&m.wallpaper)).unwrap();
        s.choose_theme(f, None).unwrap();
        assert_eq!(s.look().wallpaper, f.wallpapers[2]);
        let mut look = s.look();
        look.screens.insert("DP-1".into(), "/custom.png".into());
        s.set_look("Custom", &look).unwrap();
        s.choose_theme(f, None).unwrap();
        assert_eq!(s.look(), look);
        s.choose_theme(m, None).unwrap();
        assert!(s.look().wallpaper.is_empty());
    }

    #[test]
    fn a_whole_look_comes_back_in_one_step() {
        let (mut s, _d) = store("whole");
        s.set("hypr:decoration:rounding", json!(4)).unwrap();
        let kept = s.whole();
        s.set("hypr:decoration:rounding", json!(30)).unwrap();
        s.set("shell:island.enable", json!(true)).unwrap();
        let steps = s.past().len();
        s.set_whole("Look a", &kept).unwrap();
        assert_eq!((s.get("hypr:decoration:rounding"), s.is_set("shell:island.enable"), s.past().len()), (json!(4), false, steps + 1));
        s.undo().unwrap();
        assert_eq!((s.get("hypr:decoration:rounding"), s.get("shell:island.enable")), (json!(30), json!(true)));
    }

    #[test]
    fn finds_settings() {
        let (s, _d) = store("search");
        let first = |q: &str| s.search(q).first().map(|s| s.id.clone()).unwrap_or_default();
        assert_eq!(first("corner"), "hypr:decoration:rounding");
        assert_eq!(first("liquid glass"), "hypr:decoration:blur:variant");
        assert_eq!(first("mouse speed"), "hypr:input:sensitivity");
        assert_eq!(first("celsius"), "shell:bar.weather.useUSCS");
        assert!(s.search("").is_empty() && s.search("zzzz").is_empty());
    }

    #[test]
    fn whole_parts_go_through_the_same_history() {
        let (mut s, _d) = store("parts");
        s.adopt_binds();
        let mut b = s.binds().to_vec();
        b[0].keys = "SUPER + X".into();
        s.set_binds("Terminal", &b).unwrap();
        s.set_animations("Bounce", &desk::styles()[2].2).unwrap();
        s.set_rules("Rule for x", &[Rule { app: "x".into(), effects: [("float".into(), json!(true))].into(), ..Default::default() }]).unwrap();
        for _ in 0..3 {
            s.undo().unwrap();
        }
        assert!(s.rules().is_empty() && s.animations().is_empty() && s.binds()[0].keys == "SUPER + Return");
    }
}
