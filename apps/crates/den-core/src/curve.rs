//! How Hyprland's animations run: their curves, the changes that can be made
//! to them, and the small films that show them. Nothing here draws.

use crate::settings::Store;
use crate::settings::desk::{ANIMS, Anim, Curve, styles};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::sync::LazyLock;

pub type Set = BTreeMap<String, Anim>;

/// Where a curve is at `t` of its time, both 0 to 1. May overshoot.
pub fn at(curve: &Curve, t: f32) -> f32 {
    let t = t.clamp(0.0, 1.0);
    match *curve {
        Curve::Bezier([x1, y1, x2, y2]) => {
            let part = |a: f32, b: f32, s: f32| 3.0 * (1.0 - s) * (1.0 - s) * s * a + 3.0 * (1.0 - s) * s * s * b + s * s * s;
            let (mut lo, mut hi) = (0.0, 1.0);
            for _ in 0..18 {
                let mid = (lo + hi) / 2.0;
                if part(x1, x2, mid) < t { lo = mid } else { hi = mid }
            }
            part(y1, y2, (lo + hi) / 2.0)
        }
        Curve::Spring([k, d]) => {
            if t >= 1.0 {
                return 1.0;
            }
            let w = k.max(1.0).sqrt();
            let z = d / (2.0 * w);
            // Until it has calmed down to a hundredth.
            let calm = 4.6 / (z.clamp(0.08, 1.0) * w);
            let swing = |s: f32| {
                if z < 1.0 {
                    let q = w * (1.0 - z * z).sqrt();
                    1.0 - (-z * w * s).exp() * ((q * s).cos() + z * w / q * (q * s).sin())
                } else {
                    1.0 - (1.0 + w * s) * (-w * s).exp()
                }
            };
            // The last hundredth is spread over all of it, instead of a jump at the end.
            swing(t * calm) - (swing(calm) - 1.0) * t
        }
    }
}

/// The curve in so many equal steps, for whoever cannot call [`at`] for each picture.
pub fn way(curve: &Curve, steps: usize) -> Vec<f32> {
    (0..=steps).map(|i| short(at(curve, i as f32 / steps as f32))).collect()
}

fn short(v: f32) -> f32 {
    (v * 1000.0).round() / 1000.0
}

/// What a drawing of a curve shows: 0 to 1, and room to overshoot.
pub const LOW: f32 = -0.35;
pub const HIGH: f32 = 1.55;

/// One of the two handles of a curve somewhere else, as far as it may go.
pub fn handle(mut c: [f32; 4], i: usize, x: f32, y: f32) -> [f32; 4] {
    let round = |v: f32| (v * 100.0).round() / 100.0;
    if let Some(at) = c.get_mut(i * 2..i * 2 + 2) {
        at[0] = round(x.clamp(0.0, 1.0));
        at[1] = round(y.clamp(LOW + 0.05, HIGH - 0.05));
    }
    c
}

pub const CURVES: [(&str, Curve); 7] = [
    ("Glide", Curve::Bezier([0.23, 1.0, 0.32, 1.0])),
    ("Even", Curve::Bezier([0.65, 0.0, 0.35, 1.0])),
    ("Straight", Curve::Bezier([0.5, 0.5, 0.5, 0.5])),
    ("Overshoot", Curve::Bezier([0.34, 1.45, 0.64, 1.0])),
    ("Spring", Curve::Spring([238.0, 24.0])),
    ("Bouncy", Curve::Spring([220.0, 13.0])),
    ("Rubber", Curve::Spring([160.0, 7.0])),
];

/// Least, most and step: tenths of a second, stiffness, damping.
pub const TIME: (f64, f64, f64) = (0.5, 20.0, 0.1);
pub const STIFFNESS: (f64, f64, f64) = (20.0, 600.0, 1.0);
pub const DAMPING: (f64, f64, f64) = (2.0, 60.0, 1.0);

/// Whole sets of animations: name, a few words, and the set.
pub static STYLES: LazyLock<Vec<(&'static str, &'static str, Set)>> = LazyLock::new(styles);

/// Until something is chosen Hyprland is close to "Smooth".
pub fn current(s: &Store) -> &Set {
    let kept = s.animations();
    if kept.is_empty() { &STYLES[0].2 } else { kept }
}

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Edit {
    Style(usize),
    /// Everything slower or faster.
    Scale(f32),
    On(bool),
    Time(f64),
    Curve(Curve),
    How(String),
}

/// The set after an edit, and what to call it when undoing. All but the first
/// two are about the one animation that is `chosen`.
pub fn edited(now: &Set, chosen: &str, e: &Edit) -> Option<(String, Set)> {
    if let Edit::Style(i) = e {
        let (name, _, set) = STYLES.get(*i)?;
        return Some((format!("{name} animations"), set.clone()));
    }
    let mut all = now.clone();
    if let Edit::Scale(by) = e {
        all.values_mut().for_each(|a| a.time = (a.time * by).clamp(0.3, 30.0));
        return Some(("Animation speed".into(), all));
    }
    let a = all.get_mut(chosen)?;
    match e {
        Edit::On(on) => a.on = *on,
        Edit::Time(t) => a.time = t.clamp(TIME.0, TIME.1) as f32,
        Edit::Curve(c) => a.curve = *c,
        Edit::How(s) => a.style.clone_from(s),
        Edit::Style(_) | Edit::Scale(_) => return None,
    }
    let name = ANIMS.iter().find(|x| x.0 == chosen)?.1;
    Some((name.into(), all))
}

// ---- the film ----

/// A window comes, a workspace slides, and the window leaves; then again.
pub const FILM: f32 = 3.2;
const OPENS: f32 = 0.25;
const SLIDES: f32 = 1.25;
pub const CLOSES: f32 = 2.2;

#[derive(Clone, PartialEq, Debug)]
pub struct Shot<'a> {
    /// How much of the window is there, and the style it comes or goes in.
    pub shown: f32,
    pub how: &'a str,
    /// How far the next workspace has come, and in which style.
    pub space: f32,
    pub slide: &'a str,
}

/// The film of a set after `time` seconds, from any start.
pub fn film(set: &Set, time: f32) -> Shot<'_> {
    let t = time.rem_euclid(FILM);
    let run = |leaf: &str, from: f32| {
        let Some(a) = set.get(leaf) else { return (1.0, "") };
        // A little slower than it is, to be seen.
        let length = if a.on { (a.time / 10.0 * 1.6).clamp(0.05, 1.3) } else { 0.001 };
        (at(&a.curve, (t - from) / length), a.style.as_str())
    };
    let ((open, how), (space, slide)) = (run("windowsIn", OPENS), run("workspaces", SLIDES));
    let (close, out) = run("windowsOut", CLOSES);
    let closing = t > CLOSES;
    Shot { shown: if t < OPENS { 0.0 } else if closing { 1.0 - close } else { open }, how: if closing { out } else { how }, space: if t < SLIDES { 0.0 } else { space }, slide }
}

/// The whole film in equal steps, to be played without asking again: how much
/// of the window is there, and how far the workspace has come.
pub fn reel(set: &Set, steps: usize) -> (Vec<f32>, Vec<f32>) {
    // The end belongs to this film, not to the beginning of the next.
    (0..=steps).map(|i| film(set, (i as f32 / steps as f32 * FILM).min(FILM - 0.001))).map(|s| (short(s.shown), short(s.space))).unzip()
}

/// `popin 87%` begins at 0.87 of its size; nothing for a style that does not grow.
pub fn popin(style: &str) -> Option<f32> {
    style.strip_prefix("popin ")?.trim_end_matches('%').parse::<f32>().ok().map(|p| p / 100.0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn curves_begin_and_end_right() {
        for c in [Curve::Bezier([0.23, 1.0, 0.32, 1.0]), Curve::Bezier([0.5, 0.5, 0.5, 0.5]), Curve::Spring([238.0, 24.0]), Curve::Spring([160.0, 7.0]), Curve::Spring([100.0, 60.0])] {
            assert!(at(&c, 0.0).abs() < 0.01 && (at(&c, 1.0) - 1.0).abs() < 0.01, "{c:?}");
        }
        assert!((at(&Curve::Bezier([0.5, 0.5, 0.5, 0.5]), 0.3) - 0.3).abs() < 0.02, "a straight line");
        assert!((0..100).any(|i| at(&Curve::Spring([160.0, 7.0]), i as f32 / 100.0) > 1.2), "bounces");
        let w = way(&CURVES[0].1, 60);
        assert_eq!((w.len(), w[0], w[60]), (61, 0.0, 1.0));
        for (name, c) in CURVES {
            assert!((at(&c, 0.9999) - 1.0).abs() < 0.001, "{name} ends without a jump");
        }
    }

    #[test]
    fn handles_stay_where_they_can_be_reached() {
        let c = [0.1, 0.2, 0.3, 0.4];
        assert_eq!(handle(c, 0, -3.0, 9.0), [0.0, 1.5, 0.3, 0.4]);
        assert_eq!(handle(c, 1, 0.777, -9.0), [0.1, 0.2, 0.78, -0.3]);
        assert_eq!(handle(c, 2, 0.5, 0.5), c, "there are two");
    }

    #[test]
    fn an_edit_is_about_one_animation_or_all() {
        let now = &STYLES[0].2;
        let (name, all) = edited(now, "border", &Edit::On(false)).unwrap();
        assert_eq!((name.as_str(), all["border"].on, all["fade"] == now["fade"]), ("Border colour", false, true));
        assert_eq!(edited(now, "fade", &Edit::Time(900.0)).unwrap().1["fade"].time, 20.0);
        let (_, all) = edited(now, "", &Edit::Scale(100.0)).unwrap();
        assert!(all.values().all(|a| a.time == 30.0));
        assert_eq!(edited(now, "", &Edit::Style(8)).unwrap().0, "Off animations");
        assert!(edited(now, "nothing", &Edit::On(true)).is_none() && edited(now, "", &Edit::Style(99)).is_none());
        // As the window says it.
        let e: Edit = serde_json::from_str(r#"{"curve":{"spring":[200.0,9.0]}}"#).unwrap();
        assert_eq!(e, Edit::Curve(Curve::Spring([200.0, 9.0])));
    }

    #[test]
    fn a_film_opens_slides_and_closes() {
        let set = &STYLES[0].2;
        assert_eq!((film(set, 0.1).shown, film(set, 0.1).space), (0.0, 0.0));
        assert!(film(set, 1.24).shown > 0.98 && film(set, 2.19).space > 0.98);
        assert!(film(set, 3.19).shown < 0.05, "it is gone before it begins again");
        assert!((film(set, 0.7 + FILM * 5.0).shown - film(set, 0.7).shown).abs() < 0.001);
        let (shown, space) = reel(set, 160);
        assert_eq!((shown.len(), shown[0], space[160]), (161, 0.0, 1.0));
        // Switched off, it is there at once.
        assert_eq!(film(&STYLES[8].2, OPENS + 0.01).shown, 1.0);
        assert_eq!((popin("popin 87%"), popin("slide")), (Some(0.87), None));
    }
}
