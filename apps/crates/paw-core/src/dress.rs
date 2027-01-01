//! A window's picture as Hyprland shows it: round corners one can see through, the
//! border, and a shadow. What Hyprland gives of a window alone has none of them.

use crate::desk::Place;
use crate::take::{How, Shot};
use den_core::hypr;
use image::{Rgba, RgbaImage};
use serde_json::Value;

/// What Hyprland knows about one window.
#[derive(Clone, PartialEq, Debug, Default)]
pub struct Window {
    /// What Wayland knows it by.
    pub stable: String,
    /// All of it, also what is beyond the edge of the screen.
    pub place: Place,
    /// In the desk's units, as all here.
    pub rounding: f64,
    /// 2 is a circle, more is squarer.
    pub power: f64,
    pub border: f64,
    /// Red, green, blue and how solid, from one side to the other.
    pub colors: Vec<[f32; 4]>,
    /// Of the way from the first colour to the last.
    pub angle: f64,
}

/// `ee00e0f0 ff102030 45deg`: solid, red, green, blue.
fn gradient(words: &str) -> (Vec<[f32; 4]>, f64) {
    let (mut colors, mut angle) = (vec![], 0.0);
    for w in words.split_whitespace() {
        if let Some(deg) = w.strip_suffix("deg") {
            angle = deg.parse().unwrap_or(0.0);
        } else if let Ok(n) = u32::from_str_radix(w, 16) {
            let [a, r, g, b] = n.to_be_bytes().map(|b| f32::from(b) / 255.0);
            colors.push([r, g, b, a]);
        }
    }
    (colors, angle)
}

impl Window {
    pub fn ask(id: &str) -> Result<Self, String> {
        let clients = hypr::json("clients")?;
        let c = clients.as_array().into_iter().flatten().find(|c| c["address"] == id).ok_or("that window is not there any more")?;
        let n = |v: &Value| v.as_f64().unwrap_or(0.0);
        let get = |what: &str| hypr::json(&format!("getprop address:{id} {what}")).map(|v| v[what].clone()).unwrap_or_default();
        let place = Place { x: n(&c["at"][0]), y: n(&c["at"][1]), w: n(&c["size"][0]), h: n(&c["size"][1]) };
        let mut w = Self { stable: c["stableId"].as_str().unwrap_or_default().into(), place, power: 2.0, ..Self::default() };
        // One that fills the screen has no corners and no border.
        if c["fullscreen"].as_i64().unwrap_or(0) < 2 {
            let active = hypr::json("activewindow").is_ok_and(|a| a["address"] == id);
            w.rounding = n(&get("rounding")).max(0.0);
            w.power = get("rounding_power").as_f64().unwrap_or(2.0).clamp(1.0, 10.0);
            w.border = n(&get("border_size")).max(0.0);
            let which = if active { "active_border_color" } else { "inactive_border_color" };
            (w.colors, w.angle) = gradient(get(which).as_str().unwrap_or_default());
        }
        Ok(w)
    }
}

/// How much of a pixel is within a box with round corners, 0 to 1.
fn inside(x: f64, y: f64, w: f64, h: f64, r: f64, power: f64) -> f64 {
    let r = r.min(w / 2.0).min(h / 2.0);
    let (dx, dy) = ((r - x).max(x - (w - r)), (r - y).max(y - (h - r)));
    let off = if dx > 0.0 && dy > 0.0 && r > 0.0 { (dx.powf(power) + dy.powf(power)).powf(1.0 / power) - r } else { (dx - r).max(dy - r) };
    (0.5 - off).clamp(0.0, 1.0)
}

/// How much of a soft box is at a place along one side: the sum below a bell curve.
fn soft(x: f64, from: f64, to: f64, width: f64) -> f64 {
    let below = |v: f64| 1.0 / (1.0 + (-1.7 * v / width).exp());
    below(x - from) - below(x - to)
}

/// One colour above another, both see-through as much as they are.
fn above(top: [f32; 4], below: [f32; 4]) -> [f32; 4] {
    let a = top[3] + below[3] * (1.0 - top[3]);
    if a <= 0.0 {
        return [0.0; 4];
    }
    let mix = |i: usize| (top[i] * top[3] + below[i] * below[3] * (1.0 - top[3])) / a;
    [mix(0), mix(1), mix(2), a]
}

/// The same for a picture of a window that was cut out of one of the desk.
pub fn on(shot: Shot, id: &str, how: &How) -> Result<Shot, String> {
    let (image, more) = dress(shot.image, shot.scale, &Window::ask(id)?, how.border, how.shadow);
    let p = shot.place;
    Ok(Shot { image, place: Place { x: p.x - more, y: p.y - more, w: p.w + more * 2.0, h: p.h + more * 2.0 }, ..shot })
}

/// Says too how much wider it is now on each side, in the desk's units.
pub fn dress(im: RgbaImage, scale: f64, about: &Window, border: bool, shadow: bool) -> (RgbaImage, f64) {
    let line = if border && !about.colors.is_empty() { (about.border * scale).round() } else { 0.0 };
    let deep = if shadow { (12.0 * scale).round() } else { 0.0 };
    let more = line + deep * 3.0;
    let (w, h) = (f64::from(im.width()), f64::from(im.height()));
    let r = (about.rounding * scale).round();
    if more == 0.0 && r == 0.0 {
        return (im, 0.0);
    }
    let round = |at: f64, r: f64| if r > 0.0 { r + at } else { 0.0 };
    // Hyprland's own way from one colour to the next.
    let turn = about.angle.rem_euclid(360.0).to_radians();
    let color = |x: f64, y: f64| {
        use std::f64::consts::{FRAC_PI_2, PI};
        let (x, y) = (x / (w + line * 2.0), y / (h + line * 2.0));
        let (x, y, turn) = match turn {
            t if t > PI + FRAC_PI_2 => (x, 1.0 - y, 2.0 * PI - t),
            t if t > PI => (1.0 - x, 1.0 - y, t - PI),
            t if t > FRAC_PI_2 => (1.0 - x, y, PI - t),
            t => (x, y, t),
        };
        let last = about.colors.len() - 1;
        let at = ((y * turn.sin() + x * (1.0 - turn.sin())) * last as f64).clamp(0.0, last as f64);
        let (i, part) = ((at as usize).min(last.saturating_sub(1)), at.fract() as f32);
        let part = if at >= last as f64 { 1.0 } else { part };
        let (a, b) = (about.colors[i], about.colors[(i + 1).min(last)]);
        std::array::from_fn::<f32, 4, _>(|c| a[c] * (1.0 - part) + b[c] * part)
    };
    let out = RgbaImage::from_fn((w + more * 2.0) as u32, (h + more * 2.0) as u32, |px, py| {
        let (x, y) = (f64::from(px) + 0.5 - more, f64::from(py) + 0.5 - more);
        let within = inside(x, y, w, h, r, about.power);
        let mut c = [0.0; 4];
        // The middle, which is most of it, stays as it is.
        if within < 1.0 {
            let whole = inside(x + line, y + line, w + line * 2.0, h + line * 2.0, round(line, r), about.power);
            if deep > 0.0 && whole < 1.0 {
                let dark = 0.55 * soft(x, 0.0, w, deep) * soft(y - deep * 0.5, 0.0, h, deep) * (1.0 - whole);
                c = [0.0, 0.0, 0.0, dark as f32];
            }
            if line > 0.0 {
                let mut edge = color(x + line, y + line);
                edge[3] *= (whole - within).max(0.0) as f32;
                c = above(edge, c);
            }
        }
        if within > 0.0 && x > 0.0 && y > 0.0 && x < w && y < h {
            let p = im.get_pixel(px - more as u32, py - more as u32);
            if within >= 1.0 {
                return *p;
            }
            let mut p: [f32; 4] = p.0.map(|v| f32::from(v) / 255.0);
            // Beside its border, so the two parts of the pixel add up.
            p[3] *= within as f32;
            let a = p[3] + c[3];
            if a > 0.0 {
                c = [0, 1, 2, 3].map(|i| if i == 3 { a.min(1.0) } else { (p[i] * p[3] + c[i] * c[3]) / a });
            }
        }
        Rgba(c.map(|v| (v * 255.0).round() as u8))
    });
    (out, more / scale)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn about(rounding: f64, border: f64) -> Window {
        Window { rounding, border, power: 2.0, colors: vec![[1.0, 0.0, 0.0, 1.0]], ..Window::default() }
    }

    #[test]
    fn what_hyprland_says_of_colours() {
        let (c, a) = gradient("ee00e0f0 ff102030 45deg");
        assert_eq!((c.len(), a), (2, 45.0));
        assert_eq!(c[0].map(|v| (v * 255.0).round() as u8), [0x00, 0xe0, 0xf0, 0xee]);
        assert_eq!(gradient(""), (vec![], 0.0));
    }

    #[test]
    fn corners_border_and_shadow() {
        let im = || RgbaImage::from_pixel(100, 60, Rgba([0, 200, 0, 255]));
        let (plain, more) = dress(im(), 1.0, &about(0.0, 0.0), false, false);
        assert_eq!((plain.dimensions(), more), ((100, 60), 0.0));
        let (round, more) = dress(im(), 1.0, &about(10.0, 2.0), false, false);
        assert_eq!((round.dimensions(), more), ((100, 60), 0.0));
        assert_eq!((round.get_pixel(0, 0)[3], round.get_pixel(99, 59)[3], round.get_pixel(50, 0).0, round.get_pixel(0, 30).0), (0, 0, [0, 200, 0, 255], [0, 200, 0, 255]));
        let (lined, more) = dress(im(), 2.0, &about(5.0, 2.0), true, false);
        assert_eq!((lined.dimensions(), more), ((108, 68), 2.0));
        assert_eq!((lined.get_pixel(0, 0)[3], lined.get_pixel(50, 0).0, lined.get_pixel(1, 30).0, lined.get_pixel(50, 4).0), (0, [255, 0, 0, 255], [255, 0, 0, 255], [0, 200, 0, 255]));
        // Nothing shows through where the line meets the window.
        assert!((0..108).all(|x| (4..64).all(|y| lined.get_pixel(x, y)[3] > 250 || !(8..100).contains(&x))));
        let (dark, more) = dress(im(), 1.0, &about(10.0, 0.0), false, true);
        assert_eq!((dark.dimensions(), more), ((172, 132), 36.0));
        assert!(dark.get_pixel(86, 97)[3] > 60 && dark.get_pixel(0, 0)[3] < 4 && dark.get_pixel(86, 131)[3] < 25);
        assert!(dark.get_pixel(86, 97)[3] > dark.get_pixel(86, 34)[3], "the light comes from above");
        assert_eq!(dark.get_pixel(86, 66).0, [0, 200, 0, 255]);
    }

    #[test]
    fn a_border_of_two_colours() {
        let w = Window { colors: vec![[1.0, 0.0, 0.0, 1.0], [0.0, 0.0, 1.0, 1.0]], ..about(0.0, 4.0) };
        let (im, _) = dress(RgbaImage::new(100, 60), 1.0, &w, true, false);
        assert!(im.get_pixel(0, 30)[0] > 250 && im.get_pixel(107, 30)[2] > 250 && im.get_pixel(54, 0)[0].abs_diff(127) < 4);
        assert_eq!(im.get_pixel(50, 30)[3], 0, "a window one can see through stays so");
        let (up, _) = dress(RgbaImage::new(100, 60), 1.0, &Window { angle: 90.0, ..w }, true, false);
        assert!(up.get_pixel(54, 0)[0] > 250 && up.get_pixel(54, 67)[2] > 250);
    }
}
