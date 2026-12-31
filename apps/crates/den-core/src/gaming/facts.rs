//! What a Gaming page says, whoever draws it: how things stand, what is
//! amiss, and the last minute of heat and fans.

use super::{Monitor, Status, launch, reference, thermal};
use crate::settings::Store;
use std::collections::VecDeque;
use std::path::Path;
use std::time::{Duration, Instant};

pub const SAMPLE: Duration = Duration::from_secs(2);
/// One minute.
pub const KEPT: usize = 30;

/// Heat and the fastest fan, oldest first; nothing where there is no sensor,
/// or where nobody looked.
#[derive(Default)]
pub struct Minute {
    past: VecDeque<(Option<f64>, Option<u32>)>,
    last: Option<Instant>,
}

impl Minute {
    /// How many readings it is ahead of the last one: more than one after a while away.
    pub fn push(&mut self, now: &Status) -> usize {
        let steps = self.last.replace(Instant::now()).map_or(1, |t| (t.elapsed().as_secs_f64() / SAMPLE.as_secs_f64()).round().max(1.0) as usize);
        self.add(now, steps);
        steps
    }

    fn add(&mut self, now: &Status, steps: usize) {
        self.past.extend(std::iter::repeat_n((None, None), (steps - 1).min(KEPT)));
        self.past.push_back((now.cpu_c, now.cooling.fans.iter().map(|f| f.rpm).max()));
        self.past.drain(..self.past.len().saturating_sub(KEPT));
    }

    /// From 0 to 1.
    pub fn heat(&self) -> Vec<Option<f64>> {
        self.past.iter().map(|(v, _)| v.map(|t| short(t / 110.0))).collect()
    }

    pub fn fans(&self) -> Vec<Option<f64>> {
        let most = f64::from(self.past.iter().filter_map(|p| p.1).max().unwrap_or(0).max(6000));
        self.past.iter().map(|(_, v)| v.map(|r| short(f64::from(r) / most))).collect()
    }
}

fn short(v: f64) -> f64 {
    (v * 1e3).round() / 1e3
}

/// Name, value and a few words under it.
pub type Reading = (&'static str, String, String);

/// The display, the limit and the power plan.
pub fn readings(s: &Store, now: &Status) -> [Reading; 3] {
    let monitor = reference(s, &now.monitors);
    let (hz, display) = monitor.map_or_else(
        || ("\u{2014}".to_owned(), "No active display".to_owned()),
        |m| (format!("{:.2} Hz", m.hz), format!("{}  {}\u{d7}{}  \u{b7}  VRR {}", m.name, m.width, m.height, if m.vrr { "on" } else { "off" })),
    );
    let cap = match launch::cap(s, monitor) {
        Ok(Some(n)) => format!("{n} FPS"),
        Ok(None) => "Off".into(),
        Err(_) => "\u{2014}".into(),
    };
    let hud = match s.get("desktop:gameHud").as_str() {
        Some("fps") => "FPS counter",
        Some("detail") => "Detailed HUD",
        _ => "Counter off",
    };
    let power = now.power.current.as_deref().unwrap_or("Unavailable");
    let firmware = now.cooling.platform.as_ref().map_or("System profile".into(), |v| format!("Firmware \u{b7} {v}"));
    [("Display", hz, display), ("Target cap", cap, hud.into()), ("Power now", power.into(), firmware)]
}

/// The screens to choose from, by the value of the setting. Nothing when there is no choice.
pub fn screens(s: &Store, all: &[Monitor]) -> Vec<(String, String)> {
    let wanted = wanted(s);
    if all.len() < 2 && wanted.is_empty() {
        return vec![];
    }
    let each = all.iter().map(|m| (m.name.clone(), format!("{} \u{b7} {:.2} Hz", m.name, m.hz)));
    std::iter::once((String::new(), "Follow focus".to_owned())).chain(each).collect()
}

fn wanted(s: &Store) -> String {
    s.get("desktop:gameMonitor").as_str().unwrap_or_default().trim().to_owned()
}

/// What does not work as it was set, and whether that is bad.
pub fn warnings(s: &Store, now: &Status) -> Vec<(String, bool)> {
    let mut out = vec![];
    let screen = wanted(s);
    if !screen.is_empty() && !now.monitors.iter().any(|m| m.name == screen) {
        out.push((format!("{screen} disconnected. Following the active display."), false));
    }
    let profile = s.get("desktop:gameProfile");
    let profile = match profile.as_str() {
        Some("quiet") => "power-saver",
        Some(p) => p,
        None => "system",
    };
    if profile != "system" && !now.power.available.iter().any(|p| p == profile) {
        out.push((format!("The system does not offer {profile}. Other game settings still apply."), true));
    }
    out
}

/// Each fan with its speed.
pub fn fans(now: &Status) -> String {
    let all: Vec<_> = now.cooling.fans.iter().map(|f| format!("{}   {} RPM", f.name, f.rpm)).collect();
    if all.is_empty() { "No readable fan sensors".into() } else { all.join("     ") }
}

/// Whether anything but the firmware can turn them.
pub fn channels(now: &Status) -> String {
    match now.cooling.pwm_channels {
        0 => "No PWM duty channels detected. Fan speeds remain under firmware control.".into(),
        n => format!("{n} PWM channels detected. Check device support in CoolerControl."),
    }
}

/// What the curve by temperature makes of it at the moment.
pub fn limit(s: &Store, now: Option<&Status>) -> String {
    let temp = now.and_then(|n| n.cpu_c);
    let monitor = now.and_then(|n| reference(s, &n.monitors));
    match (launch::cap(s, monitor), temp) {
        _ if s.get("desktop:gameScope") == true => "Disable Gamescope to use live thermal limits.".to_owned(),
        (Ok(Some(base)), Some(t)) => {
            format!("At {t:.0} \u{b0}C the curve targets {} of {base} FPS before smoothing.", thermal::target(&thermal::curve(s), t, base))
        }
        (_, None) => "No CPU temperature reading. The regular frame limit applies.".to_owned(),
        _ => "Choose a frame limit to use this curve.".to_owned(),
    }
}

/// The tools for launching that are installed.
pub fn tools(now: &Status) -> Vec<&'static str> {
    let t = &now.tools;
    [(t.mangohud, "MangoHud"), (t.mangoapp, "MangoApp"), (t.gamemoderun, "GameMode"), (t.gamescope, "Gamescope"), (t.prime_run, "PRIME")]
        .into_iter()
        .filter_map(|(yes, name)| yes.then_some(name))
        .collect()
}

/// For a game's launch options. Steam may not inherit the desktop's PATH, so
/// it names the program itself.
pub fn steam_line(den: &Path) -> String {
    let den = den.to_str().filter(|_| den.is_absolute()).map_or("den".into(), |s| format!("'{}'", s.replace('\'', "'\\''")));
    format!("{den} game run -- %command%")
}

/// How many packages there are, how many of them have an update, and which.
pub fn packages(all: &[super::packages::Package]) -> (String, Vec<String>) {
    let new: Vec<_> = all.iter().filter_map(|p| p.update.as_ref().map(|v| format!("{}   {} \u{2192} {v}", p.name, p.version))).collect();
    (format!("{} installed   \u{b7}   {} upgrades in cache", all.len(), new.len()), new)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::gaming::{cooling, power};

    fn status(heat: Option<f64>, rpm: &[u32]) -> Status {
        let fans = rpm.iter().map(|r| cooling::Fan { name: "hp".into(), rpm: *r }).collect();
        Status { monitors: vec![], power: power::Status::default(), cooling: cooling::Status { fans, ..Default::default() }, cpu_c: heat, tools: Default::default() }
    }

    #[test]
    fn a_minute_and_no_more() {
        let mut m = Minute::default();
        assert_eq!(m.push(&status(Some(55.0), &[])), 1);
        assert_eq!((m.heat(), m.fans()), (vec![Some(0.5)], vec![None]));
        for _ in 0..40 {
            m.push(&status(None, &[1500, 3000]));
        }
        assert_eq!((m.heat(), m.fans().len(), m.fans()[0]), (vec![None; KEPT], KEPT, Some(0.5)));
        m.push(&status(None, &[12000]));
        assert_eq!((m.fans()[0], m.fans()[KEPT - 1]), (Some(0.25), Some(1.0)), "a faster one is still in the picture");
        m.add(&status(Some(66.0), &[]), 4);
        assert_eq!(m.heat()[KEPT - 5..], [None, None, None, None, Some(0.6)], "the time away stays open");
        m.add(&status(Some(66.0), &[]), 1000);
        assert_eq!((m.heat().len(), m.heat().iter().flatten().count()), (KEPT, 1));
    }

    #[test]
    fn the_line_for_steam_survives_any_folder() {
        assert_eq!(steam_line(Path::new("/home/fox/it's here/den")), r"'/home/fox/it'\''s here/den' game run -- %command%");
        assert_eq!(steam_line(Path::new("den")), "den game run -- %command%");
    }

    #[test]
    fn a_page_without_any_sensor_still_says_something() {
        let now = status(None, &[]);
        assert!(fans(&now).starts_with("No readable") && channels(&now).starts_with("No PWM") && tools(&now).is_empty());
        let p = |v: &str, u: Option<&str>| crate::gaming::packages::Package { name: "mesa".into(), version: v.into(), update: u.map(str::to_owned) };
        assert_eq!(packages(&[p("1", None), p("1", Some("2"))]), ("2 installed   \u{b7}   1 upgrades in cache".into(), vec!["mesa   1 \u{2192} 2".into()]));
    }
}
