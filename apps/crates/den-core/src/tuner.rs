//! CPU load to animation frame rate curves. A single sampler in `den watch`
//! drives the shell, Vortex and desktop apps.

use crate::machine::{self, Watcher};
use crate::settings::Store;
use crate::{desktop, hypr, live};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::path::PathBuf;
use std::time::{Duration, Instant};

/// Per cent of load, and per cent of the full frame rate there.
pub type Point = (f64, f64);

/// What can be tuned: its key, its name, and the setting with its frame rate.
pub const PARTS: [(&str, &str, &str); 6] = [
    ("Widgets", "Widgets", "desktop:motionFps"),
    ("Panels", "Panels", "desktop:panelFps"),
    ("Wallpaper", "Wallpaper", "desktop:ambientFps"),
    ("Windows", "Window effects", "hypr:plugin:vortex:fps"),
    ("Bars", "Sound bars", "desktop:barsFps"),
    ("Apps", "Den", "desktop:appFps"),
];

/// Calm up to 40 %, half as smooth at 70 %.
pub const BALANCED: &[Point] = &[(0.0, 100.0), (40.0, 100.0), (70.0, 50.0), (90.0, 20.0), (100.0, 10.0)];
pub const PRESETS: [(&str, &[Point]); 5] = [
    ("Balanced", BALANCED),
    ("Smooth first", &[(0.0, 100.0), (75.0, 100.0), (90.0, 60.0), (100.0, 40.0)]),
    ("Work first", &[(0.0, 100.0), (20.0, 100.0), (40.0, 60.0), (60.0, 25.0), (80.0, 5.0), (100.0, 0.0)]),
    ("Always calm", &[(0.0, 50.0), (50.0, 50.0), (80.0, 20.0), (100.0, 5.0)]),
    ("Straight", &[(0.0, 100.0), (100.0, 0.0)]),
];
pub const MOST_POINTS: usize = 16;

pub fn to_json(curve: &[Point]) -> Value {
    curve.iter().map(|(x, y)| json!([x.round() as i64, y.round() as i64])).collect()
}

/// Points in order and in range, or what is wrong with them.
pub fn from_json(v: &Value) -> Result<Vec<Point>, String> {
    const HOW: &str = "must be points like [[40,100],[70,50],[90,20]]: per cent of load, per cent of smoothness";
    let all = v.as_array().ok_or(HOW)?;
    let mut out: Vec<Point> = vec![];
    for p in all {
        let (Some(x), Some(y), 2) = (p[0].as_f64(), p[1].as_f64(), p.as_array().map_or(0, Vec::len)) else { return Err(HOW.into()) };
        if !(0.0..=100.0).contains(&x) || !(0.0..=100.0).contains(&y) {
            return Err("both numbers of a point must be from 0 to 100".into());
        }
        out.push((x.round(), y.round()));
    }
    if out.is_empty() || out.len() > MOST_POINTS {
        return Err(format!("must have from 1 to {MOST_POINTS} points"));
    }
    out.sort_by(|a, b| a.0.total_cmp(&b.0));
    if out.windows(2).any(|w| w[0].0 == w[1].0) {
        return Err("two points are at the same load".into());
    }
    Ok(out)
}

/// The curve at `x`: level beyond its ends, and between two points straight
/// or, in steps, what the last point says.
pub fn at(curve: &[Point], steps: bool, x: f64) -> f64 {
    let Some(i) = curve.iter().rposition(|p| p.0 <= x) else { return curve.first().map_or(100.0, |p| p.1) };
    match (curve[i], curve.get(i + 1)) {
        (a, Some(b)) if !steps => a.1 + (b.1 - a.1) * (x - a.0) / (b.0 - a.0),
        (a, _) => a.1,
    }
}

#[derive(Clone, PartialEq, Debug)]
pub enum Follow {
    /// The curve for everything.
    Shared,
    Own(Vec<Point>),
    /// The tuner leaves it alone.
    Never,
}

/// Everything the user set about it.
#[derive(Clone, PartialEq, Debug)]
pub struct Tuner {
    pub on: bool,
    /// `cpu`, `core` or `heat`.
    pub watch: String,
    pub every: f64,
    /// Seconds to follow a load that rises, and one that falls.
    pub rise: f64,
    pub fall: f64,
    /// So much calmer must it be before things speed up again.
    pub band: f64,
    pub steps: bool,
    /// Below this level fine detail goes, and below `still` all movement.
    pub detail: f64,
    pub still: f64,
    pub floor: f64,
    pub limit: f64,
    pub shared: Vec<Point>,
    pub parts: Vec<Follow>,
}

impl Tuner {
    pub fn read(s: &Store) -> Self {
        let n = |k: &str, or: f64| s.get(k).as_f64().unwrap_or(or);
        let curve = |k: &str| from_json(&s.get(k)).unwrap_or_else(|_| BALANCED.to_vec());
        Self {
            on: s.get("desktop:tuner") != false,
            watch: s.get("desktop:tunerWatch").as_str().unwrap_or("cpu").to_owned(),
            every: n("desktop:tunerEvery", 1.0).clamp(0.5, 10.0),
            rise: n("desktop:tunerRise", 2.0).max(0.0),
            fall: n("desktop:tunerFall", 6.0).max(0.0),
            band: n("desktop:tunerBand", 5.0).max(0.0),
            steps: s.get("desktop:tunerSteps") == true,
            detail: n("desktop:tunerDetail", 50.0),
            still: n("desktop:tunerStill", 0.0),
            floor: n("desktop:tunerFloor", 5.0).max(1.0),
            limit: n("desktop:fpsLimit", 240.0).max(1.0),
            shared: curve("desktop:tunerCurve"),
            parts: PARTS
                .iter()
                .map(|(key, ..)| match s.get(&format!("desktop:tuner{key}")).as_str() {
                    Some("own") => Follow::Own(curve(&format!("desktop:tunerCurve{key}"))),
                    Some("never") => Follow::Never,
                    _ => Follow::Shared,
                })
                .collect(),
        }
    }

    pub fn curve(&self, part: usize) -> Option<&[Point]> {
        match self.parts.get(part)? {
            Follow::Shared => Some(&self.shared),
            Follow::Own(c) => Some(c),
            Follow::Never => None,
        }
    }

    /// The editor and Vortex both use one percentage point per step.
    pub fn level(&self, part: usize, load: f64) -> f64 {
        let Some(c) = self.curve(part).filter(|_| self.on) else { return 100.0 };
        self.scale(c, load)
    }

    pub fn scale(&self, curve: &[Point], load: f64) -> f64 {
        let level = at(curve, self.steps, load).round();
        if level < self.still { 0.0 } else { level }
    }

    /// Frames a second at a level; 0 is standing still.
    pub fn fps(&self, full: f64, level: f64) -> f64 {
        if level <= 0.0 { 0.0 } else { (full.min(self.limit) * level / 100.0).max(self.floor.min(full).min(self.limit)) }
    }

    fn snapshot(&self, load: f64, refresh: f64, app_fps: f64) -> Levels {
        let levels: BTreeMap<_, _> = PARTS.iter().enumerate().map(|(i, part)| (part.0.to_owned(), self.level(i, load))).collect();
        Levels {
            plain: levels["Panels"] < self.detail,
            windows_plain: levels["Windows"] < self.detail,
            app_fps: Some(self.fps(app_fps.min(refresh), levels["Apps"])),
            levels,
            refresh,
        }
    }
}

/// The load as the curves see it: it follows a rise quickly, a fall slowly,
/// and ignores small ups and downs.
#[derive(Default)]
pub struct Calm {
    smooth: Option<f64>,
    held: f64,
}

impl Calm {
    pub fn step(&mut self, load: f64, dt: f64, t: &Tuner) -> f64 {
        let last = self.smooth.unwrap_or(load);
        let slow = if load > last { t.rise } else { t.fall };
        // Nearly there (95 %) after the time that was set.
        let now = if slow <= 0.0 { load } else { last + (load - last) * (1.0 - (-3.0 * dt / slow).exp()) };
        if self.smooth.is_none() {
            self.held = now;
        }
        self.smooth = Some(now);
        self.held = self.held.clamp(now, now + t.band);
        self.held
    }
}

/// What everyone follows. In a file, because each of them can read that.
#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Levels {
    /// By the key of the part, in per cent.
    pub levels: BTreeMap<String, f64>,
    /// Without fine detail.
    pub plain: bool,
    pub windows_plain: bool,
    /// Other desktop apps can follow Den without querying Hyprland.
    pub app_fps: Option<f64>,
    /// The fastest screen.
    pub refresh: f64,
}

impl Levels {
    pub fn hz(&self) -> f64 {
        if self.refresh >= 1.0 { self.refresh } else { 60.0 }
    }
}

/// A zero Vortex rate means the actual monitor refresh rate.
pub fn full(s: &Store, id: &str, hz: f64) -> f64 {
    s.get(id).as_f64().filter(|v| *v > 0.0).unwrap_or(hz).min(hz)
}

/// The latest look, for those who show it.
#[derive(Clone, Copy, PartialEq, Debug, Default, Serialize, Deserialize)]
pub struct Now {
    pub load: f64,
    pub held: f64,
}

fn dir() -> PathBuf {
    std::env::var_os("XDG_RUNTIME_DIR").map_or_else(std::env::temp_dir, PathBuf::from).join("furarchy")
}

fn read<T: serde::de::DeserializeOwned>(name: &str) -> Option<T> {
    serde_json::from_slice(&std::fs::read(dir().join(name)).ok()?).ok()
}

fn keep(name: &str, v: &impl Serialize) -> bool {
    if let Err(e) = desktop::write(&dir().join(name), &serde_json::to_vec(v).expect("plain data")) {
        eprintln!("den: tuner: {e}");
        return false;
    }
    true
}

pub fn levels() -> Levels {
    read("tuner.json").unwrap_or_default()
}

/// Nothing when nobody looked for a while.
pub fn now() -> Option<Now> {
    let age = dir().join("tuner-now.json").metadata().ok()?.modified().ok()?.elapsed().unwrap_or_default();
    (age < Duration::from_secs(25)).then(|| read("tuner-now.json")).flatten()
}

/// The editor sees its own rate changes before the settings file is flushed.
pub fn app_fps(s: &Store, live: &Levels) -> f32 {
    let t = Tuner::read(s);
    let level = if t.on && s.get("desktop:tunerApps") != "never" { live.levels.get("Apps").copied().unwrap_or(100.0) } else { 100.0 };
    t.fps(full(s, "desktop:appFps", live.hz()), level) as f32
}

/// The busiest core, between two looks.
#[derive(Default)]
struct Cores(Vec<(u64, u64)>);

impl Cores {
    fn look(&mut self) -> f64 {
        let now = live::cores(&std::fs::read_to_string("/proc/stat").unwrap_or_default());
        let busy = now
            .iter()
            .zip(&self.0)
            .map(|(n, o)| 1.0 - n.0.saturating_sub(o.0) as f64 / n.1.saturating_sub(o.1).max(1) as f64)
            .fold(0.0, f64::max);
        self.0 = now;
        busy
    }
}

fn refresh() -> f64 {
    let all = hypr::json("monitors").unwrap_or_default();
    all.as_array().into_iter().flatten().filter_map(|m| m["refreshRate"].as_f64()).fold(0.0, f64::max).round()
}

/// Look, decide and tell, for as long as the desktop runs.
pub fn run() {
    let (mut store, mut watcher, mut cores, mut calm) = (Store::open(), Watcher::default(), Cores::default(), Calm::default());
    let mut t = Tuner::read(&store);
    let mut told = None;
    let mut said: Option<(String, Instant)> = None;
    let mut screens: Option<Instant> = None;
    let (mut hz, mut last) = (60.0, Instant::now());
    let mut app_fps = store.get("desktop:appFps").as_f64().unwrap_or(60.0);
    watcher.cpu();
    cores.look();
    loop {
        // Changes to the curve take effect promptly even at a 10 s sample interval.
        let wait = (t.every - last.elapsed().as_secs_f64()).clamp(0.0, 1.0);
        std::thread::sleep(Duration::from_secs_f64(wait));
        if store.is_stale() {
            store.read_again();
            let next = Tuner::read(&store);
            app_fps = store.get("desktop:appFps").as_f64().unwrap_or(60.0);
            if t.on != next.on || t.watch != next.watch {
                calm = Calm::default();
                watcher.cpu();
                cores.look();
                last = Instant::now();
                let _ = std::fs::remove_file(dir().join("tuner-now.json"));
                // Get a fresh delta for the new sensor without carrying an
                // unrelated percentage over from the previous one.
                if next.on {
                    std::thread::sleep(Duration::from_millis(200));
                }
            }
            t = next;
        } else if told.is_some() && last.elapsed().as_secs_f64() < t.every {
            continue;
        }
        let dt = last.elapsed().as_secs_f64();
        last = Instant::now();
        if screens.is_none_or(|s| s.elapsed() > Duration::from_secs(60)) {
            screens = Some(Instant::now());
            hz = Some(refresh()).filter(|r| *r > 0.0).unwrap_or(hz);
        }
        let load = 100.0
            * match t.watch.as_str() {
                _ if !t.on => 0.0,
                "core" => cores.look(),
                "heat" => machine::heat() / 100.0,
                _ => watcher.cpu(),
            }
            .clamp(0.0, 1.0);
        let held = calm.step(load, dt, &t);
        let new = t.snapshot(held, hz, app_fps);
        if t.on {
            keep("tuner-now.json", &Now { load, held });
        } else if told.is_none() {
            let _ = std::fs::remove_file(dir().join("tuner-now.json"));
        }
        // The effects live in Hyprland. A reload or a new build forgets this,
        // so say it again now and then.
        let windows = format!(
            "vortex tune {:.0} {} {:.0} {:.0}",
            new.levels["Windows"],
            if new.windows_plain { "plain" } else { "full" },
            t.limit,
            t.floor
        );
        if store.plugins().get("vortex") != Some(&true) {
            said = None;
        } else if said.as_ref().is_none_or(|(prev, when)| *prev != windows || when.elapsed() >= Duration::from_secs(15)) {
            let _ = hypr::request(&windows);
            said = Some((windows, Instant::now()));
        }
        if told.as_ref() != Some(&new) || !dir().join("tuner.json").exists() {
            told = keep("tuner.json", &new).then_some(new);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tuner() -> Tuner {
        Tuner {
            on: true,
            watch: "cpu".into(),
            every: 1.0,
            rise: 2.0,
            fall: 6.0,
            band: 5.0,
            steps: false,
            detail: 50.0,
            still: 0.0,
            floor: 5.0,
            limit: 240.0,
            shared: BALANCED.to_vec(),
            parts: vec![Follow::Shared; PARTS.len()],
        }
    }

    #[test]
    fn curves_are_read_like_those_of_a_fan() {
        for (x, y) in [(0.0, 100.0), (40.0, 100.0), (55.0, 75.0), (70.0, 50.0), (100.0, 10.0)] {
            assert_eq!(at(BALANCED, false, x), y, "{x}");
        }
        assert_eq!((at(BALANCED, true, 69.0), at(BALANCED, true, 70.0)), (100.0, 50.0));
        let one = [(50.0, 30.0)];
        assert_eq!((at(&one, false, 0.0), at(&one, false, 99.0)), (30.0, 30.0));
        for (name, c) in PRESETS {
            assert_eq!(from_json(&to_json(c)).unwrap(), c, "{name}");
        }
        assert_eq!(from_json(&json!([[70, 50], [40, 100]])).unwrap(), [(40.0, 100.0), (70.0, 50.0)]);
        for bad in [
            json!([]),
            json!(3),
            json!([[1]]),
            json!([[1, 2, 3]]),
            json!([[1, 101]]),
            json!([[-1, 5]]),
            json!([[5, 1], [5, 2]]),
            json!([["a", 1]]),
        ] {
            assert!(from_json(&bad).is_err(), "{bad}");
        }
    }

    #[test]
    fn a_part_can_go_its_own_way() {
        let mut t = tuner();
        t.parts[1] = Follow::Own(vec![(0.0, 20.0)]);
        t.parts[2] = Follow::Never;
        assert_eq!([0, 1, 2].map(|i| t.level(i, 70.0)), [50.0, 20.0, 100.0]);
        t.still = 30.0;
        assert_eq!(t.level(1, 0.0), 0.0);
        t.on = false;
        assert_eq!([0, 1].map(|i| t.level(i, 100.0)), [100.0, 100.0]);
    }

    #[test]
    fn reductions_are_independent_and_keep_single_percent_edits() {
        let mut t = tuner();
        t.parts[1] = Follow::Never;
        t.parts[3] = Follow::Own(vec![(40.0, 37.0)]);
        t.limit = 40.0;
        let l = t.snapshot(70.0, 144.0, 60.0);
        assert!(!l.plain && l.windows_plain);
        assert_eq!(l.levels["Windows"], 37.0);
        assert_eq!(l.levels["Panels"], 100.0);
        assert_eq!(l.app_fps, Some(20.0));
        t.still = 55.0;
        assert_eq!(t.snapshot(70.0, 144.0, 60.0).app_fps, Some(0.0));
        t.on = false;
        let l = t.snapshot(90.0, 30.0, 60.0);
        assert!(!l.windows_plain && !l.plain);
        assert_eq!(l.app_fps, Some(30.0));
    }

    #[test]
    fn frame_rates_keep_to_their_limits() {
        let mut t = tuner();
        assert_eq!((t.fps(60.0, 100.0), t.fps(60.0, 50.0), t.fps(30.0, 10.0), t.fps(30.0, 0.0)), (60.0, 30.0, 5.0, 0.0));
        t.limit = 24.0;
        assert_eq!((t.fps(60.0, 100.0), t.fps(60.0, 50.0)), (24.0, 12.0));
        (t.limit, t.floor) = (240.0, 40.0);
        assert_eq!(t.fps(24.0, 10.0), 24.0, "the floor is no reason to go faster than asked");
    }

    #[test]
    fn a_short_peak_and_small_waves_change_little() {
        let t = tuner();
        let mut c = Calm::default();
        assert_eq!(c.step(20.0, 1.0, &t), 20.0);
        // Up quickly, down slowly.
        (0..4).for_each(|_| {
            c.step(90.0, 1.0, &t);
        });
        let top = c.step(90.0, 1.0, &t);
        assert!(top > 88.0, "{top}");
        let after = c.step(20.0, 1.0, &t);
        assert!(after > 60.0, "{after}");
        (0..30).for_each(|_| {
            c.step(20.0, 1.0, &t);
        });
        let low = c.step(20.0, 1.0, &t);
        assert!((24.0..26.0).contains(&low), "{low}");
        // Waves inside the band are not seen at all.
        let seen: Vec<f64> = (0..20).map(|i| c.step(if i % 2 == 0 { 22.0 } else { 19.0 }, 1.0, &t)).collect();
        assert!(seen.iter().all(|v| (v - low).abs() < 1.5), "{seen:?}");
    }
}
