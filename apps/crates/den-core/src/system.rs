//! The computer itself: screens, sound, network, power, updates, backups.
//! All of it through the programs that look after these things anyway.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::cell::Cell;
use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Output, Stdio};
use std::sync::mpsc;
use std::time::Duration;

type Stop<'a> = dyn Fn() -> bool + Sync + 'a;

thread_local! {
    static STOP: Cell<Option<&'static Stop<'static>>> = const { Cell::new(None) };
}

fn with<R>(stop: Option<&'static Stop<'static>>, work: impl FnOnce() -> R) -> R {
    struct Before(Option<&'static Stop<'static>>);
    impl Drop for Before {
        fn drop(&mut self) {
            STOP.set(self.0);
        }
    }
    let _before = Before(STOP.replace(stop));
    work()
}

/// Every program that `work` starts from here is ended as soon as `stop` says so.
/// Nobody shall wait for a network that is not wanted any more.
pub fn until<R>(stop: &Stop, work: impl FnOnce() -> R) -> R {
    // SAFETY: only this file looks at it, and only while `work` runs: `with` takes it away again, also in a panic.
    with(Some(unsafe { std::mem::transmute::<&Stop, &'static Stop<'static>>(stop) }), work)
}

/// Two things at once. What ends this thread's programs ends those of the other as well.
fn both<A, B: Send>(a: impl FnOnce() -> A, b: impl FnOnce() -> B + Send) -> (A, B) {
    let stop = STOP.get();
    std::thread::scope(|s| {
        let other = s.spawn(move || with(stop, b));
        (a(), other.join().unwrap_or_else(|e| std::panic::resume_unwind(e)))
    })
}

/// Runs a program to its end, or until somebody stops it. `line` hears what it says meanwhile.
pub(crate) fn talk(c: &mut Command, input: Option<&[u8]>, line: &mut dyn FnMut(&str)) -> std::io::Result<Output> {
    let stop = STOP.get();
    if stop.is_some() {
        // A group of its own, so that what it started ends with it.
        c.process_group(0);
    }
    let mut child = c.stdin(if input.is_some() { Stdio::piped() } else { Stdio::null() }).stdout(Stdio::piped()).stderr(Stdio::piped()).spawn()?;
    if let (Some(mut to), Some(words)) = (child.stdin.take(), input) {
        // One that has ended already does not want to hear it.
        let _ = to.write_all(words);
    }
    let (says, hear) = mpsc::channel();
    let (mut out, mut err) = (child.stdout.take(), child.stderr.take());
    let also = says.clone();
    std::thread::spawn(move || {
        for l in out.take().map(BufReader::new).into_iter().flat_map(|r| r.split(b'\n')).map_while(Result::ok) {
            let _ = says.send((false, l));
        }
    });
    std::thread::spawn(move || {
        let mut all = vec![];
        let _ = err.as_mut().map(|e| e.read_to_end(&mut all));
        let _ = also.send((true, all));
    });
    let (mut stdout, mut stderr) = (vec![], vec![]);
    loop {
        // Before each line, too: one that talks all the time would never be asked to stop.
        if stop.is_some_and(|stop| stop()) {
            let end = |signal| {
                // SAFETY: the group is that of our own child, which nobody has waited for yet.
                unsafe { libc::kill(-(child.id() as i32), signal) };
            };
            end(libc::SIGTERM);
            std::thread::sleep(Duration::from_millis(100));
            end(libc::SIGKILL); // for one that does not listen
            let _ = child.wait();
            return Err(std::io::Error::new(std::io::ErrorKind::Interrupted, "stopped"));
        }
        match hear.recv_timeout(Duration::from_millis(50)) {
            Ok((true, all)) => stderr = all,
            Ok((false, l)) => {
                line(&String::from_utf8_lossy(&l));
                stdout.extend(l);
                stdout.push(b'\n');
            }
            Err(mpsc::RecvTimeoutError::Disconnected) => return Ok(Output { status: child.wait()?, stdout, stderr }),
            Err(_) => {}
        }
    }
}

pub(crate) fn gone(program: &str, e: &std::io::Error) -> String {
    if e.kind() == std::io::ErrorKind::NotFound { format!("{program} is not installed") } else { format!("{program}: {e}") }
}

/// What it said, or what it complained of.
pub(crate) fn heard(program: &str, out: &Output) -> Result<String, String> {
    let text = |b: &[u8]| String::from_utf8_lossy(b).trim().to_owned();
    if out.status.success() {
        return Ok(text(&out.stdout));
    }
    let (err, said) = (text(&out.stderr), text(&out.stdout));
    let words = if err.is_empty() { said } else { err };
    Err(words.lines().last().map_or_else(|| format!("{program} did not work"), str::to_owned))
}

pub(crate) fn ask(program: &str, args: &[&str]) -> Result<String, String> {
    let out = talk(Command::new(program).args(args).env("LC_ALL", "C.UTF-8"), None, &mut |_| {}).map_err(|e| gone(program, &e))?;
    heard(program, &out)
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
        // One that was never on has no size yet.
        let mode = if self.width == 0 || self.height == 0 { "preferred".into() } else { format!("{}x{}@{:.2}", self.width, self.height, self.rate) };
        // Hyprland adds to what it was told before, so what is not so is said as well.
        format!("hl.monitor({{ output = {}, disabled = false, mode = \"{mode}\", position = \"{}x{}\", scale = {}, transform = {}, vrr = {}, mirror = {} }})", q(&self.name), self.x, self.y, self.scale, self.turn % 4, u8::from(self.vrr), q(&self.mirror))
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

/// Two screens that the pointer can cross between.
fn touch(a: &Screen, b: &Screen) -> bool {
    let ((ax, ay), (aw, ah)) = ((a.x as f64, a.y as f64), a.size());
    let ((bx, by), (bw, bh)) = ((b.x as f64, b.y as f64), b.size());
    let near = |p: f64, q: f64| (p - q).abs() <= 1.0;
    let along = |p: f64, pl: f64, q: f64, ql: f64| (p + pl).min(q + ql) - p.max(q) > 1.0;
    (near(ax + aw, bx) || near(bx + bw, ax)) && along(ay, ah, by, bh) || (near(ay + ah, by) || near(by + bh, ay)) && along(ax, aw, bx, bw)
}

/// To the nearest free side of one of those `beside`, and level when it nearly is.
fn place(all: &mut [Screen], moved: usize, beside: &[bool]) {
    let (w, h) = all[moved].size();
    let (x, y) = (all[moved].x as f64, all[moved].y as f64);
    let mut best: Option<(f64, f64, f64)> = None;
    for (i, o) in all.iter().enumerate().filter(|(i, o)| beside[*i] && o.on && o.mirror.is_empty()) {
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
}

/// Put a screen beside the others: touching, and level when it nearly is. Those
/// it leaves alone move up. Without this there would be gaps the pointer can't cross.
pub fn settle(all: &mut [Screen], moved: usize) {
    let own = |s: &Screen| s.on && s.mirror.is_empty();
    if own(&all[moved]) {
        place(all, moved, &vec![true; all.len()]);
    }
    for _ in 0..all.len() {
        // All that can be reached from the one that was moved, or from the first.
        let mut here = vec![false; all.len()];
        let mut next: Vec<usize> = Some(moved).filter(|i| own(&all[*i])).or_else(|| all.iter().position(own)).into_iter().collect();
        while let Some(i) = next.pop() {
            here[i] = true;
            next.extend((0..all.len()).filter(|j| !here[*j] && own(&all[*j]) && touch(&all[i], &all[*j])));
        }
        let Some(lost) = (0..all.len()).find(|i| !here[*i] && own(&all[*i])) else { break };
        place(all, lost, &here);
    }
    // The first corner is 0,0 again.
    let on = || all.iter().filter(|s| own(s));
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
    /// Which plug it is, or what a program plays.
    pub about: String,
    pub volume: f64,
    pub mute: bool,
    pub main: bool,
    /// A program that is not paused.
    pub plays: bool,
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
            let title = title.unwrap_or("Something").to_owned();
            let port = s["ports"].as_array().into_iter().flatten().find(|p| p["name"] == s["active_port"]).and_then(|p| p["description"].as_str());
            let about = if kind == Where::App { prop("media.name") } else { port }.filter(|a| !title.contains(a)).unwrap_or_default().to_owned();
            Sound { main: kind != Where::App && id == main, id, title, about, volume: loud, mute: s["mute"] == true, plays: kind == Where::App && s["corked"] != true, kind }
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

/// How loud a piece of sound is to the ear, 0 to 1: 48 dB below the loudest is silence.
fn loudness(samples: &[u8]) -> f64 {
    let most = samples.as_chunks::<2>().0.iter().map(|b| i16::from_le_bytes(*b).unsigned_abs()).max().unwrap_or(0);
    if most == 0 { 0.0 } else { (1.0 + (f64::from(most) / 32768.0).log10() * 20.0 / 48.0).clamp(0.0, 1.0) }
}

/// Hears an output, some 25 times a second, until `heard` answers that it is
/// enough. It keeps the sound awake, so ask for it only while something plays.
pub fn listen(output: &str, heard: &mut dyn FnMut(f64) -> bool) -> Result<(), String> {
    const RATE: usize = 8000;
    let mut c = Command::new("parec");
    c.args([&format!("--device={output}.monitor"), "--raw", "--format=s16le", &format!("--rate={RATE}"), "--channels=1", "--latency-msec=40", "--client-name=Mirai Den", "--stream-name=Level"]);
    let mut child = c.stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().map_err(|e| gone("parec", &e))?;
    let (says, hear) = mpsc::sync_channel(4);
    let mut from = child.stdout.take().ok_or("parec says nothing")?;
    std::thread::spawn(move || {
        let mut piece = [0u8; RATE / 25 * 2];
        while from.read_exact(&mut piece).is_ok() && says.send(loudness(&piece)).is_ok() {}
    });
    loop {
        // Nothing at all comes while the output sleeps.
        let level = match hear.recv_timeout(Duration::from_millis(200)) {
            Ok(level) => level,
            Err(mpsc::RecvTimeoutError::Timeout) => 0.0,
            Err(mpsc::RecvTimeoutError::Disconnected) => break,
        };
        if !heard(level) {
            break;
        }
    }
    let _ = child.kill();
    let _ = child.wait();
    Ok(())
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

fn read_known(text: &str) -> Vec<String> {
    text.lines().map(|l| cells(l).swap_remove(0)).collect()
}

pub fn read_wifi(text: &str, known: &str) -> Vec<Wifi> {
    let known = read_known(known);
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

/// Wi-Fi and cables.
#[derive(Clone, PartialEq, Debug, Default)]
pub struct Air {
    /// This computer has Wi-Fi at all.
    pub here: bool,
    pub on: bool,
    pub near: Vec<Wifi>,
    /// The plug, and how it stands with it.
    pub wires: Vec<(String, String)>,
}

fn known() -> String {
    ask("nmcli", &["-t", "-f", "NAME,TYPE", "connection", "show"]).unwrap_or_default()
}

/// `look` searches the air anew, which takes some seconds.
pub fn air(look: bool) -> Result<Air, String> {
    let get = |a: &[&str]| ask("nmcli", a).unwrap_or_default();
    // The one that says whether anything answers.
    let devices: Vec<Vec<String>> = ask("nmcli", &["-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"])?.lines().map(cells).filter(|c| c.len() > 3).collect();
    let here = devices.iter().any(|c| c[1] == "wifi");
    let on = here && get(&["radio", "wifi"]) == "enabled";
    let near = if on { read_wifi(&get(&["-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", if look { "yes" } else { "no" }]), &known()) } else { vec![] };
    Ok(Air { here, on, near, wires: devices.into_iter().filter(|c| c[1] == "ethernet" && c[2] != "unavailable").map(|mut c| (c.swap_remove(0), c.swap_remove(2))).collect() })
}

#[derive(Clone, PartialEq, Debug, Default)]
pub struct Blue {
    /// This computer has Bluetooth at all.
    pub here: bool,
    pub on: bool,
    pub things: Vec<Thing>,
}

/// `look` searches for new ones as well, which takes six seconds.
pub fn blue(look: bool) -> Result<Blue, String> {
    let state = ask("bluetoothctl", &["show"]).or_else(|e| if e.contains("not installed") { Err(e) } else { Ok(String::new()) })?;
    let (here, on) = (state.contains("Powered:"), state.contains("Powered: yes"));
    if look && on {
        let _ = ask("bluetoothctl", &["--timeout", "6", "scan", "on"]);
    }
    Ok(Blue { here, on, things: if on { things() } else { vec![] } })
}

/// Both of them.
pub fn net(look: bool) -> Net {
    let (air, blue) = both(|| air(look).unwrap_or_default(), || blue(look).unwrap_or_default());
    Net { wifi: air.on, near: air.near, wires: air.wires, blue: blue.on, things: blue.things }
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
        return ask("nmcli", &["connection", "up", "id", &w.name]).map(|_| ()).map_err(|e| {
            // It would go on trying.
            with(None, || ask("nmcli", &["connection", "down", "id", &w.name])).ok();
            refused(&w.name, &e)
        });
    }
    let new = !read_known(&known()).contains(&w.name);
    let mut c = Command::new("nmcli");
    let out = talk(c.args(["--ask", "device", "wifi", "connect", &w.name]).env("LC_ALL", "C.UTF-8"), Some(format!("{password}\n").as_bytes()), &mut |_| {});
    out.map_err(|e| gone("nmcli", &e)).and_then(|o| heard("nmcli", &o)).map(|_| ()).map_err(|e| {
        // It keeps what it could not join, and would say next time that it knows the password.
        with(None, || if new && read_known(&known()).contains(&w.name) { ask("nmcli", &["connection", "delete", "id", &w.name]).ok(); });
        refused(&w.name, &e)
    })
}

fn refused(name: &str, why: &str) -> String {
    let why = why.trim_start_matches("Error: ");
    // In the words of nmcli: "Secrets were required, but not provided", "802.1X supplicant took too long".
    if ["ecrets", "802.1", "802-11-wireless-security", "assword"].iter().any(|w| why.contains(w)) { format!("{name} did not let you in; is the password right?") } else { format!("{name}: {why}") }
}

pub fn blue_power(on: bool) -> Result<(), String> {
    ask("bluetoothctl", &["power", if on { "on" } else { "off" }]).map(|_| ())
}

pub fn blue_join(t: &Thing) -> Result<(), String> {
    if t.on {
        return ask("bluetoothctl", &["disconnect", &t.id]).map(|_| ());
    }
    if !t.paired {
        ask("bluetoothctl", &["--timeout", "25", "pair", &t.id]).map_err(|e| format!("{} was not paired: {e}", t.name))?;
        ask("bluetoothctl", &["trust", &t.id])?;
    }
    ask("bluetoothctl", &["--timeout", "15", "connect", &t.id]).map(|_| ()).map_err(|e| if e.contains("Failed to connect") || e.contains("not available") { format!("{} does not answer. Is it switched on, and near?", t.name) } else { format!("{}: {e}", t.name) })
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

const PROFILES: [&str; 3] = ["power-saver", "balanced", "performance"];

/// What `busctl` says: first the one in use, then all of them.
fn read_profiles(text: &str) -> Option<(String, Vec<String>)> {
    let mut lines = text.lines().map_while(|l| serde_json::from_str::<Value>(l).ok());
    let now = lines.next()?["data"].as_str()?.to_owned();
    let all = lines.next()?;
    let has = |p: &str| all["data"].as_array().into_iter().flatten().any(|o| o["Profile"]["data"] == p);
    Some((now, PROFILES.iter().filter(|p| has(p)).map(|p| (*p).to_owned()).collect()))
}

/// What `powerprofilesctl list` says, with a star before the one in use.
fn list_profiles(text: &str) -> (String, Vec<String>) {
    let line = |p: &str| text.lines().find(|l| l.trim_start_matches(['*', ' ']) == format!("{p}:"));
    let now = PROFILES.iter().find(|p| line(p).is_some_and(|l| l.trim_start().starts_with('*')));
    (now.map(|p| (*p).to_owned()).unwrap_or_default(), PROFILES.iter().filter(|p| line(p).is_some()).map(|p| (*p).to_owned()).collect())
}

/// `powerprofilesctl` starts Python for every answer, a quarter of a second of
/// work. This is asked every few seconds, so its service is asked directly.
fn profiles() -> (String, Vec<String>) {
    const NAME: &str = "org.freedesktop.UPower.PowerProfiles";
    let said = ask("busctl", &["--system", "--json=short", "get-property", NAME, "/org/freedesktop/UPower/PowerProfiles", NAME, "ActiveProfile", "Profiles"]);
    said.ok().and_then(|t| read_profiles(&t)).unwrap_or_else(|| list_profiles(&ask("powerprofilesctl", &["list"]).unwrap_or_default()))
}

pub fn power() -> Power {
    let (profile, profiles) = profiles();
    let light = ask("brightnessctl", &["-m", "-c", "backlight"]).ok().and_then(|t| t.split(',').nth(3)?.trim_end_matches('%').parse().ok());
    Power { profile, profiles, light, battery: crate::machine::battery().and_then(|p| read_battery(&p)) }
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

/// Where updates come from, the program that knows of them, and its package.
pub const SOURCES: [(&str, &str, &str); 3] = [("Arch", "checkupdates", "pacman-contrib"), ("AUR", "yay", "yay"), ("Flatpak", "flatpak", "flatpak")];

/// What is new in one of them. Asking the network takes some seconds.
pub fn updates_of(source: &str) -> Result<Vec<Update>, String> {
    let get = |program: &str, args: &[&str]| talk(Command::new(program).args(args).env("LC_ALL", "C.UTF-8"), None, &mut |_| {}).map_err(|e| gone(program, &e));
    match source {
        "Arch" => {
            let out = get("checkupdates", &["--nocolor"])?;
            // It ends with 2 when there is nothing new.
            if out.status.code() == Some(2) { Ok(vec![]) } else { heard("checkupdates", &out).map(|t| read_updates(&t, "Arch")) }
        }
        "AUR" => {
            let out = get("yay", &["-Qua", "--color=never"])?;
            // Nothing new is a failure for it as well, but then it has nothing to complain of.
            let wrong = String::from_utf8_lossy(&out.stderr).to_lowercase();
            if !out.status.success() && ["error", "failed", "lookup"].iter().any(|w| wrong.contains(w)) { return Err(heard("yay", &out).unwrap_err()) }
            Ok(read_updates(&String::from_utf8_lossy(&out.stdout), "AUR"))
        }
        "Flatpak" => {
            let flat = heard("flatpak", &get("flatpak", &["remote-ls", "--updates", "--columns=name,version"])?)?;
            Ok(flat.lines().filter(|l| !l.trim().is_empty()).map(|l| { let (n, v) = l.split_once('\t').unwrap_or((l, "")); Update { name: n.trim().into(), from: String::new(), to: v.trim().into(), source: "Flatpak" } }).collect())
        }
        _ => Err(format!("nothing comes from {source}")),
    }
}

pub fn updates() -> Vec<Update> {
    SOURCES.iter().flat_map(|s| updates_of(s.0).unwrap_or_default()).collect()
}

/// Everything at once: some packages without the others would break Arch.
const UPDATE: &str = "if command -v yay >/dev/null; then yay -Syu; else sudo pacman -Syu; fi; command -v flatpak >/dev/null && flatpak update; echo; read -rp 'Done. Press Enter to close.'";

/// Keeps how the desktop is now, then opens the terminal, where it is seen what
/// happens and the password is given.
pub fn update(mut terminal: Command) -> Result<Child, String> {
    back_up(&crate::config_dir(), &backup_dir(), "before-update")?;
    let name = terminal.get_program().to_string_lossy().into_owned();
    terminal.args(["-e", "bash", "-c", UPDATE]).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(|e| gone(&name, &e))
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
        assert_eq!(s("A\"", 0, 0).lua(), r#"hl.monitor({ output = "A\"", disabled = false, mode = "1920x1080@60.00", position = "0x0", scale = 1, transform = 0, vrr = 0, mirror = "" })"#);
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

    #[test]
    fn hears_how_loud_it_is() {
        let piece = |v: i16| [v.to_le_bytes(), (-v / 2).to_le_bytes()].concat();
        assert_eq!((loudness(&piece(0)), loudness(&piece(i16::MIN + 1)).round(), loudness(&[])), (0.0, 1.0, 0.0));
        assert!((loudness(&piece(16384)) - 0.8746).abs() < 0.001 && loudness(&piece(1)) == 0.0);
    }

    #[test]
    fn reads_the_profiles() {
        let bus = r#"{"type":"s","data":"balanced"}
{"type":"aa{sv}","data":[{"Profile":{"type":"s","data":"power-saver"}},{"Profile":{"type":"s","data":"balanced"}}]}"#;
        assert_eq!(read_profiles(bus), Some(("balanced".into(), vec!["power-saver".into(), "balanced".into()])));
        assert_eq!(read_profiles("Failed to get property"), None);
        let list = "  performance:\n    CpuDriver:\tintel_pstate\n    Degraded:   no\n\n* balanced:\n    CpuDriver:\tintel_pstate\n\n  power-saver:\n";
        assert_eq!(list_profiles(list), ("balanced".into(), PROFILES.map(str::to_owned).to_vec()));
        assert_eq!(list_profiles(""), (String::new(), vec![]));
    }

    #[test]
    fn says_why_a_network_refuses() {
        assert_eq!(refused("Fox", "Error: Connection activation failed: Secrets were required, but not provided."), "Fox did not let you in; is the password right?");
        assert_eq!(refused("Fox", "Error: No network with SSID 'Fox' found."), "Fox: No network with SSID 'Fox' found.");
    }

    #[test]
    fn a_program_ends_when_nobody_waits_for_it() {
        let began = std::time::Instant::now();
        let (one, other) = until(&|| began.elapsed() > Duration::from_millis(200), || both(|| ask("sh", &["-c", "sleep 30 & sleep 30"]), || ask("sleep", &["30"])));
        assert!(one.is_err() && other.is_err() && began.elapsed() < Duration::from_secs(5), "{one:?} {other:?} {:?}", began.elapsed());
        assert_eq!(ask("echo", &["still", "there"]).as_deref(), Ok("still there"));
        let mut heard = vec![];
        let out = talk(Command::new("sh").args(["-c", "read a; echo \"got $a\"; echo two; echo bad >&2; exit 3"]), Some(b"it\n"), &mut |l| heard.push(l.to_owned())).unwrap();
        assert_eq!((heard, out.status.code(), out.stderr), (vec!["got it".into(), "two".into()], Some(3), b"bad\n".to_vec()));
        assert!(ask("no-such-program-here", &[]).unwrap_err().contains("is not installed"));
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
