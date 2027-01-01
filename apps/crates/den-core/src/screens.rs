//! How the screens shall stand: what there is to choose for each, and a try
//! that goes back by itself when nobody says that he sees it.

use crate::hypr;
use crate::settings::{Kind, Setting, Store};
use crate::system::{Plugged, Screen, plugged, settle};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

/// Width, height and how often a second it draws.
pub type Mode = (u32, u32, f64);

/// It shows something of its own.
fn own(s: &Screen) -> bool {
    s.on && s.mirror.is_empty()
}

/// Everything there is to choose for a screen, with what is chosen.
pub fn choices(all: &[Screen], i: usize, modes: &[Mode]) -> Vec<(Setting, Value)> {
    let Some(one) = all.get(i) else { return vec![] };
    let row = |key: &str, title: &str, help: &str, kind, v| (Setting { id: format!("screen:{key}"), page: "", section: "", title: title.into(), help: help.into(), kind, deep: false, words: "" }, v);
    let mut rows = vec![];
    // The last one that shows something stays.
    if !one.on || all.iter().enumerate().any(|(j, s)| j != i && own(s)) {
        rows.push(row("on", "Use this screen", "", Kind::Switch, json!(one.on)));
    }
    if !one.on {
        return rows;
    }
    // What is in force is there to choose, whatever else there is.
    let mut sizes: Vec<(u32, u32)> = modes.iter().map(|m| (m.0, m.1)).collect();
    sizes.dedup();
    sizes.truncate(8);
    if !sizes.contains(&(one.width, one.height)) {
        sizes.push((one.width, one.height));
    }
    let mut rates: Vec<f64> = modes.iter().filter(|m| (m.0, m.1) == (one.width, one.height)).map(|m| m.2).collect();
    rates.dedup_by(|a, b| (*a - *b).abs() < 0.6);
    if rates.is_empty() {
        rates.push(one.rate);
    }
    let rate = rates.iter().copied().min_by(|a, b| (a - one.rate).abs().total_cmp(&(b - one.rate).abs())).unwrap_or(one.rate);
    let mut scales = vec![1.0, 1.25, 1.5, 1.75, 2.0];
    if !scales.contains(&one.scale) {
        scales.push(one.scale);
        scales.sort_by(f64::total_cmp);
    }
    let of = |all: Vec<(Value, String)>| Kind::Choice { of: all };
    rows.push(row("size", "Size", "", of(sizes.iter().map(|(w, h)| (json!(format!("{w}x{h}")), format!("{w} × {h}"))).collect()), json!(format!("{}x{}", one.width, one.height))));
    rows.push(row("rate", "Refreshes", "", of(rates.iter().map(|r| (json!(r), format!("{r:.0} Hz"))).collect()), json!(rate)));
    rows.push(row("scale", "Everything larger", "", of(scales.iter().map(|v| (json!(v), format!("{:.0} %", v * 100.0))).collect()), json!(one.scale)));
    rows.push(row("turn", "Turned", "", of(["No", "Left", "Upside down", "Right"].iter().enumerate().map(|(i, n)| (json!(i), (*n).to_owned())).collect()), json!(one.turn)));
    rows.push(row("vrr", "Follow the game's speed", "For screens with FreeSync or G-Sync", Kind::Switch, json!(one.vrr)));
    let others: Vec<(Value, String)> = all.iter().enumerate().filter(|(j, s)| *j != i && own(s)).map(|(_, s)| (json!(s.name), s.name.clone())).collect();
    if !others.is_empty() {
        rows.push(row("mirror", "Shows", "", of(std::iter::once((json!(""), "Itself".to_owned())).chain(others).collect()), json!(one.mirror)));
    }
    rows
}

/// One thing about a screen. The others move up where that leaves a gap.
pub fn change(all: &mut Vec<Screen>, i: usize, modes: &[Mode], key: &str, v: &Value) -> Result<(), String> {
    let mut new = all.clone();
    let one = new.get_mut(i).ok_or("there is no such screen")?;
    match key {
        "on" => {
            one.on = v == true;
            // Off since the login it has no size that Hyprland could tell.
            if one.on && (one.width == 0 || one.height == 0) && let Some(best) = modes.first() {
                (one.width, one.height, one.rate) = *best;
            }
        }
        "size" => {
            let (w, h) = v.as_str().and_then(|t| t.split_once('x')).and_then(|(w, h)| Some((w.parse().ok()?, h.parse().ok()?))).ok_or("that is not a size")?;
            let best = modes.iter().filter(|m| (m.0, m.1) == (w, h)).map(|m| m.2).max_by(f64::total_cmp);
            if best.is_none() && (w, h) != (one.width, one.height) {
                return Err("this screen does not have that size".into());
            }
            (one.width, one.height, one.rate) = (w, h, best.unwrap_or(one.rate));
        }
        "rate" => one.rate = v.as_f64().filter(|r| *r > 0.0).ok_or("that is not a rate")?,
        "scale" => one.scale = v.as_f64().filter(|s| (0.5..=4.0).contains(s)).ok_or("that is not a scale")?,
        "turn" => one.turn = v.as_u64().filter(|t| *t < 4).ok_or("that is not a turn")? as u8,
        "vrr" => one.vrr = v == true,
        "mirror" => one.mirror = v.as_str().ok_or("that is not a screen")?.into(),
        _ => return Err("there is no such option".into()),
    }
    let (name, mirror) = (one.name.clone(), one.mirror.clone());
    if !mirror.is_empty() && (mirror == name || !all.iter().any(|s| s.name == mirror && own(s))) {
        return Err(format!("{mirror} shows nothing of its own"));
    }
    // What showed the same as this one shows itself again.
    if !own(&new[i]) {
        new.iter_mut().filter(|s| s.mirror == name).for_each(|s| s.mirror.clear());
    }
    if !new.iter().any(own) {
        return Err("one screen must stay on".into());
    }
    settle(&mut new, i);
    *all = new;
    Ok(())
}

/// To one side of all the others, for the arrow keys.
pub fn aside(all: &mut [Screen], i: usize, dx: i64, dy: i64) {
    let Some((w, h)) = all.get(i).filter(|s| own(s)).map(Screen::size) else { return };
    let others = || all.iter().enumerate().filter(|(j, s)| *j != i && own(s)).map(|(_, s)| (s.x as f64, s.y as f64, s.size()));
    if others().next().is_none() {
        return;
    }
    let (mut x, mut y) = (all[i].x as f64, all[i].y as f64);
    if dx < 0 { x = others().map(|o| o.0).fold(f64::MAX, f64::min) - w }
    if dx > 0 { x = others().map(|o| o.0 + o.2.0).fold(f64::MIN, f64::max) }
    if dy < 0 { y = others().map(|o| o.1).fold(f64::MAX, f64::min) - h }
    if dy > 0 { y = others().map(|o| o.1 + o.2.1).fold(f64::MIN, f64::max) }
    (all[i].x, all[i].y) = (x.round() as i64, y.round() as i64);
    settle(all, i);
}

// A try ------------------------------------------------------------------------

/// How long there is to say that the new screens can be seen.
pub const TIME: Duration = Duration::from_secs(15);
const GUARD: &str = "--put-the-screens-back";

/// Not among the settings before somebody has seen it: whatever ends the window,
/// Hyprland or the whole computer meanwhile, the next start has the old screens.
#[derive(Serialize, Deserialize)]
struct Try {
    /// Milliseconds since 1970.
    until: u64,
    old: Vec<Screen>,
    new: Vec<Screen>,
}

fn now() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_millis() as u64)
}

/// Gone with the session.
fn note() -> Option<PathBuf> {
    std::env::var_os("XDG_RUNTIME_DIR").filter(|d| !d.is_empty()).map(|d| PathBuf::from(d).join("den-screens.json"))
}

fn read() -> Option<Try> {
    serde_json::from_slice(&std::fs::read(note()?).ok()?).ok()
}

/// Only one of all who want to end it gets it: the answer, the clock of the
/// window and the program that watches over it may come at once.
fn take() -> Option<Try> {
    let (at, mine) = (note()?, note()?.with_extension(format!("{}-{:?}", std::process::id(), std::thread::current().id())));
    std::fs::rename(&at, &mine).ok()?;
    let t = std::fs::read(&mine).ok().and_then(|t| serde_json::from_slice(&t).ok());
    let _ = std::fs::remove_file(&mine);
    t
}

fn show(all: &[Screen]) -> Result<(), String> {
    hypr::eval(&format!("(function() {} end)()", all.iter().map(Screen::lua).collect::<Vec<_>>().join(" ")))
}

fn back(t: &Try) -> Result<(), String> {
    // What Den and hyprland.lua say is as good, if these do not work any more.
    show(&t.old).or_else(|_| hypr::request("reload").map(|_| ()))
}

/// Shows the new screens for a while. Another program puts the old ones back,
/// so that it happens without this one as well.
pub fn attempt(old: &[Screen], new: &[Screen]) -> Result<(), String> {
    if !new.iter().any(own) {
        return Err("one screen must stay on".into());
    }
    if tried().is_some() {
        return Err("other screens are being tried just now".into());
    }
    let at = note().ok_or("Hyprland is not running")?;
    let t = Try { until: now() + TIME.as_millis() as u64, old: old.into(), new: new.into() };
    crate::desktop::write(&at, &serde_json::to_vec(&t).map_err(|e| e.to_string())?).map_err(|e| format!("{}: {e}", at.display()))?;
    // This program itself, also when another one has taken its place on the disk.
    use std::os::unix::process::CommandExt;
    let guard = Command::new("/proc/self/exe").arg(GUARD).process_group(0).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn();
    let done = match guard {
        Ok(mut child) => {
            std::thread::spawn(move || child.wait());
            show(new)
        }
        Err(e) => Err(format!("nobody could put the screens back: {e}")),
    };
    if done.is_err() && let Some(t) = take() {
        let _ = back(&t);
    }
    done
}

/// The first thing in `main`: whether this program is only here to put the
/// screens back. Then it has done so.
pub fn watch_over() -> bool {
    if std::env::args_os().nth(1).is_none_or(|a| a != GUARD) {
        return false;
    }
    // By a clock that nobody can set back.
    let since = std::time::Instant::now();
    while let Some((_, left)) = tried() {
        if left.is_zero() || since.elapsed() >= TIME {
            let _ = go_back();
        } else {
            std::thread::sleep(left.min(Duration::from_millis(250)));
        }
    }
    true
}

/// What is being tried, and how long still.
pub fn tried() -> Option<(Vec<Screen>, Duration)> {
    read().map(|t| (t.new, Duration::from_millis(t.until.saturating_sub(now())).min(TIME)))
}

/// Somebody sees it. Only now it is a setting, and one step to undo.
pub fn keep(s: &mut Store) -> Result<(), String> {
    let mut all = take().ok_or("the screens had gone back already")?.new;
    // Those of another desk are not plugged in now; how they were is not forgotten.
    let away: Vec<Screen> = s.screens().iter().filter(|o| !all.iter().any(|n| n.name == o.name)).cloned().collect();
    all.extend(away);
    s.set_screens(&all)
}

/// Whether there was something to go back from.
pub fn go_back() -> Result<bool, String> {
    take().map_or(Ok(false), |t| back(&t).map(|()| true))
}

// Never dark -------------------------------------------------------------------

/// What has to be lit because nothing else shows a picture: somebody switched the
/// built-in screen off at the desk, and has left the desk. `now` is what is plugged in.
pub fn to_light(saved: &[Screen], now: &[Plugged]) -> Vec<Screen> {
    // What Hyprland draws on when there is nothing.
    let real = || now.iter().filter(|p| !p.now.name.starts_with("FALLBACK"));
    if real().any(|p| own(&p.now)) {
        return vec![];
    }
    real().map(|p| {
        let kept = saved.iter().find(|s| s.name == p.now.name && s.width > 0).unwrap_or(&p.now);
        let (width, height, rate) = if kept.width > 0 { (kept.width, kept.height, kept.rate) } else { p.modes.first().copied().unwrap_or_default() };
        Screen { on: true, mirror: String::new(), width, height, rate, x: 0, y: 0, ..kept.clone() }
    }).take(1).collect()
}

/// For who watches: after the login and whenever a screen comes or goes. `lit` is
/// whether it had to light one; when there is another again, all is as it was chosen.
pub fn never_dark(saved: &[Screen], lit: &mut bool) {
    if saved.iter().all(|s| s.on) || tried().is_some() {
        return;
    }
    let now = plugged();
    if std::mem::take(lit) && now.iter().filter(|p| own(&p.now)).count() > 1 {
        let _ = show(saved);
        return;
    }
    let need = to_light(saved, &now);
    if !need.is_empty() {
        *lit = show(&need).is_ok();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_laptop_away_from_its_desk_is_not_dark() {
        let s = |name: &str, on: bool, width| Screen { name: name.into(), on, width, height: width / 2, rate: 60.0, x: 500, ..Screen::default() };
        let p = |now: Screen| Plugged { now, title: String::new(), modes: vec![(1920, 1080, 144.0), (1280, 720, 60.0)] };
        let saved = [s("eDP-1", false, 0), s("DP-1", true, 2560)];
        assert!(to_light(&saved, &[p(s("eDP-1", false, 0)), p(s("DP-1", true, 2560))]).is_empty(), "the desk has a picture");
        let lit = to_light(&saved, &[p(s("eDP-1", false, 0)), p(s("FALLBACK", true, 1920))]);
        assert_eq!(lit.iter().map(|s| (s.name.as_str(), s.on, s.width, s.rate, s.x)).collect::<Vec<_>>(), [("eDP-1", true, 1920, 144.0, 0)]);
        assert!(to_light(&saved, &[]).is_empty());
        assert!(Screen { on: true, ..s("X", true, 0) }.lua().contains("mode = \"preferred\""));
    }

    #[test]
    fn one_that_was_off_since_the_login_gets_a_size() {
        let mut all = three();
        (all[2].on, all[2].width, all[2].height) = (false, 0, 0);
        change(&mut all, 2, &[(2560, 1440, 120.0), (1920, 1080, 60.0)], "on", &json!(true)).unwrap();
        assert_eq!((all[2].width, all[2].rate), (2560, 120.0));
        let mut at = places(&all);
        at.sort_unstable();
        at.dedup();
        assert_eq!(at.len(), 3, "none lies on another: {all:?}");
    }

    fn three() -> Vec<Screen> {
        let s = |name: &str, x, width, height| Screen { name: name.into(), x, width, height, ..Screen::default() };
        vec![s("A", 0, 1920, 1080), s("B", 1920, 2560, 1440), s("C", 4480, 1920, 1080)]
    }

    fn places(all: &[Screen]) -> Vec<(i64, i64)> {
        all.iter().filter(|s| own(s)).map(|s| (s.x, s.y)).collect()
    }

    #[test]
    fn no_gap_stays_behind() {
        let mut all = three();
        change(&mut all, 1, &[], "on", &json!(false)).unwrap();
        assert_eq!(places(&all), [(0, 0), (1920, 0)]);
        change(&mut all, 1, &[], "on", &json!(true)).unwrap();
        assert_eq!(all.iter().filter(|s| own(s)).count(), 3);
        let mut all = three();
        change(&mut all, 1, &[], "scale", &json!(2.0)).unwrap();
        assert_eq!(places(&all), [(0, 0), (1920, 0), (3200, 0)]);
        let mut all = three();
        change(&mut all, 0, &[], "turn", &json!(1)).unwrap();
        assert_eq!((all[0].size(), all[1].x - all[0].x), ((1080.0, 1920.0), 1080));
    }

    #[test]
    fn the_last_one_stays() {
        let mut all = three();
        change(&mut all, 0, &[], "mirror", &json!("B")).unwrap();
        change(&mut all, 2, &[], "on", &json!(false)).unwrap();
        // A only shows what B does: without B there would be nothing, unless A is itself again.
        assert!(!choices(&all, 1, &[]).iter().any(|(s, _)| s.id == "screen:on"));
        change(&mut all, 1, &[], "on", &json!(false)).unwrap();
        assert_eq!((all[0].mirror.as_str(), places(&all)), ("", vec![(0, 0)]));
        let before = all.clone();
        assert!(change(&mut all, 0, &[], "on", &json!(false)).unwrap_err().contains("must stay on"));
        assert!(change(&mut all, 0, &[], "mirror", &json!("B")).is_err() && change(&mut all, 0, &[], "mirror", &json!("A")).is_err());
        assert_eq!(all, before);
        assert!(!choices(&all, 0, &[]).iter().any(|(s, _)| s.id == "screen:on"));
        assert_eq!(choices(&all, 1, &[]).len(), 1, "one that is off can only be switched on");
    }

    #[test]
    fn what_can_be_chosen() {
        let modes = [(1920, 1080, 144.0), (1920, 1080, 143.98), (1920, 1080, 60.0), (1280, 720, 60.0)];
        let mut all = three();
        (all[0].rate, all[0].scale) = (59.95, 1.2);
        let get = |all: &[Screen], key: &str| choices(all, 0, &modes).into_iter().find(|(s, _)| s.id == format!("screen:{key}")).map(|(s, v)| (match s.kind { Kind::Choice { of } => of.into_iter().map(|o| o.1).collect(), _ => vec![] }, v)).unwrap();
        assert_eq!(get(&all, "rate"), (vec!["144 Hz".into(), "60 Hz".into()], json!(60.0)));
        assert_eq!(get(&all, "scale").0, ["100 %", "120 %", "125 %", "150 %", "175 %", "200 %"]);
        assert_eq!(get(&all, "mirror").0, ["Itself", "B", "C"]);
        change(&mut all, 0, &modes, "size", &json!("1280x720")).unwrap();
        assert_eq!((all[0].width, all[0].rate), (1280, 60.0));
        for (key, v) in [("size", json!("9x9")), ("size", json!("x")), ("scale", json!(0)), ("turn", json!(9)), ("rate", json!(0)), ("evil", json!(1))] {
            assert!(change(&mut all, 0, &modes, key, &v).is_err(), "{key}");
        }
        assert!(change(&mut all, 7, &modes, "on", &json!(true)).is_err() && choices(&all, 7, &modes).is_empty());
    }

    #[test]
    fn arrow_keys_put_it_aside() {
        let mut all = three();
        aside(&mut all, 0, 1, 0);
        assert_eq!(places(&all), [(4480, 0), (0, 0), (2560, 0)]);
        aside(&mut all, 0, 0, -1);
        assert_eq!(all.iter().map(|s| s.y).min(), Some(0));
        assert!(all[0].y < all[2].y, "above the one it stood beside: {all:?}");
        let mut alone = vec![Screen::default()];
        aside(&mut alone, 0, 1, 0);
        assert_eq!(alone, [Screen::default()]);
    }
}
