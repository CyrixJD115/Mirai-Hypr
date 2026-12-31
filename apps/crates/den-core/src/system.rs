//! The computer itself: screens, sound, network, power, updates, backups.
//! All of it through the programs that look after these things anyway.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

pub(crate) fn ask(program: &str, args: &[&str]) -> Result<String, String> {
    let out = Command::new(program).args(args).env("LC_ALL", "C.UTF-8").stdin(Stdio::null()).output().map_err(|e| format!("{program}: {e}"))?;
    let text = |b: &[u8]| String::from_utf8_lossy(b).trim().to_owned();
    if out.status.success() {
        return Ok(text(&out.stdout));
    }
    let (err, said) = (text(&out.stderr), text(&out.stdout));
    let words = if err.is_empty() { said } else { err };
    Err(words.lines().last().map_or_else(|| format!("{program} did not work"), str::to_owned))
}

// Screens --------------------------------------------------------------------

/// How a screen shall be. Kept by Den, applied by Hyprland.
#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Screen {
    /// Its plug, such as DP-1.
    pub name: String,
    pub on: bool,
    pub width: u32,
    pub height: u32,
    pub rate: f64,
    pub x: i64,
    pub y: i64,
    pub scale: f64,
    /// Quarter turns, 0 to 3.
    pub turn: u8,
    pub vrr: bool,
    /// Shows the same as this one.
    pub mirror: String,
}

impl Default for Screen {
    fn default() -> Self {
        Self { name: String::new(), on: true, width: 1920, height: 1080, rate: 60.0, x: 0, y: 0, scale: 1.0, turn: 0, vrr: false, mirror: String::new() }
    }
}

impl Screen {
    /// Its size on the desktop.
    pub fn size(&self) -> (f64, f64) {
        let (w, h) = (f64::from(self.width) / self.scale, f64::from(self.height) / self.scale);
        if self.turn % 2 == 1 { (h, w) } else { (w, h) }
    }

    pub fn lua(&self) -> String {
        let q = crate::hypr::quote;
        if !self.on {
            return format!("hl.monitor({{ output = {}, disabled = true }})", q(&self.name));
        }
        let mirror = if self.mirror.is_empty() { String::new() } else { format!(", mirror = {}", q(&self.mirror)) };
        format!("hl.monitor({{ output = {}, mode = \"{}x{}@{:.2}\", position = \"{}x{}\", scale = {}, transform = {}, vrr = {}{mirror} }})", q(&self.name), self.width, self.height, self.rate, self.x, self.y, self.scale, self.turn % 4, u8::from(self.vrr))
    }
}

/// A screen that is plugged in: how it is, its name for people, and what it
/// can do.
#[derive(Clone, PartialEq, Debug)]
pub struct Plugged {
    pub now: Screen,
    pub title: String,
    pub modes: Vec<(u32, u32, f64)>,
}

fn mode(t: &str) -> Option<(u32, u32, f64)> {
    let (size, rate) = t.trim_end_matches("Hz").split_once('@')?;
    let (w, h) = size.split_once('x')?;
    Some((w.parse().ok()?, h.parse().ok()?, rate.parse().ok()?))
}

pub fn read_screens(all: &Value) -> Vec<Plugged> {
    let one = |m: &Value| {
        let text = |k: &str| m[k].as_str().unwrap_or_default();
        let n = |k: &str| m[k].as_f64().unwrap_or(0.0);
        let mut modes: Vec<_> = m["availableModes"].as_array().into_iter().flatten().filter_map(|t| mode(t.as_str()?)).collect();
        modes.sort_by(|a, b| (b.0 * b.1).cmp(&(a.0 * a.1)).then(b.2.total_cmp(&a.2)));
        modes.dedup();
        let id = m["mirrorOf"].as_str().filter(|t| *t != "none").unwrap_or_default();
        let mirror = all.as_array().into_iter().flatten().find(|o| o["id"].to_string() == id || o["name"] == id).and_then(|o| o["name"].as_str()).unwrap_or_default();
        let now = Screen { name: text("name").into(), on: m["disabled"] != true, width: n("width") as u32, height: n("height") as u32, rate: (n("refreshRate") * 100.0).round() / 100.0, x: n("x") as i64, y: n("y") as i64, scale: n("scale").max(0.25), turn: (n("transform") as u8) % 4, vrr: m["vrr"] == true, mirror: mirror.into() };
        let title = [text("make"), text("model")].join(" ");
        Plugged { title: if title.trim().is_empty() { text("description").into() } else { title.trim().into() }, modes, now }
    };
    all.as_array().into_iter().flatten().map(one).filter(|p| !p.now.name.is_empty()).collect()
}

pub fn plugged() -> Vec<Plugged> {
    crate::hypr::json("monitors all").map(|v| read_screens(&v)).unwrap_or_default()
}

/// Put a screen beside the others: touching, and level when it nearly is.
/// Without this there would be gaps the pointer can't cross.
pub fn settle(all: &mut [Screen], moved: usize) {
    let me = all[moved].clone();
    let (w, h) = me.size();
    let (x, y) = (me.x as f64, me.y as f64);
    let mut best: Option<(f64, f64, f64)> = None;
    for (i, o) in all.iter().enumerate().filter(|(_, o)| o.on && o.mirror.is_empty()) {
        if i == moved { continue }
        let ((ox, oy), (ow, oh)) = ((o.x as f64, o.y as f64), o.size());
        let level = |at: f64, size: f64, other: f64, others: f64| {
            let near = [other, other + others - size, other + (others - size) / 2.0].into_iter().min_by(|a, b| (a - at).abs().total_cmp(&(b - at).abs())).unwrap_or(at);
            if (near - at).abs() < 160.0 { near } else { at.clamp(other - size + 80.0, other + others - 80.0) }
        };
        for (nx, ny) in [(ox - w, level(y, h, oy, oh)), (ox + ow, level(y, h, oy, oh)), (level(x, w, ox, ow), oy - h), (level(x, w, ox, ow), oy + oh)] {
            let clear = all.iter().enumerate().all(|(j, a)| {
                let ((ax, ay), (aw, ah)) = ((a.x as f64, a.y as f64), a.size());
                j == moved || !a.on || !a.mirror.is_empty() || nx + w <= ax + 0.5 || ax + aw <= nx + 0.5 || ny + h <= ay + 0.5 || ay + ah <= ny + 0.5
            });
            let far = (nx - x).hypot(ny - y);
            if clear && best.is_none_or(|b| far < b.0) {
                best = Some((far, nx, ny));
            }
        }
    }
    if let Some((_, nx, ny)) = best {
        (all[moved].x, all[moved].y) = (nx.round() as i64, ny.round() as i64);
    }
    // The first corner is 0,0 again.
    let on = || all.iter().filter(|s| s.on);
    let (left, top) = (on().map(|s| s.x).min().unwrap_or(0), on().map(|s| s.y).min().unwrap_or(0));
    for s in all.iter_mut() {
        (s.x, s.y) = (s.x - left, s.y - top);
    }
}

// Sound ----------------------------------------------------------------------

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Where {
    Out,
    In,
    App,
}

impl Where {
    fn word(self) -> &'static str {
        match self { Self::Out => "sink", Self::In => "source", Self::App => "sink-input" }
    }
}

#[derive(Clone, PartialEq, Debug)]
pub struct Sound {
    pub kind: Where,
    /// What pactl calls it.
    pub id: String,
    pub title: String,
    pub volume: f64,
    pub mute: bool,
    pub main: bool,
}

pub fn read_sounds(kind: Where, all: &Value, main: &str) -> Vec<Sound> {
    all.as_array()
        .into_iter()
        .flatten()
        .filter(|s| !s["name"].as_str().unwrap_or_default().ends_with(".monitor"))
        .map(|s| {
            let prop = |k: &str| s["properties"][k].as_str().filter(|t| !t.is_empty());
            let title = if kind == Where::App { prop("application.name").or(prop("media.name")) } else { s["description"].as_str() };
            let loud = s["volume"].as_object().into_iter().flatten().filter_map(|(_, c)| c["value_percent"].as_str()?.trim_end_matches('%').trim().parse::<f64>().ok()).fold(0.0, f64::max);
            let id = if kind == Where::App { s["index"].to_string() } else { s["name"].as_str().unwrap_or_default().to_owned() };
            Sound { main: kind != Where::App && id == main, id, title: title.unwrap_or("Something").to_owned(), volume: loud, mute: s["mute"] == true, kind }
        })
        .collect()
}

pub fn sounds() -> Result<Vec<Sound>, String> {
    let get = |what: &[&str]| -> Result<Value, String> { serde_json::from_str(&ask("pactl", &[&["-f", "json"], what].concat())?).map_err(|e| format!("pactl: {e}")) };
    let info = get(&["info"])?;
    let mut all = vec![];
    for (kind, list, main) in [(Where::Out, "sinks", "default_sink_name"), (Where::In, "sources", "default_source_name"), (Where::App, "sink-inputs", "")] {
        all.extend(read_sounds(kind, &get(&["list", list])?, info[main].as_str().unwrap_or_default()));
    }
    Ok(all)
}

pub fn set_volume(s: &Sound, percent: f64) -> Result<(), String> {
    ask("pactl", &[&format!("set-{}-volume", s.kind.word()), &s.id, &format!("{:.0}%", percent.clamp(0.0, 150.0))]).map(|_| ())
}

pub fn set_mute(s: &Sound, on: bool) -> Result<(), String> {
    ask("pactl", &[&format!("set-{}-mute", s.kind.word()), &s.id, if on { "1" } else { "0" }]).map(|_| ())
}

pub fn set_main(s: &Sound) -> Result<(), String> {
    ask("pactl", &[&format!("set-default-{}", s.kind.word()), &s.id]).map(|_| ())
}

// Network ----------------------------------------------------------------------

#[derive(Clone, PartialEq, Debug, Default)]
pub struct Net {
    pub wifi: bool,
    pub near: Vec<Wifi>,
    pub wires: Vec<(String, String)>,
    pub blue: bool,
    pub things: Vec<Thing>,
}

#[derive(Clone, PartialEq, Debug)]
pub struct Wifi {
    pub name: String,
    pub signal: u8,
    pub locked: bool,
    pub on: bool,
    /// Its password is known already.
    pub known: bool,
}

#[derive(Clone, PartialEq, Debug)]
pub struct Thing {
    pub id: String,
    pub name: String,
    pub on: bool,
    pub paired: bool,
    pub battery: Option<u8>,
}

/// nmcli's short form: `a:b\:c:d`.
fn cells(line: &str) -> Vec<String> {
    let mut out = vec![String::new()];
    let mut chars = line.chars();
    while let Some(c) = chars.next() {
        match c {
            '\\' => out.last_mut().expect("never empty").extend(chars.next()),
            ':' => out.push(String::new()),
            c => out.last_mut().expect("never empty").push(c),
        }
    }
    out
}

pub fn read_wifi(text: &str, known: &str) -> Vec<Wifi> {
    let known: Vec<String> = known.lines().map(|l| cells(l).swap_remove(0)).collect();
    let mut all: Vec<Wifi> = vec![];
    for c in text.lines().map(cells).filter(|c| c.len() >= 4 && !c[1].is_empty()) {
        let w = Wifi { on: c[0] == "*", signal: c[2].parse().unwrap_or(0), locked: !c[3].is_empty() && c[3] != "--", known: known.contains(&c[1]), name: c[1].clone() };
        match all.iter_mut().find(|o| o.name == w.name) {
            Some(o) => (o.on, o.signal) = (o.on || w.on, o.signal.max(w.signal)),
            None => all.push(w),
        }
    }
    all.sort_by_key(|w| (!w.on, !w.known, 100u8.saturating_sub(w.signal)));
    all
}

fn things() -> Vec<Thing> {
    let list = ask("bluetoothctl", &["devices"]).unwrap_or_default();
    let mut all: Vec<Thing> = list
        .lines()
        .filter_map(|l| {
            let (id, name) = l.strip_prefix("Device ")?.split_once(' ')?;
            let info = ask("bluetoothctl", &["info", id]).unwrap_or_default();
            let has = |t: &str| info.contains(t);
            let battery = info.lines().find_map(|l| l.trim().strip_prefix("Battery Percentage:")?.rsplit_once('(')?.1.trim_end_matches(')').parse().ok());
            Some(Thing { id: id.into(), name: name.into(), on: has("Connected: yes"), paired: has("Paired: yes"), battery })
        })
        .collect();
    all.sort_by_key(|t| (!t.on, !t.paired, t.name.clone()));
    all
}

/// `look` searches the air anew, which takes some seconds.
pub fn net(look: bool) -> Net {
    let get = |a: &[&str]| ask("nmcli", a).unwrap_or_default();
    let blue = ask("bluetoothctl", &["show"]).unwrap_or_default().contains("Powered: yes");
    if look && blue {
        let _ = ask("bluetoothctl", &["--timeout", "6", "scan", "on"]);
    }
    let known = get(&["-t", "-f", "NAME,TYPE", "connection", "show"]);
    let wires = get(&["-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"]).lines().map(cells).filter(|c| c.len() > 3 && c[1] == "ethernet" && c[2] != "unavailable").map(|c| (c[0].clone(), c[2].clone())).collect();
    Net {
        wifi: get(&["radio", "wifi"]) == "enabled",
        near: read_wifi(&get(&["-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", if look { "yes" } else { "no" }]), &known),
        wires,
        blue,
        things: if blue { things() } else { vec![] },
    }
}

pub fn wifi_power(on: bool) -> Result<(), String> {
    ask("nmcli", &["radio", "wifi", if on { "on" } else { "off" }]).map(|_| ())
}

/// The password goes in by the back door: a command line can be read by all.
pub fn wifi_join(w: &Wifi, password: &str) -> Result<(), String> {
    if w.on {
        return ask("nmcli", &["connection", "down", "id", &w.name]).map(|_| ());
    }
    if w.known && password.is_empty() {
        return ask("nmcli", &["connection", "up", "id", &w.name]).map(|_| ());
    }
    let mut child = Command::new("nmcli").args(["--ask", "device", "wifi", "connect", &w.name]).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::piped()).spawn().map_err(|e| format!("nmcli: {e}"))?;
    child.stdin.take().ok_or("no way in")?.write_all(format!("{password}\n").as_bytes()).map_err(|e| e.to_string())?;
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    if out.status.success() { Ok(()) } else { Err(format!("{} did not let you in; is the password right?", w.name)) }
}

pub fn blue_power(on: bool) -> Result<(), String> {
    ask("bluetoothctl", &["power", if on { "on" } else { "off" }]).map(|_| ())
}

pub fn blue_join(t: &Thing) -> Result<(), String> {
    if t.on {
        return ask("bluetoothctl", &["disconnect", &t.id]).map(|_| ());
    }
    if !t.paired {
        ask("bluetoothctl", &["--timeout", "25", "pair", &t.id])?;
        ask("bluetoothctl", &["trust", &t.id])?;
    }
    ask("bluetoothctl", &["--timeout", "15", "connect", &t.id]).map(|_| ())
}

// Power ------------------------------------------------------------------------

#[derive(Clone, PartialEq, Debug, Default)]
pub struct Power {
    pub profile: String,
    pub profiles: Vec<String>,
    pub light: Option<f64>,
    pub battery: Option<Battery>,
}

#[derive(Clone, PartialEq, Debug)]
pub struct Battery {
    pub charge: f64,
    pub state: String,
    /// What is left of what it held when it was new, in percent.
    pub health: Option<f64>,
    pub cycles: u32,
    pub watts: f64,
    pub hours: Option<f64>,
}

pub fn read_battery(dir: &Path) -> Option<Battery> {
    let text = |f: &str| std::fs::read_to_string(dir.join(f)).ok().map(|t| t.trim().to_owned());
    let n = |f: &str| text(f)?.parse::<f64>().ok();
    let either = |a: &str, b: &str| n(a).or_else(|| n(b));
    let (full, now) = (either("energy_full", "charge_full"), either("energy_now", "charge_now"));
    let design = either("energy_full_design", "charge_full_design").filter(|d| *d > 0.0);
    let flow = either("power_now", "current_now").unwrap_or(0.0);
    let watts = n("power_now").unwrap_or_else(|| flow * n("voltage_now").unwrap_or(0.0) / 1e6) / 1e6;
    let state = text("status")?;
    let hours = (flow > 1.0).then(|| match state.as_str() { "Discharging" => now.map(|x| x / flow), "Charging" => full.zip(now).map(|(f, x)| (f - x) / flow), _ => None }).flatten();
    Some(Battery { charge: n("capacity")?, state, health: full.zip(design).map(|(f, d)| (f / d * 100.0).min(100.0)), cycles: n("cycle_count").unwrap_or(0.0) as u32, watts, hours })
}

pub fn power() -> Power {
    let list = ask("powerprofilesctl", &["list"]).unwrap_or_default();
    let profiles: Vec<String> = ["power-saver", "balanced", "performance"].iter().filter(|p| list.contains(&format!("{p}:"))).map(|p| (*p).to_owned()).collect();
    let light = ask("brightnessctl", &["-m", "-c", "backlight"]).ok().and_then(|t| t.split(',').nth(3)?.trim_end_matches('%').parse().ok());
    let battery = std::fs::read_dir("/sys/class/power_supply").into_iter().flatten().flatten().map(|e| e.path()).find(|p| p.file_name().is_some_and(|n| n.to_string_lossy().starts_with("BAT"))).and_then(|p| read_battery(&p));
    Power { profile: ask("powerprofilesctl", &["get"]).unwrap_or_default(), profiles, light, battery }
}

pub fn set_profile(p: &str) -> Result<(), String> {
    ask("powerprofilesctl", &["set", p]).map(|_| ())
}

pub fn set_light(percent: f64) -> Result<(), String> {
    ask("brightnessctl", &["-q", "-c", "backlight", "set", &format!("{:.0}%", percent.clamp(1.0, 100.0))]).map(|_| ())
}

// Updates ------------------------------------------------------------------------

#[derive(Clone, PartialEq, Debug, Default)]
pub struct Update {
    pub name: String,
    pub from: String,
    pub to: String,
    pub source: &'static str,
}

pub fn read_updates(text: &str, source: &'static str) -> Vec<Update> {
    // "name 1.0-1 -> 1.1-1"
    text.lines().filter_map(|l| { let p: Vec<&str> = l.split_whitespace().collect(); (p.len() >= 4 && p[2] == "->").then(|| Update { name: p[0].into(), from: p[1].into(), to: p[3].into(), source }) }).collect()
}

pub fn updates() -> Vec<Update> {
    let mut all = read_updates(&ask("checkupdates", &["--nocolor"]).unwrap_or_default(), "Arch");
    all.extend(read_updates(&ask("yay", &["-Qua", "--color=never"]).unwrap_or_default(), "AUR"));
    let flat = ask("flatpak", &["remote-ls", "--updates", "--columns=name,version"]).unwrap_or_default();
    all.extend(flat.lines().filter(|l| !l.trim().is_empty()).map(|l| { let (n, v) = l.split_once('\t').unwrap_or((l, "")); Update { name: n.into(), from: String::new(), to: v.into(), source: "Flatpak" } }));
    all
}

/// Those after which the computer should start anew.
pub fn wants_restart(all: &[Update]) -> bool {
    all.iter().any(|u| u.source == "Arch" && (u.name.starts_with("linux") && !u.name.contains("firmware") && !u.name.contains("headers") && !u.name.contains("api") || ["systemd", "glibc", "hyprland", "mesa"].contains(&u.name.as_str()) || u.name.starts_with("nvidia")))
}

// Backups --------------------------------------------------------------------------

/// What makes the desktop yours, below ~/.config. The two-factor vault is
/// elsewhere, and stays out on purpose.
const KEPT: [&str; 2] = ["furarchy", "hypr"];
const KEEP: usize = 20;

pub fn backup_dir() -> PathBuf {
    std::env::var_os("HOME").map(PathBuf::from).unwrap_or_default().join("Backups/den")
}

/// Name, bytes; the newest first.
pub fn backups(dir: &Path) -> Vec<(String, u64)> {
    let mut all: Vec<(String, u64)> = std::fs::read_dir(dir).into_iter().flatten().flatten().filter_map(|e| Some((e.file_name().to_str()?.strip_suffix(".tar.zst")?.to_owned(), e.metadata().ok()?.len()))).collect();
    all.sort_by(|a, b| b.0.cmp(&a.0));
    all
}

/// What a backup's name says: when it was made, in minutes on the wall, and why.
pub fn read_backup(name: &str) -> (Option<i64>, &'static str) {
    let why = [("-daily", "Every day"), ("-mine", "By you"), ("-before-update", "Before an update"), ("-before-restore", "Before another was put back")];
    let why = why.into_iter().find(|(end, _)| name.ends_with(end)).map_or("", |w| w.1);
    let at = name.get(..15).filter(|_| name.is_ascii()).and_then(|t| {
        let when = crate::when::When::read(&format!("{} {}:{}", &t[..10], &t[11..13], &t[13..15])).ok()?;
        if let crate::when::When::Once(at) = when { Some(at) } else { None }
    });
    (at, why)
}

fn is_backup(name: &str) -> bool {
    name.len() < 80 && !name.starts_with(['.', '-']) && name.bytes().all(|b| b.is_ascii_alphanumeric() || b"-_".contains(&b))
}

/// `why` becomes part of the name: `2026-12-25-1530-daily`.
pub fn back_up(config: &Path, dir: &Path, why: &str) -> Result<String, String> {
    std::fs::create_dir_all(dir).map_err(|e| format!("{}: {e}", dir.display()))?;
    let now = ask("date", &["+%Y-%m-%d-%H%M%S"])?;
    // Two in one second: the second must never take the first one's place.
    let base = (1..).map(|n| if n == 1 { format!("{now}-{why}") } else { format!("{now}-{n}-{why}") }).find(|b| !dir.join(format!("{b}.tar.zst")).exists()).expect("endless");
    if !is_backup(&base) {
        return Err("a backup's name has only letters, numbers and -".into());
    }
    let (part, whole) = (dir.join(format!(".{base}.part")), dir.join(format!("{base}.tar.zst")));
    let there: Vec<&str> = KEPT.into_iter().filter(|k| config.join(k).exists()).collect();
    let (c, p) = (config.to_string_lossy(), part.to_string_lossy());
    let made = ask("tar", &[&["--zstd", "-C", &c, "-cf", &p, "--"], &there[..]].concat()).and_then(|_| std::fs::rename(&part, &whole).map_err(|e| e.to_string()));
    if let Err(e) = made {
        let _ = std::fs::remove_file(&part);
        return Err(format!("the backup was not made: {e}"));
    }
    // Only the ones Den made by itself grow old.
    for (old, _) in backups(dir).iter().filter(|(n, _)| n.ends_with("-daily")).skip(KEEP) {
        let _ = std::fs::remove_file(dir.join(format!("{old}.tar.zst")));
    }
    Ok(base)
}

/// Put one back. What is there now is backed up first, and only makes room
/// once everything has been unpacked.
pub fn restore(config: &Path, dir: &Path, name: &str) -> Result<(), String> {
    if !is_backup(name) {
        return Err("that is not a backup's name".into());
    }
    let file = dir.join(format!("{name}.tar.zst"));
    if !file.is_file() {
        return Err(format!("there is no backup '{name}'"));
    }
    back_up(config, dir, "before-restore")?;
    let work = config.join(format!(".den-restore-{}", std::process::id()));
    std::fs::create_dir_all(&work).map_err(|e| e.to_string())?;
    let (f, w) = (file.to_string_lossy(), work.to_string_lossy());
    let result = ask("tar", &["--zstd", "-C", &w, "-xf", &f]).and_then(|_| {
        for k in KEPT.iter().filter(|k| work.join(k).is_dir()) {
            let (now, old) = (config.join(k), work.join(format!("{k}.old")));
            let say = |e: std::io::Error| format!("{k}: {e}");
            if now.exists() {
                std::fs::rename(&now, &old).map_err(say)?;
            }
            if let Err(e) = std::fs::rename(work.join(k), &now) {
                let _ = std::fs::rename(&old, &now);
                return Err(say(e));
            }
        }
        Ok(())
    });
    let _ = std::fs::remove_dir_all(&work);
    result
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn screens_stand_side_by_side() {
        let s = |name: &str, x, y| Screen { name: name.into(), x, y, ..Default::default() };
        let mut all = vec![s("A", 0, 0), s("B", 1920, 0), s("C", 700, 1500)];
        settle(&mut all, 2);
        assert_eq!((all[2].x, all[2].y), (700, 1080));
        // Dropped on top of another, it goes to the nearest free side.
        (all[1].x, all[1].y) = (300, 40);
        settle(&mut all, 1);
        for (i, a) in all.iter().enumerate() {
            for b in &all[i + 1..] {
                let ((aw, ah), (bw, bh)) = (a.size(), b.size());
                assert!(a.x as f64 + aw <= b.x as f64 || b.x as f64 + bw <= a.x as f64 || a.y as f64 + ah <= b.y as f64 || b.y as f64 + bh <= a.y as f64, "{a:?} {b:?}");
            }
        }
        assert_eq!((all.iter().map(|s| s.x).min(), all.iter().map(|s| s.y).min()), (Some(0), Some(0)));
        assert_eq!(s("A\"", 0, 0).lua(), r#"hl.monitor({ output = "A\"", mode = "1920x1080@60.00", position = "0x0", scale = 1, transform = 0, vrr = 0 })"#);
    }

    #[test]
    fn reads_what_programs_say() {
        let w = read_wifi("*:My\\:Net:80:WPA2\n :Other:50:\n :My\\:Net:90:WPA2\n ::10:WPA2\n", "My\\:Net:802-11-wireless\n");
        assert_eq!((w.len(), w[0].name.as_str(), w[0].on, w[0].signal, w[0].known, w[1].locked), (2, "My:Net", true, 90, true, false));
        let s = json!([{ "name": "a", "description": "Speakers", "mute": false, "volume": { "l": { "value_percent": "40%" }, "r": { "value_percent": "55%" } } }, { "name": "a.monitor" }]);
        let s = read_sounds(Where::Out, &s, "a");
        assert_eq!((s.len(), s[0].volume, s[0].main), (1, 55.0, true));
        let u = read_updates("linux 7.3-1 -> 7.4-1\nerror: nonsense\n", "Arch");
        assert!(u.len() == 1 && wants_restart(&u) && !wants_restart(&read_updates("vim 1 -> 2", "Arch")));
        assert_eq!(mode("1920x1080@144.00Hz"), Some((1920, 1080, 144.0)));
    }

    /// Only looks: cargo test -- --ignored
    #[test]
    #[ignore = "needs a desktop"]
    fn this_computer() {
        let s = sounds().unwrap();
        assert!(s.iter().any(|s| s.kind == Where::Out && s.main), "{s:?}");
        println!("{} sounds, {} screens, {} things, {} updates", s.len(), plugged().len(), net(false).things.len(), updates().iter().filter(|u| u.source == "Arch").count());
        assert!(plugged().iter().all(|p| !p.modes.is_empty() && p.modes.iter().any(|m| (m.0, m.1) == (p.now.width, p.now.height))));
    }

    #[test]
    fn names_of_backups() {
        let now = 20_815 * 24 * 60; // 2026-12-28 00:00
        let said = |n: &str| { let (at, why) = read_backup(n); (at.map(|t| crate::when::said(t, now)), why) };
        assert_eq!(said("2026-12-28-153012-daily"), (Some("today 15:30".into()), "Every day"));
        assert_eq!(said("2026-12-27-0901-2-before-restore"), (Some("yesterday 09:01".into()), "Before another was put back"));
        assert_eq!((said("mine"), said("not a date at all"), said("2026-99-28-153012-mine")), ((None, ""), (None, ""), (None, "By you")));
    }

    #[test]
    fn backups_come_back() {
        let d = std::env::temp_dir().join(format!("den-backup-{}", std::process::id()));
        let (config, dir) = (d.join("config"), d.join("backups"));
        std::fs::create_dir_all(config.join("hypr")).unwrap();
        std::fs::create_dir_all(config.join("furarchy")).unwrap();
        std::fs::write(config.join("hypr/a"), "one").unwrap();
        std::fs::write(config.join("other"), "stays").unwrap();
        let name = back_up(&config, &dir, "mine").unwrap();
        std::fs::write(config.join("hypr/a"), "two").unwrap();
        std::fs::write(config.join("hypr/b"), "new").unwrap();
        restore(&config, &dir, &name).unwrap();
        assert_eq!(std::fs::read_to_string(config.join("hypr/a")).unwrap(), "one");
        assert!(!config.join("hypr/b").exists() && config.join("other").exists());
        assert_eq!(backups(&dir).len(), 2, "what was there before is kept too");
        // And back again at once, in the same second.
        let undo = backups(&dir).into_iter().find(|b| b.0.ends_with("before-restore")).unwrap().0;
        restore(&config, &dir, &undo).unwrap();
        assert_eq!(std::fs::read_to_string(config.join("hypr/a")).unwrap(), "two");
        assert!(config.join("hypr/b").exists());
        restore(&config, &dir, &name).unwrap();
        assert_eq!(backups(&dir).len(), 4);
        assert!(restore(&config, &dir, "../x").is_err() && restore(&config, &dir, "nope").is_err());
        assert_eq!(std::fs::read_to_string(config.join("hypr/a")).unwrap(), "one", "a missing backup changes nothing");
        assert_eq!(std::fs::read_dir(&config).unwrap().count(), 3, "nothing left lying about");
        std::fs::remove_dir_all(&d).unwrap();
    }
}
