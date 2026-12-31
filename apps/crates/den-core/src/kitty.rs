//! Mirai's hologram in kitty: a shader that kitty runs over its windows, in
//! the theme's colours and with the strengths chosen in Den.
//!
//! kitty.conf gets one line at its end and loses it again. kitty builds a
//! shader for about three seconds, and all its windows wait for that, so it is
//! built here first: kitty then finds it in its cache.

use crate::theme::Palette;
use crate::{desktop, packs, style, theme};
use serde_json::{Map, Value, json};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering::SeqCst};
use std::sync::OnceLock;
use std::time::{Duration, Instant};

const SHADER: &str = include_str!("../assets/kitty-holo.slang");
const PIPELINE: &str = include_str!("../assets/kitty-holo.pipeline");
const CONF: &str = "den-holo.conf";
const NAME: &str = "den-holo-";
const NOTE: &str = "\n# Mirai's hologram. Den takes these two lines out again when it is off.\ninclude den-holo.conf\n";
/// The first kitty that runs shaders of others.
const SINCE: (u32, u32) = (0, 49);

/// How new text is written, and how fast it cools down from 1 to 0 in a second.
/// The shader knows them by their place here.
pub const STYLES: [(&str, f64); 5] = [("light", 2.4), ("typewriter", 1.3), ("bar", 1.4), ("cipher", 1.5), ("glitch", 2.0)];
/// What is behind the text, also by its place.
pub const BACKS: [&str; 4] = ["dots", "grid", "hexagons", "lines"];

/// What `desktop:kitty…` is until someone chooses.
pub fn default(id: &str) -> Value {
    match id {
        "desktop:kittyHolo" => json!(false),
        "desktop:kittyOwn" => json!(true),
        "desktop:kittyOpen" => json!(0.8),
        "desktop:kittyFps" => json!(60),
        "desktop:kittyStyle" => json!("light"),
        "desktop:kittyBack" => json!("dots"),
        "desktop:kittyErase" => json!(0.0),
        _ => json!(1.0),
    }
}

/// Whether the shader has to follow when this changes.
pub fn cares(key: &str) -> bool {
    key.starts_with("kitty") || ["hologram", "holoStyle", "styleLight", "styleGrid", "styleShape", "holoDots", "motion", "motionSpeed"].contains(&key)
}

/// What the desktop's place between modern and futuristic makes of each strength
/// that nobody set for kitty: `desktop:kitty…` and its share. `Cut` nobody can set.
pub fn shares(all: &Map<String, Value>) -> Map<String, Value> {
    let of = |name: &str| json!((style::plain(all, name) * 1000.0).round() / 1000.0);
    [("Frame", "line"), ("Dots", "grid"), ("Light", "glow"), ("Glow", "glow")].into_iter().map(|(k, name)| {
        let untouched = all.get(&format!("kitty{k}")).and_then(Value::as_f64).is_none_or(|v| v == 1.0);
        (k.to_owned(), if untouched { of(name) } else { json!(1.0) })
    }).chain([("Cut".to_owned(), json!(style::plain(all, "cut") / 14.0))]).collect()
}

fn rgb(c: &str) -> String {
    let p = |i: usize| f32::from(c.get(i..i + 2).and_then(|t| u8::from_str_radix(t, 16).ok()).unwrap_or(0)) / 255.0;
    format!("float3({:.3}, {:.3}, {:.3})", p(1), p(3), p(5))
}

#[derive(PartialEq, Debug)]
struct Wish {
    vars: Vec<(&'static str, String)>,
    moves: bool,
    /// Seconds in which new text can still be on its way.
    life: f64,
    fps: f64,
    own: bool,
}

impl Wish {
    /// Nothing if it is off. The desktop's own switches stand above those here.
    fn read(all: &Map<String, Value>, colors: &Palette) -> Option<Self> {
        let get = |k: &str| all.get(k).filter(|v| !v.is_null()).cloned().unwrap_or_else(|| default(&format!("desktop:{k}")));
        let num = |k: &str| get(k).as_f64().unwrap_or(1.0).clamp(0.0, 3.0);
        if get("kittyHolo") != true || style::position(all) < style::HALF {
            return None;
        }
        let moves = all.get("motion") != Some(&json!(false));
        let speed = all.get("motionSpeed").and_then(Value::as_f64).unwrap_or(1.0).clamp(0.25, 3.0);
        let part = |v: f64| format!("{v:.3}");
        let shares = shares(all);
        let light = |k: &str| part(num(&format!("kitty{k}")) * shares[k].as_f64().unwrap_or(1.0));
        let moving = |v: f64| part(if moves { v } else { 0.0 });
        let pace = (num("kittyPace") * speed).max(0.1);
        let style = STYLES.iter().position(|(s, _)| get("kittyStyle") == *s).unwrap_or(0);
        let rate = STYLES[style].1 * pace;
        let life = (1.0 / rate + 0.12).clamp(0.72, 4.0);
        Some(Self {
            vars: vec![
                ("ACCENT", rgb(&colors.accent)), ("SECOND", rgb(&colors.second)), ("ALARM", rgb(&colors.danger)),
                ("FRAME", light("Frame")), ("CUT", part(16.0 * shares["Cut"].as_f64().unwrap_or(1.0))), ("LATTICE", if all.get("holoDots") == Some(&json!(false)) { part(0.0) } else { light("Dots") }),
                ("LIGHT", light("Light")), ("GLOW", light("Glow")),
                ("WRITE", moving(num("kittyWrite").min(1.0))), ("SPEED", part(pace)), ("RATE", part(rate)), ("LIFE", part(life)),
                ("ERASE", moving(num("kittyErase").min(1.0))), ("STYLE", style.to_string()), ("BACK", BACKS.iter().position(|b| get("kittyBack") == *b).unwrap_or(0).to_string()),
                ("UNFOLD", moving(num("kittyOpen") / speed)), ("TRAIL", moving(num("kittyTrail"))), ("GLITCH", moving(num("kittyBell"))), ("MOTION", moving(1.0)),
            ],
            moves,
            life,
            fps: get("kittyFps").as_f64().unwrap_or(60.0).clamp(10.0, 500.0),
            own: get("kittyOwn") != false,
        })
    }

    /// The pipeline, and the name of both files: another one whenever anything
    /// changes, because kitty looks only at the name to see that.
    fn pipeline(&self, others: &[String]) -> (String, String) {
        let mut out = String::new();
        let mut skip = false;
        for line in PIPELINE.lines() {
            match line {
                "# {motion" => skip = !self.moves,
                "# }" => skip = false,
                _ if skip => {}
                _ => {
                    let mut words = line.split(' ');
                    let var = (words.next() == Some("var")).then(|| (words.next(), words.next()));
                    match var.and_then(|(kind, name)| Some((kind?, self.vars.iter().find(|(n, _)| Some(*n) == name)?))) {
                        // Two lights behind one cursor are one too many.
                        Some((kind, ("TRAIL", _))) if others.iter().any(|o| o.contains("cursor")) => out += &format!("var {kind} TRAIL 0\n"),
                        Some((kind, (name, value))) => out += &format!("var {kind} {name} {value}\n"),
                        None => out += &format!("{line}\n"),
                    }
                }
            }
        }
        out = out.replace("LASTS", &format!("{:.0}", self.life * 1000.0 + 30.0)).replace("EACH", &format!("{:.0}", (1000.0 / self.fps).clamp(4.0, 33.0).floor()));
        let sum = out.bytes().chain(SHADER.bytes()).fold(0xcbf2_9ce4_8422_2325_u64, |h, b| (h ^ u64::from(b)).wrapping_mul(0x100_0000_01b3));
        let name = format!("{NAME}{:08x}", (sum ^ (sum >> 32)) as u32);
        (out.replace("SHADER", &format!("{name}.slang")), name)
    }
}

/// What kitty.conf says last about something, also in the files it includes.
fn said(file: &Path, key: &str, deep: usize) -> Option<String> {
    let text = std::fs::read_to_string(file).ok()?;
    let mut found = None;
    for line in text.lines() {
        let Some((k, v)) = line.trim().split_once(char::is_whitespace) else { continue };
        let v = v.trim();
        if k == key {
            found = Some(v.to_owned());
        } else if k == "include" && deep > 0 && v != CONF {
            let at = match v.strip_prefix("~/") {
                Some(rest) => PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(rest),
                None => file.with_file_name("").join(v),
            };
            found = said(&at, key, deep - 1).or(found);
        }
    }
    found
}

/// The shaders someone chose without us.
fn own(dir: &Path) -> Vec<String> {
    let said = said(&dir.join("kitty.conf"), "custom_shaders", 4).unwrap_or_default();
    said.split_whitespace().filter(|n| *n != "none" && !n.starts_with(NAME) && *n != "mirai-holo").map(str::to_owned).collect()
}

fn without(text: &str) -> String {
    let text = match text.split_once(NOTE) {
        // The end of the line before it was ours, but something came after.
        Some((a, b)) => format!("{a}{}{b}", if a.is_empty() || a.ends_with('\n') || b.is_empty() { "" } else { "\n" }),
        None => text.to_owned(),
    };
    // Someone may have taken out the words above it.
    let line = format!("include {CONF}");
    if text.lines().any(|l| l.trim() == line) { text.lines().filter(|l| l.trim() != line).map(|l| format!("{l}\n")).collect() } else { text }
}

fn keep(file: &Path, text: &str) -> Result<(), String> {
    if std::fs::read_to_string(file).is_ok_and(|now| now == text) {
        return Ok(());
    }
    desktop::write(file, text.as_bytes()).map_err(|e| format!("{}: {e}", file.display()))
}

/// Our line at the end of kitty.conf, where it counts, or gone from there.
fn hook(dir: &Path, on: bool) -> Result<(), String> {
    let file = dir.join("kitty.conf");
    // It may be a link into someone's collection of settings, which must stay one.
    let file = file.canonicalize().unwrap_or(file);
    let now = match std::fs::read_to_string(&file) {
        Ok(t) => t,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => String::new(),
        Err(e) => return Err(format!("{}: {e}", file.display())),
    };
    let was = without(&now);
    let new = if on { format!("{was}{NOTE}") } else { was };
    if new == now {
        return Ok(());
    }
    if new.is_empty() {
        return std::fs::remove_file(&file).map_err(|e| format!("{}: {e}", file.display()));
    }
    let mode = file.metadata().map(|m| m.permissions());
    keep(&file, &new)?;
    if let Ok(mode) = mode {
        let _ = std::fs::set_permissions(&file, mode);
    }
    Ok(())
}

/// Files of ours that are not `name`.
fn sweep(dir: &Path, name: &str) {
    for f in std::fs::read_dir(dir.join("shaders")).into_iter().flatten().flatten() {
        let at = f.file_name();
        if at.to_str().is_some_and(|n| n.starts_with(NAME) && n.rsplit_once('.').is_none_or(|(stem, _)| stem != name)) {
            let _ = std::fs::remove_file(f.path());
        }
    }
}

/// The name that kitty was told last.
fn worn(dir: &Path) -> String {
    let conf = std::fs::read_to_string(dir.join(CONF)).unwrap_or_default();
    conf.split_whitespace().find(|w| w.starts_with(NAME)).unwrap_or_default().to_owned()
}

/// Puts `wish` into kitty's folder. `build` gets the names of all shaders
/// before kitty is told of them. Answers whether anything is new, and which
/// files of ours count from now on. The others go once kitty has let go of them.
fn put(dir: &Path, wish: Option<&Wish>, build: impl FnOnce(&[String]) -> Result<bool, String>) -> Result<(bool, String), String> {
    let conf = dir.join(CONF);
    let Some(wish) = wish else {
        let there = conf.exists();
        // Going back to someone's own shaders is no reason to wait either.
        let others = own(dir);
        if there && !others.is_empty() && build(&others) == Ok(false) {
            return Ok((false, worn(dir)));
        }
        hook(dir, false)?;
        let _ = std::fs::remove_file(&conf);
        return Ok((there, String::new()));
    };
    let others = if wish.own { own(dir) } else { vec![] };
    let (pipeline, name) = wish.pipeline(&others);
    let mut all = vec![name.clone()];
    all.extend(others);
    let mut text = format!("# Written by Den. It is written again with every theme and every change.\n# Off: den set desktop:kittyHolo false\ncustom_shaders {}\nrepaint_delay {}\n", all.join(" "), (1000.0 / wish.fps).floor());
    // How high a line is, the shader learns from this alone.
    if wish.moves && said(&dir.join("kitty.conf"), "cursor_trail", 4).is_none_or(|v| v == "0") {
        text += "cursor_trail 1\n";
    }
    let shaders = dir.join("shaders");
    let there = std::fs::read_to_string(&conf).is_ok_and(|now| now == text);
    keep(&shaders.join(format!("{name}.slang")), SHADER)?;
    keep(&shaders.join(format!("{name}.pipeline")), &pipeline)?;
    if !there {
        match build(&all) {
            Ok(true) => {}
            // Another change is waiting already.
            Ok(false) => return Ok((false, worn(dir))),
            Err(e) => {
                sweep(dir, &worn(dir));
                return Err(e);
            }
        }
        keep(&conf, &text)?;
    }
    hook(dir, true)?;
    Ok((!there, name))
}

// ---- kitty itself ----

fn dir() -> PathBuf {
    std::env::var_os("KITTY_CONFIG_DIRECTORY").filter(|v| !v.is_empty()).map_or_else(|| crate::config_dir().join("kitty"), PathBuf::from)
}

/// Of the kitty that is installed.
pub fn version() -> Option<String> {
    let out = Command::new("kitty").arg("--version").stdin(Stdio::null()).stderr(Stdio::null()).output().ok()?;
    let words = String::from_utf8(out.stdout).ok()?;
    words.split_whitespace().nth(1).map(str::to_owned)
}

fn runs_shaders(version: &str) -> bool {
    let mut n = version.split('.').map(|p| p.parse::<u32>().unwrap_or(0));
    (n.next().unwrap_or(0), n.next().unwrap_or(0)) >= SINCE
}

fn compiler() -> bool {
    std::env::var_os("PATH").is_some_and(|p| std::env::split_paths(&p).any(|d| d.join("slangc").is_file()))
}

/// There while kitty wears it.
pub fn conf_file() -> PathBuf {
    dir().join(CONF)
}

fn wrong_file() -> PathBuf {
    crate::state_dir().join("kitty-holo.txt")
}

/// What stands in the way, in words for people.
fn obstacle(version: Option<&str>) -> Option<String> {
    match version {
        None => Some("Kitty is not installed".into()),
        Some(v) if !runs_shaders(v) => Some(format!("Kitty {v} is too old: shaders came with {}.{}", SINCE.0, SINCE.1)),
        Some(_) if !compiler() => Some("Kitty needs shader-slang for this: sudo pacman -S shader-slang".into()),
        Some(_) => None,
    }
}

/// For the page about it.
pub fn state(version: Option<&str>) -> Value {
    let wrong = obstacle(version).or_else(|| std::fs::read_to_string(wrong_file()).ok());
    json!({ "version": version, "wrong": wrong, "own": own(&dir()), "worn": conf_file().exists(), "busy": BUSY.load(SeqCst) > 0, "styles": STYLES, "backs": BACKS })
}

/// The newest wish; one that waits for its turn gives way to it.
static NEWEST: AtomicU64 = AtomicU64::new(0);
static BUSY: AtomicUsize = AtomicUsize::new(0);
static HURRY: AtomicBool = AtomicBool::new(false);
static TELL: OnceLock<Box<dyn Fn() + Send + Sync>> = OnceLock::new();

/// Called when work beside us begins and ends, from there.
pub fn tell(f: impl Fn() + Send + Sync + 'static) {
    let _ = TELL.set(Box::new(f));
}

/// In a folder of our own, because every kitty waits while someone builds in
/// theirs. Only what is finished goes there, and the key that makes it count last.
const BUILD: &str = "
import os, shutil, sys, traceback
try:
    import kitty.constants as c
    import kitty.shaders.slang as s
    theirs, ours = os.path.join(c.cache_dir(), 'shaders'), sys.argv[1]
    c.cache_dir = lambda *a, ours=ours: ours
    s.compile_program = lambda *a, **k: None
    b = s.LoadShaderPrograms()
    b.opts = type('O', (), {'custom_shaders': tuple(sys.argv[2:])})()
    b.compile_custom_shaders()
    wrong = b.custom_shader_errors
    if not wrong:
        os.makedirs(theirs, exist_ok=True)
        ours, key = os.path.join(ours, 'shaders', 'c'), os.path.join('c', 'end', 'inputs.key')
        with s.lock_with_file(os.path.join(theirs, 'lock')):
            if os.path.exists(os.path.join(theirs, key)):
                os.remove(os.path.join(theirs, key))
            shutil.copytree(ours, os.path.join(theirs, 'c'), ignore=shutil.ignore_patterns('inputs.key'), dirs_exist_ok=True)
            shutil.copy2(os.path.join(ours, 'end', 'inputs.key'), os.path.join(theirs, key))
except Exception:
    traceback.print_exc()
    sys.exit(3)
if wrong:
    print(wrong[0])
    sys.exit(4)
";

fn cache() -> PathBuf {
    crate::state_dir().join("kitty-shaders")
}

/// Fills kitty's cache. No if there is a newer wish.
fn build(names: &[String], turn: u64) -> Result<bool, String> {
    let end = Instant::now() + Duration::from_secs(40);
    'again: loop {
        let Ok(mut child) = Command::new("kitty").args(["+runpy", BUILD]).arg(cache()).args(names).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn() else { return Ok(true) };
        loop {
            if let Ok(Some(done)) = child.try_wait() {
                use std::io::Read;
                let mut said = String::new();
                let _ = child.stdout.take().map(|mut o| o.read_to_string(&mut said));
                return match done.code() {
                    Some(4) => Err(said.lines().next().unwrap_or("the shader cannot be built").to_owned()),
                    // Told to read its settings, like every kitty.
                    None if Instant::now() < end => continue 'again,
                    // Another kitty than we know: it does it by itself.
                    _ => Ok(true),
                };
            }
            let newer = NEWEST.load(SeqCst) != turn;
            if newer || HURRY.load(SeqCst) || Instant::now() > end {
                let _ = child.kill();
                let _ = child.wait();
                return Ok(!newer);
            }
            std::thread::sleep(Duration::from_millis(15));
        }
    }
}

/// One at a time, also of several programs.
fn alone() -> Result<std::fs::File, String> {
    let _ = std::fs::create_dir_all(crate::state_dir());
    let lock = std::fs::File::create(crate::state_dir().join("kitty.lock")).map_err(|e| e.to_string())?;
    lock.lock().map_err(|e| e.to_string())?;
    Ok(lock)
}

/// Answers whether kitty was told something new.
fn dress_now(turn: u64) -> Result<bool, String> {
    let _lock = alone()?;
    // What is read from here on is the latest.
    if NEWEST.load(SeqCst) != turn {
        return Ok(false);
    }
    let all = desktop::read(&desktop::file())?;
    let pack = packs::resolve(&theme::folders(), &theme::active());
    let colors = pack.map(|p| Palette::from_colors(&packs::complete(&p.colors))).unwrap_or_default();
    let mut wish = Wish::read(&all, &colors);
    let dir = dir();
    if let Some(w) = &mut wish {
        let marked = said(&dir.join("kitty.conf"), "selection_background", 3);
        w.vars.push(("MARKED", rgb(marked.as_deref().unwrap_or("#fffacd")))); // kitty's own
    }
    if wish.is_none() && !dir.join(CONF).exists() {
        let _ = std::fs::remove_file(wrong_file());
        sweep(&dir, "");
        return Ok(false);
    }
    if wish.is_some() && obstacle(version().as_deref()).is_some() {
        wish = None; // the page says what is missing
    }
    let new = put(&dir, wish.as_ref(), |names| build(names, turn));
    match &new {
        Err(e) => { let _ = desktop::write(&wrong_file(), e.as_bytes()); }
        Ok(_) => { let _ = std::fs::remove_file(wrong_file()); }
    }
    if wish.is_none() {
        let _ = std::fs::remove_dir_all(cache());
    }
    let (new, name) = new?;
    if new {
        let _ = Command::new("pkill").args(["-USR1", "-x", "kitty"]).stdout(Stdio::null()).stderr(Stdio::null()).status();
    } else {
        sweep(&dir, &name);
    }
    Ok(new)
}

/// Make kitty look as the settings on disk say. Beside us it takes a while and
/// keeps nobody waiting.
pub fn dress(beside: bool) {
    let turn = NEWEST.fetch_add(1, SeqCst) + 1;
    BUSY.fetch_add(1, SeqCst);
    let tell = move || if beside && let Some(f) = TELL.get() { f() };
    let work = move || {
        tell();
        let new = dress_now(turn).unwrap_or_else(|e| {
            eprintln!("den: kitty: {e}");
            false
        });
        BUSY.fetch_sub(1, SeqCst);
        tell();
        if new {
            // It complains if the files of the last one are gone before it has read this one.
            std::thread::sleep(Duration::from_millis(1500));
            if let Ok(_lock) = alone() {
                sweep(&dir(), &worn(&dir()));
            }
        }
    };
    if beside { drop(std::thread::spawn(work)) } else { work() }
}

/// Before the program ends: what is under way is finished without preparing it.
pub fn settle() {
    HURRY.store(true, SeqCst);
    let end = Instant::now() + Duration::from_secs(2);
    while BUSY.load(SeqCst) > 0 && Instant::now() < end {
        std::thread::sleep(Duration::from_millis(10));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn wish(v: Value) -> Option<Wish> {
        Wish::read(v.as_object().unwrap(), &Palette::default())
    }

    fn var(text: &str, name: &str) -> String {
        text.lines().find_map(|l| l.strip_prefix("var ")?.split_once(' ')?.1.strip_prefix(name)?.strip_prefix(' ')).unwrap_or_default().to_owned()
    }

    #[test]
    fn the_desktop_has_the_last_word() {
        assert!(wish(json!({})).is_none() && wish(json!({ "kittyHolo": true, "hologram": false })).is_none());
        let (text, name) = wish(json!({ "kittyHolo": true, "kittyGlow": 1.5 })).unwrap().pipeline(&[]);
        assert_eq!((var(&text, "ACCENT"), var(&text, "GLOW"), var(&text, "UNFOLD"), var(&text, "TRAIL")), ("float3(0.000, 0.878, 0.941)".into(), "1.500".into(), "0.800".into(), "1.000".into()));
        assert!(text.contains(&format!("shaders {name}.slang")) && !text.contains("SHADER") && text.contains("bell-in-window"));
        // Every value is filled in, and the shader knows each of them.
        for (v, _) in wish(json!({ "kittyHolo": true })).unwrap().vars {
            assert!(!var(&text, v).is_empty() && SHADER.contains(&format!(" {v} = ")), "{v}");
        }
        let (bar, _) = wish(json!({ "kittyHolo": true, "kittyStyle": "bar", "kittyBack": "lines", "kittyPace": 0.5 })).unwrap().pipeline(&[]);
        assert_eq!((var(&bar, "STYLE"), var(&bar, "BACK"), var(&bar, "RATE"), var(&text, "STYLE"), var(&text, "ERASE")), ("2".into(), "3".into(), "0.700".into(), "0".into(), "0.000".into()));
        assert!(bar.contains("| 1579\n") && !bar.contains("EACH"), "it looks until the last letter is there");
        let (still, other) = wish(json!({ "kittyHolo": true, "motion": false, "holoDots": false })).unwrap().pipeline(&[]);
        assert!(!still.contains("animation_start") && var(&still, "WRITE") == "0.000" && var(&still, "LATTICE") == "0.000" && var(&still, "FRAME") == "1.000", "{still}");
        assert_eq!(still.matches("startgroup").count(), still.matches("endgroup").count());
        assert_ne!(name, other, "kitty sees by the name that it is another");
        // Half of the way is half of the light, but not where someone chose it.
        let (half, _) = wish(json!({ "kittyHolo": true, "holoStyle": 50, "kittyGlow": 1.5 })).unwrap().pipeline(&[]);
        assert_eq!((var(&half, "FRAME"), var(&half, "LATTICE"), var(&half, "GLOW")), ("0.700".into(), "0.500".into(), "1.500".into()));
        assert_eq!((var(&text, "CUT"), var(&half, "CUT")), ("16.000".into(), "13.714".into()));
        assert!(wish(json!({ "kittyHolo": true, "holoStyle": 49, "hologram": true })).is_none());
        let (warp, _) = wish(json!({ "kittyHolo": true })).unwrap().pipeline(&["cursor-warp".into()]);
        assert_eq!(var(&warp, "TRAIL"), "0");
    }

    #[test]
    fn kitty_conf_comes_back_as_it_was() {
        let dir = std::env::temp_dir().join(format!("den-kitty-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(dir.join("dots")).unwrap();
        let (file, on) = (dir.join("kitty.conf"), wish(json!({ "kittyHolo": true })));
        let read = |f: &str| std::fs::read_to_string(dir.join(f)).unwrap();
        let put = |dir: &Path, wish: Option<&Wish>, build: &dyn Fn(&[String]) -> Result<bool, String>| super::put(dir, wish, build).map(|(new, name)| { sweep(dir, &name); new });
        let ours = || std::fs::read_dir(dir.join("shaders")).map_or(0, |d| d.count());
        // None at all, and then none again.
        assert_eq!(put(&dir, on.as_ref(), &|_| Ok(true)), Ok(true));
        assert_eq!((read("kitty.conf").as_str(), ours()), (NOTE, 2));
        assert_eq!(put(&dir, None, &|_| unreachable!()), Ok(true));
        assert!(!file.exists() && !dir.join(CONF).exists() && ours() == 0);
        assert_eq!(put(&dir, None, &|_| unreachable!()), Ok(false));
        // A link into a collection, without an end to its last line, with a shader from an include.
        std::fs::write(dir.join("dots/more.conf"), "custom_shaders cursor-warp mirai-holo\ncursor_trail 3\n").unwrap();
        let mine = format!("font_size 12\ninclude {}", dir.join("dots/more.conf").display());
        std::fs::write(dir.join("dots/kitty.conf"), &mine).unwrap();
        std::os::unix::fs::symlink("dots/kitty.conf", &file).unwrap();
        assert_eq!(put(&dir, on.as_ref(), &|n| { assert_eq!(n[1..], ["cursor-warp".to_owned()]); Ok(true) }), Ok(true));
        let conf = read(CONF);
        assert!(conf.contains(" cursor-warp\n") && !conf.contains("mirai-holo") && !conf.contains("cursor_trail"), "{conf}");
        assert!(read("kitty.conf").ends_with(NOTE));
        // The same again builds nothing. Something written after our line does not stay after it.
        assert_eq!(put(&dir, on.as_ref(), &|_| unreachable!()), Ok(false));
        std::fs::write(dir.join("dots/kitty.conf"), format!("{mine}{NOTE}bold_font auto\n")).unwrap();
        let other = wish(json!({ "kittyHolo": true, "kittyGlow": 0.5, "kittyOwn": false, "kittyFps": 120 }));
        assert_eq!(put(&dir, other.as_ref(), &|n| { assert_eq!(n.len(), 1); Ok(true) }), Ok(true));
        assert!(read("kitty.conf").ends_with(NOTE) && read(CONF).contains("repaint_delay 8\n") && ours() == 2);
        // One that cannot be built changes nothing.
        let before = (read("kitty.conf"), read(CONF));
        assert!(put(&dir, on.as_ref(), &|_| Err("no".into())).is_err() && (read("kitty.conf"), read(CONF)) == before && ours() == 2);
        assert_eq!(put(&dir, None, &|n| { assert_eq!(n, ["cursor-warp".to_owned()]); Ok(true) }), Ok(true));
        assert!(file.symlink_metadata().unwrap().is_symlink());
        assert_eq!(read("kitty.conf"), format!("{mine}\nbold_font auto\n"));
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn knows_which_kitty_can() {
        assert!(runs_shaders("0.51.1") && runs_shaders("0.49.0") && runs_shaders("1.0") && !runs_shaders("0.48.2") && !runs_shaders("x"));
        assert!(obstacle(None).is_some() && obstacle(Some("0.40.0")).is_some());
    }
}
