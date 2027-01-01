//! Marks on a picture, drawn without a window. Each mark becomes a tile, a small
//! picture that lies on the large one. The window shows these tiles and the file
//! is made of them, so what is saved is what was seen.

use ab_glyph::{Font, FontArc, FontVec, OutlineCurve, Point, ScaleFont, VariableFont, point};
use ab_glyph_rasterizer::Rasterizer;
use image::{Rgba, RgbaImage, imageops};
use serde::{Deserialize, Serialize};
use std::sync::{Arc, Mutex, PoisonError};

pub type At = (f32, f32);
pub type Ink = [u8; 3];

#[derive(Clone, Copy, PartialEq, Eq, Debug, Default, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Tool {
    #[default]
    Arrow,
    Line,
    Box,
    Ellipse,
    Pen,
    /// Colours what is under it and leaves it readable.
    Marker,
    Text,
    /// A step: they count themselves, in their order.
    Number,
    /// These two are made from the picture itself and can sometimes be undone…
    Blur,
    Mosaic,
    /// …this one is a flat colour, and cannot.
    Cover,
    /// Everything else gets darker.
    Spot,
    /// A bubble that shows a place larger. From the place to the bubble.
    Lens,
    /// One sign of the font.
    Stamp,
}

#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Mark {
    pub id: u64,
    pub tool: Tool,
    /// In the picture's pixels. Two for most, one for words and steps, many for the pen.
    pub at: Vec<At>,
    pub ink: Ink,
    pub width: f32,
    /// How much of the inside is filled, from 0 to 1. Behind words it is a plate.
    pub fill: f32,
    /// From 0, not there, to 1.
    pub clear: f32,
    pub shadow: bool,
    /// Of an arrow: at the end, at both ends, open, or from a dot.
    pub head: Head,
    /// Of letters, steps, signs, and half as wide as a bubble.
    pub size: f32,
    /// Of blur, mosaic, darkness and bubble, from 0 to 1.
    pub force: f32,
    /// In degrees, around its middle.
    pub turn: f32,
    pub words: String,
    /// Letters as in code.
    pub mono: bool,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug, Default, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Head {
    #[default]
    End,
    Both,
    Open,
    Dot,
}

/// A piece that lies on the picture, with its corner there.
#[derive(Clone, Debug)]
pub struct Tile {
    pub x: u32,
    pub y: u32,
    pub image: RgbaImage,
    /// How dark all around it gets.
    pub around: f32,
}

/// Where a mark is to be taken hold of: before it was turned.
#[derive(Clone, Copy, PartialEq, Debug, Default, Serialize)]
pub struct Hold {
    pub x: f32,
    pub y: f32,
    pub w: f32,
    pub h: f32,
    pub turn: f32,
}

// ---- letters ----

/// For words, for code, and for signs. What a font lacks another one has.
pub struct Fonts {
    words: Option<FontArc>,
    mono: Option<FontArc>,
    more: Mutex<Vec<(char, Option<FontArc>)>>,
}

fn load(file: &str, index: &str, bold: bool) -> Option<FontArc> {
    // The upper half of the number names a style of a variable font.
    let mut f = FontVec::try_from_vec_and_index(std::fs::read(file).ok()?, index.parse::<u32>().unwrap_or(0) & 0xffff).ok()?;
    if bold {
        f.set_variation(b"wght", 700.0);
    }
    Some(FontArc::new(f))
}

fn matching(what: &str) -> Option<FontArc> {
    let out = std::process::Command::new("fc-match").args(["-f", "%{file}|%{index}", what]).output().ok()?;
    let out = String::from_utf8(out.stdout).ok()?;
    let (file, index) = out.trim().rsplit_once('|')?;
    load(file, index, true)
}

impl Fonts {
    /// By family, or the file of one.
    pub fn new(words: &str, mono: &str) -> Self {
        let one = |f: &str| if f.starts_with('/') { load(f, "0", true) } else { matching(&format!("{f}:bold")) };
        Self { words: one(words), mono: one(mono), more: Mutex::default() }
    }

    fn of(&self, c: char, mono: bool) -> Option<FontArc> {
        let first = if mono { [&self.mono, &self.words] } else { [&self.words, &self.mono] };
        if let Some(f) = first.into_iter().flatten().find(|f| f.glyph_id(c).0 != 0) {
            return Some(f.clone());
        }
        if c.is_control() {
            return None;
        }
        let mut more = self.more.lock().unwrap_or_else(PoisonError::into_inner);
        if let Some((_, f)) = more.iter().find(|m| m.0 == c) {
            return f.clone();
        }
        let f = more.iter().filter_map(|m| m.1.as_ref()).find(|f| f.glyph_id(c).0 != 0).cloned().or_else(|| matching(&format!(":bold:charset={:x}", u32::from(c))));
        more.push((c, f.clone()));
        f
    }

    /// `size` is that of the letter M's square, as Qt counts it.
    fn scale(f: &FontArc, size: f32) -> f32 {
        size * f.height_unscaled() / f.units_per_em().unwrap_or(1000.0)
    }

    fn step(&self, c: char, size: f32, mono: bool) -> f32 {
        self.of(c, mono).map_or(size * 0.5, |f| f.as_scaled(Self::scale(&f, size)).h_advance(f.glyph_id(c)))
    }

    fn wide(&self, line: &str, size: f32, mono: bool) -> f32 {
        line.chars().map(|c| self.step(c, size, mono)).sum()
    }

    /// How large words are.
    pub fn room(&self, words: &str, size: f32, mono: bool) -> (f32, f32) {
        (words.split('\n').map(|l| self.wide(l, size, mono)).fold(size * 0.3, f32::max), words.split('\n').count() as f32 * self.lead(size, mono))
    }

    /// From one line to the next, as Qt has it: whole pixels above and below.
    fn lead(&self, size: f32, mono: bool) -> f32 {
        let f = if mono { self.mono.as_ref() } else { self.words.as_ref() };
        f.map_or(size * 1.3, |f| {
            let s = f.as_scaled(Self::scale(f, size));
            s.ascent().ceil() + (-s.descent()).ceil() + s.line_gap()
        })
    }
}

// ---- places ----

fn sub(a: At, b: At) -> At {
    (a.0 - b.0, a.1 - b.1)
}
fn half(a: At, b: At) -> At {
    ((a.0 + b.0) / 2.0, (a.1 + b.1) / 2.0)
}
/// A point turned around another one, in degrees.
pub fn turned(p: At, c: At, by: f32) -> At {
    if by == 0.0 {
        return p;
    }
    let ((s, k), (x, y)) = (by.to_radians().sin_cos(), sub(p, c));
    (c.0 + x * k - y * s, c.1 + x * s + y * k)
}

impl Mark {
    fn ends(&self) -> (At, At) {
        (self.at.first().copied().unwrap_or_default(), self.at.last().copied().unwrap_or_default())
    }

    /// Radius of a step.
    fn round(&self) -> f32 {
        self.size * 0.85
    }

    /// Where it is, before it was turned and without what goes beyond: shadows, thick lines.
    pub fn hold(&self, fonts: &Fonts) -> Hold {
        let (a, b) = self.ends();
        let (x, y, w, h) = match self.tool {
            Tool::Text | Tool::Stamp => {
                let (w, h) = fonts.room(&self.words, self.size, self.mono || self.tool == Tool::Stamp);
                (a.0, a.1, w, h)
            }
            Tool::Number => (a.0 - self.round(), a.1 - self.round(), self.round() * 2.0, self.round() * 2.0),
            Tool::Lens => (b.0 - self.size, b.1 - self.size, self.size * 2.0, self.size * 2.0),
            _ => {
                let e = self.at.iter().fold((f32::MAX, f32::MAX, f32::MIN, f32::MIN), |e, p| (e.0.min(p.0), e.1.min(p.1), e.2.max(p.0), e.3.max(p.1)));
                if e.2 < e.0 { (0.0, 0.0, 0.0, 0.0) } else { (e.0, e.1, e.2 - e.0, e.3 - e.1) }
            }
        };
        Hold { x, y, w, h, turn: if self.turns() { self.turn } else { 0.0 } }
    }

    /// The others have two ends to take hold of.
    pub fn turns(&self) -> bool {
        matches!(self.tool, Tool::Box | Tool::Ellipse | Tool::Text | Tool::Blur | Tool::Mosaic | Tool::Cover | Tool::Spot | Tool::Stamp)
    }

    /// Elsewhere on another picture: where each point goes, how much larger all is, and how it is turned.
    pub fn mapped(&self, fonts: &Fonts, to: impl Fn(At) -> At, grow: f32, turn: f32, mirror: bool) -> Mark {
        let mut m = self.clone();
        (m.width, m.size) = (self.width * grow, self.size * grow);
        let turned = if mirror { -self.turn } else { self.turn };
        if matches!(self.tool, Tool::Text | Tool::Stamp) {
            // Words stay readable: only their middle goes there.
            let (was, now) = (self.hold(fonts), m.hold(fonts));
            let c = to((was.x + was.w / 2.0, was.y + was.h / 2.0));
            m.at = vec![(c.0 - now.w / 2.0, c.1 - now.h / 2.0)];
            m.turn = turned + turn;
        } else {
            // A corner stays a corner: a quarter turn swaps the sides.
            m.at = self.at.iter().map(|p| to(*p)).collect();
            m.turn = turned;
        }
        m.turn = (m.turn + 180.0).rem_euclid(360.0) - 180.0;
        m
    }

    /// Is this point on it, or within `reach`?
    pub fn hit(&self, fonts: &Fonts, p: At, reach: f32) -> bool {
        let (a, b) = self.ends();
        match self.tool {
            Tool::Arrow | Tool::Line => arrow(self, p) <= reach,
            Tool::Pen | Tool::Marker => curve(&self.at).windows(2).any(|w| off(p, w[0], w[1]) <= self.stroke() / 2.0 + reach) || off(p, a, a) <= self.stroke() / 2.0 + reach,
            Tool::Box | Tool::Ellipse if self.fill <= 0.0 => area(self, self.hold(fonts), p).abs() <= self.width / 2.0 + reach,
            Tool::Lens => off(p, b, b) <= self.size + reach || off(p, a, a) <= self.size / self.zoom() + reach,
            _ => area(self, self.hold(fonts), p) <= reach,
        }
    }

    fn stroke(&self) -> f32 {
        if self.tool == Tool::Marker { self.width * 3.6 } else { self.width }
    }

    /// How much larger a bubble shows.
    pub fn zoom(&self) -> f32 {
        1.5 + self.force.clamp(0.0, 1.0) * 4.5
    }

    /// How many pixels of the picture become one.
    fn grain(&self) -> f32 {
        let f = self.force.clamp(0.0, 1.0);
        if self.tool == Tool::Blur { 5.0 + f * 24.0 } else { 6.0 + f * 28.0 }.round()
    }
}

/// How far a point is from a line between two others.
fn off(p: At, a: At, b: At) -> f32 {
    let ((dx, dy), (px, py)) = (sub(b, a), sub(p, a));
    let t = ((px * dx + py * dy) / (dx * dx + dy * dy).max(1e-6)).clamp(0.0, 1.0);
    (px - t * dx).hypot(py - t * dy)
}

/// How far a point is outside of a form; below 0 it is inside.
fn polygon<const N: usize>(p: At, v: [At; N]) -> f32 {
    let (mut d, mut sign) = (f32::MAX, 1.0);
    for i in 0..N {
        let (a, b) = (v[i], v[(i + N - 1) % N]);
        d = d.min(off(p, a, b));
        let (e, w) = (sub(b, a), sub(p, a));
        let c = [p.1 >= a.1, p.1 < b.1, e.0 * w.1 > e.1 * w.0];
        if c == [true; 3] || c == [false; 3] {
            sign = -sign;
        }
    }
    d * sign
}

fn arrow(m: &Mark, p: At) -> f32 {
    let (a, b) = m.ends();
    let (d, long, r) = (sub(b, a), sub(b, a).0.hypot(sub(b, a).1), m.width / 2.0);
    if m.tool == Tool::Line || long < 0.5 {
        return off(p, a, b) - r;
    }
    let (u, reach) = ((d.0 / long, d.1 / long), (m.width * 3.0 + 7.0).min(long * 0.7));
    // From one tip, backwards by `far` and to the side by `side`.
    let from = |tip: At, way: f32, far: f32, side: f32| (tip.0 - u.0 * far * way - u.1 * side, tip.1 - u.1 * far * way + u.0 * side);
    let soft = (m.width * 0.22).min(reach * 0.12);
    let head = |tip: At, way: f32| polygon(p, [from(tip, way, soft, 0.0), from(tip, way, reach, reach * 0.52), from(tip, way, reach * 0.8, 0.0), from(tip, way, reach, -reach * 0.52)]) - soft;
    match m.head {
        Head::End => (off(p, a, from(b, 1.0, reach * 0.75, 0.0)) - r).min(head(b, 1.0)),
        Head::Both => (off(p, from(a, -1.0, (reach * 0.75).min(long / 2.0), 0.0), from(b, 1.0, (reach * 0.75).min(long / 2.0), 0.0)) - r).min(head(b, 1.0)).min(head(a, -1.0)),
        Head::Open => off(p, a, b).min(off(p, b, from(b, 1.0, reach * 0.95, reach * 0.62))).min(off(p, b, from(b, 1.0, reach * 0.95, -reach * 0.62))) - r,
        Head::Dot => (off(p, a, from(b, 1.0, reach * 0.75, 0.0)) - r).min(head(b, 1.0)).min(off(p, a, a) - m.width * 1.25 - 2.0),
    }
}

/// How far a point is outside of the place of a mark; below 0 it is inside.
fn area(m: &Mark, h: Hold, p: At) -> f32 {
    let c = (h.x + h.w / 2.0, h.y + h.h / 2.0);
    let (x, y) = sub(turned(p, c, -h.turn), c);
    let (w, t) = ((h.w / 2.0).max(0.01), (h.h / 2.0).max(0.01));
    match m.tool {
        Tool::Ellipse => {
            let (k, l) = ((x / w).hypot(y / t), (x / (w * w)).hypot(y / (t * t)));
            if l < 1e-9 { -w.min(t) } else { k * (k - 1.0) / l }
        }
        Tool::Number => x.hypot(y) - w,
        _ => {
            let r = match m.tool {
                Tool::Box => m.width * 0.5,
                Tool::Spot => 10.0,
                _ => 0.0,
            }.min(w).min(t);
            let q = (x.abs() - w + r, y.abs() - t + r);
            q.0.max(0.0).hypot(q.1.max(0.0)) + q.0.max(q.1).min(0.0) - r
        }
    }
}

/// A drawn line without the corners of single points.
fn curve(at: &[At]) -> Vec<At> {
    if at.len() < 3 {
        return at.to_vec();
    }
    let mut out = vec![at[0]];
    for w in at.windows(3) {
        let (a, b, c) = (if w[0] == at[0] { w[0] } else { half(w[0], w[1]) }, w[1], half(w[1], w[2]));
        let n = (sub(b, a).0.hypot(sub(b, a).1) + sub(c, b).0.hypot(sub(c, b).1)).sqrt().ceil().clamp(1.0, 24.0) as usize;
        out.extend((1..=n).map(|i| {
            let t = i as f32 / n as f32;
            half2(half2(a, b, t), half2(b, c, t), t)
        }));
    }
    out.push(at[at.len() - 1]);
    out
}
fn half2(a: At, b: At, t: f32) -> At {
    (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
}

// ---- drawing ----

/// All rows of a picture, on several cores when it is large.
fn rows(im: &mut RgbaImage, paint: impl Fn(u32, &mut [u8]) + Sync) {
    let (w, h) = im.dimensions();
    let (line, many) = (w as usize * 4, if w as usize * (h as usize) < 60_000 { 1 } else { std::thread::available_parallelism().map_or(1, |n| n.get().min(8)) });
    if line == 0 {
        return;
    }
    let part = (h as usize).div_ceil(many).max(1);
    std::thread::scope(|s| {
        for (i, piece) in im.chunks_mut(part * line).enumerate() {
            let paint = &paint;
            let mut work = move || piece.chunks_mut(line).enumerate().for_each(|(y, row)| paint((i * part + y) as u32, row));
            if many == 1 { work() } else { s.spawn(work); }
        }
    });
}

/// A colour over another one, both see-through perhaps.
fn over(p: &mut [u8], c: [f32; 3], a: f32) {
    if a <= 0.0 {
        return;
    }
    let below = f32::from(p[3]) / 255.0 * (1.0 - a);
    let all = a + below;
    for i in 0..3 {
        p[i] = ((c[i] * a + f32::from(p[i]) * below) / all).round() as u8;
    }
    p[3] = (all * 255.0).round() as u8;
}

fn light(c: Ink) -> f32 {
    f32::from(c[0]) * 0.299 + f32::from(c[1]) * 0.587 + f32::from(c[2]) * 0.114
}

/// Dark or light, whichever can be read on it.
fn on(c: Ink) -> Ink {
    if light(c) > 140.0 { [10, 14, 24] } else { [255; 3] }
}
fn full(c: Ink) -> [f32; 3] {
    c.map(f32::from)
}
fn smooth(from: f32, to: f32, v: f32) -> f32 {
    let t = ((v - from) / (to - from)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}
/// How much of a pixel something fills that is so far away.
fn cover(d: f32) -> f32 {
    (0.5 - d).clamp(0.0, 1.0)
}

/// The pixels from here to there that the picture has: corner and size.
fn within(size: (u32, u32), lo: At, hi: At) -> Option<(u32, u32, u32, u32)> {
    let c = |v: f32, max: u32| v.clamp(0.0, max as f32) as u32;
    let (x, y) = (c(lo.0.floor(), size.0), c(lo.1.floor(), size.1));
    let (w, h) = (c(hi.0.ceil(), size.0).saturating_sub(x), c(hi.1.ceil(), size.1).saturating_sub(y));
    (w > 0 && h > 0).then_some((x, y, w, h))
}

/// Around a place that is turned, with some room.
fn span(h: Hold, more: f32) -> (At, At) {
    let c = (h.x + h.w / 2.0, h.y + h.h / 2.0);
    let all = [(h.x, h.y), (h.x + h.w, h.y), (h.x, h.y + h.h), (h.x + h.w, h.y + h.h)].map(|p| turned(p, c, h.turn));
    let (lo, hi) = all.iter().fold(((f32::MAX, f32::MAX), (f32::MIN, f32::MIN)), |(l, g), p| ((l.0.min(p.0), l.1.min(p.1)), (g.0.max(p.0), g.1.max(p.1))));
    ((lo.0 - more, lo.1 - more), (hi.0 + more, hi.1 + more))
}

/// How soft a shadow is, and how far it falls.
fn shade(m: &Mark) -> (f32, f32) {
    if m.shadow { (3.0 + m.width * 0.8, 1.0 + m.width * 0.35) } else { (0.0, 0.0) }
}

/// Lines and what they enclose. `d` says how far a point is from both.
fn shape(size: (u32, u32), m: &Mark, bounds: (At, At), d: impl Fn(At) -> (f32, f32) + Sync) -> Option<Tile> {
    let (soft, fall) = shade(m);
    let more = soft + fall + 1.5;
    let (x, y, w, h) = within(size, (bounds.0.0 - more, bounds.0.1 - more), (bounds.1.0 + more, bounds.1.1 + more))?;
    let mut image = RgbaImage::new(w, h);
    let ink = full(m.ink);
    // An oval's distance is a guess, and a drawn line's ends at its reach.
    let sure = match m.tool { Tool::Pen => 0.0, Tool::Ellipse => 0.4, _ => 1.0 };
    rows(&mut image, |py, row| {
        let mut px = 0;
        while px < w as usize {
            let p = ((x + px as u32) as f32 + 0.5, (y + py) as f32 + 0.5);
            let (line, inside) = d(p);
            // So far there is nothing.
            let free = (if m.fill > 0.0 { line.min(inside) } else { line } - more) * sure;
            if free > 1.0 {
                px += free as usize;
                continue;
            }
            let out = &mut row[px * 4..px * 4 + 4];
            if m.shadow {
                let (l, i) = d((p.0, p.1 - fall));
                let far = if m.fill > 0.5 { l.min(i) } else { l };
                over(out, [0.0; 3], 0.5 * m.clear * (1.0 - smooth(-soft, soft, far)));
            }
            over(out, ink, cover(inside) * m.fill * m.clear * (1.0 - cover(line)) + cover(line) * m.clear);
            px += 1;
        }
    });
    Some(Tile { x, y, image, around: 0.0 })
}

/// How far every pixel is from a drawn line, up to `reach`.
struct Field {
    from: (f32, f32),
    w: usize,
    d: Vec<f32>,
}

impl Field {
    fn new(line: &[At], bounds: (At, At), reach: f32) -> Self {
        let from = (bounds.0.0.floor(), bounds.0.1.floor());
        let (w, h) = ((bounds.1.0 - from.0).ceil().max(1.0) as usize + 1, (bounds.1.1 - from.1).ceil().max(1.0) as usize + 1);
        let mut d = vec![1e6_f32; w * h];
        let only = [line[0], line[0]];
        for s in (if line.len() < 2 { &only[..] } else { line }).windows(2) {
            let edge = |v: f32, max: usize| v.clamp(0.0, max as f32) as usize;
            let (x0, x1) = (edge(s[0].0.min(s[1].0) - from.0 - reach, w), edge(s[0].0.max(s[1].0) - from.0 + reach + 1.0, w));
            for y in edge(s[0].1.min(s[1].1) - from.1 - reach, h)..edge(s[0].1.max(s[1].1) - from.1 + reach + 1.0, h) {
                for x in x0..x1 {
                    let new = off((from.0 + x as f32 + 0.5, from.1 + y as f32 + 0.5), s[0], s[1]);
                    let old = &mut d[y * w + x];
                    *old = old.min(new);
                }
            }
        }
        Self { from, w, d }
    }
    fn at(&self, p: At) -> f32 {
        let (x, y) = (p.0 - self.from.0, p.1 - self.from.1);
        if x < 0.0 || y < 0.0 || x as usize >= self.w { 1e6 } else { self.d.get(y as usize * self.w + x as usize).copied().unwrap_or(1e6) }
    }
}

/// The middle values of a picture, one for each `grain` by `grain` pixels, for a part of it.
fn grains(base: &RgbaImage, grain: u32, (x0, y0, x1, y1): (i64, i64, i64, i64)) -> Vec<[f32; 3]> {
    let (w, h) = (i64::from(base.width()), i64::from(base.height()));
    let g = i64::from(grain);
    let across = (x1 - x0) as usize;
    let mut out = vec![[0.0; 3]; across * (y1 - y0) as usize];
    let many = std::thread::available_parallelism().map_or(1, |n| n.get().min(8));
    let part = ((y1 - y0) as usize).div_ceil(many).max(1);
    std::thread::scope(|s| {
        for (i, piece) in out.chunks_mut(part * across).enumerate() {
            s.spawn(move || for (n, one) in piece.iter_mut().enumerate() {
                // Beyond the edge it goes on as it was at the edge.
                let (cx, cy) = ((x0 + (n % across) as i64).clamp(0, (w - 1) / g), (y0 + (i * part + n / across) as i64).clamp(0, (h - 1) / g));
                let (mut sum, mut count) = ([0u64; 3], 0u64);
                for y in cy * g..((cy + 1) * g).min(h) {
                    let row = &base.as_raw()[((y * w + cx * g) * 4) as usize..((y * w + ((cx + 1) * g).min(w)) * 4) as usize];
                    for p in row.chunks_exact(4) {
                        for k in 0..3 {
                            sum[k] += u64::from(p[k]);
                        }
                        count += 1;
                    }
                }
                *one = sum.map(|v| v as f32 / count.max(1) as f32);
            });
        }
    });
    out
}

/// Blur or mosaic, made of the picture's own pixels. The grid is that of the
/// picture, so nothing swims while the mark is moved.
fn veil(base: &RgbaImage, m: &Mark, h: Hold) -> Option<Tile> {
    let (lo, hi) = span(h, 1.0);
    let (x, y, w, t) = within(base.dimensions(), lo, hi)?;
    let g = m.grain() as u32;
    let (gx, gy) = (i64::from(x / g) - 2, i64::from(y / g) - 2);
    let area_ = (gx, gy, i64::from((x + w) / g) + 4, i64::from((y + t) / g) + 4);
    let small = grains(base, g, area_);
    let across = (area_.2 - gx) as usize;
    let mut image = RgbaImage::new(w, t);
    // The four weights of a smooth curve through neighbours.
    let weights = |t: f32| [(1.0 - t).powi(3) / 6.0, (3.0 * t * t * t - 6.0 * t * t + 4.0) / 6.0, (-3.0 * t * t * t + 3.0 * t * t + 3.0 * t + 1.0) / 6.0, t * t * t / 6.0];
    let columns: Vec<(usize, [f32; 4])> = (0..w).map(|px| {
        let c = ((x + px) as f32 + 0.5) / g as f32 - 0.5 - gx as f32;
        (c as usize - 1, weights(c.fract()))
    }).collect();
    let soft = m.tool == Tool::Blur;
    rows(&mut image, |py, row| {
        let c = ((y + py) as f32 + 0.5) / g as f32 - 0.5 - gy as f32;
        let (cy, wy) = (c as usize - 1, weights(c.fract()));
        // Down first, once for the whole row.
        let line: Vec<[f32; 3]> = if soft { (0..across).map(|i| [0, 1, 2].map(|k| (0..4).map(|j| small[(cy + j) * across + i][k] * wy[j]).sum())).collect() } else { vec![] };
        for (px, out) in row.chunks_exact_mut(4).enumerate() {
            let at = ((x + px as u32) as f32 + 0.5, (y + py) as f32 + 0.5);
            // The edge covers whole pixels: nothing may shine through half of one.
            let d = area(m, h, at);
            if d >= 0.5 {
                continue;
            }
            let c = if soft {
                let (cx, wx) = &columns[px];
                [0, 1, 2].map(|k| (0..4).map(|j| line[cx + j][k] * wx[j]).sum::<f32>())
            } else {
                small[(i64::from((y + py) / g) - gy) as usize * across + (i64::from((x + px as u32) / g) - gx) as usize]
            };
            out.copy_from_slice(&[c[0].round() as u8, c[1].round() as u8, c[2].round() as u8, 255]);
        }
    });
    Some(Tile { x, y, image, around: 0.0 })
}

/// How much of each pixel letters fill, in a rectangle of the picture.
fn letters(fonts: &Fonts, m: &Mark, words: &str, at: At, middle: (At, f32), (x, y, w, h): (u32, u32, u32, u32)) -> Vec<f32> {
    let mut ink = Rasterizer::new(w as usize, h as usize);
    let mono = m.mono || m.tool == Tool::Stamp;
    let lead = fonts.lead(m.size, mono);
    for (n, line) in words.split('\n').enumerate() {
        let mut pen = at.0;
        for c in line.chars() {
            let Some(f) = fonts.of(c, mono) else { continue };
            let id = f.glyph_id(c);
            let s = f.as_scaled(Fonts::scale(&f, m.size));
            let (sx, sy) = (s.h_scale_factor(), s.v_scale_factor());
            // In the middle of its line, whichever font has it.
            let base = at.1 + (n as f32 + 0.5) * lead + (s.ascent() + s.descent()) / 2.0;
            let to = |p: Point| {
                let q = turned((pen + p.x * sx, base - p.y * sy), middle.0, middle.1);
                point(q.0 - x as f32, q.1 - y as f32)
            };
            for curve in f.outline(id).into_iter().flat_map(|o| o.curves) {
                match curve {
                    OutlineCurve::Line(a, b) => ink.draw_line(to(a), to(b)),
                    OutlineCurve::Quad(a, b, c) => ink.draw_quad(to(a), to(b), to(c)),
                    OutlineCurve::Cubic(a, b, c, d) => ink.draw_cubic(to(a), to(b), to(c), to(d)),
                }
            }
            pen += fonts.step(c, m.size, mono);
        }
    }
    let mut out = vec![0.0; (w * h) as usize];
    ink.for_each_pixel(|i, a| if let Some(o) = out.get_mut(i) { *o = a.clamp(0.0, 1.0) });
    out
}

/// Fatter by `r` pixels.
fn fat(mask: &[f32], w: usize, r: f32) -> Vec<f32> {
    let (n, h) = (r.ceil() as i64, mask.len() / w.max(1));
    let near: Vec<(i64, i64, f32)> = (-n..=n).flat_map(|y| (-n..=n).map(move |x| (x, y))).map(|(x, y)| (x, y, (r + 0.5 - (x as f32).hypot(y as f32)).clamp(0.0, 1.0))).filter(|p| p.2 > 0.0).collect();
    let mut out = mask.to_vec();
    for (i, v) in mask.iter().enumerate().filter(|(_, v)| **v > 0.02) {
        let (x, y) = ((i % w) as i64, (i / w) as i64);
        for (dx, dy, a) in &near {
            let (nx, ny) = (x + dx, y + dy);
            if nx >= 0 && ny >= 0 && nx < w as i64 && ny < h as i64 {
                let o = &mut out[ny as usize * w + nx as usize];
                *o = o.max(v * a);
            }
        }
    }
    out
}

/// Words, signs and steps.
fn written(size: (u32, u32), fonts: &Fonts, m: &Mark, h: Hold, number: usize) -> Option<Tile> {
    let rim = (m.size * 0.09).clamp(1.8, 8.0);
    let (soft, fall) = if m.shadow { (rim * 1.6, rim * 0.6) } else { (0.0, 0.0) };
    let step = m.tool == Tool::Number;
    // The plate has room beside the words.
    let plate = if step { 0.0 } else if m.fill > 0.0 { m.size * 0.34 } else { 0.0 };
    let (lo, hi) = span(h, plate + rim + soft + fall + 2.0);
    let r @ (x, y, w, t) = within(size, lo, hi)?;
    let c = (h.x + h.w / 2.0, h.y + h.h / 2.0);
    let text = if step { number.to_string() } else { m.words.clone() };
    let mask = if step {
        let mut small = Mark { size: m.size * if text.len() > 2 { 0.72 } else { 0.95 }, ..m.clone() };
        small.mono = true;
        let room = fonts.room(&text, small.size, true);
        letters(fonts, &small, &text, (c.0 - room.0 / 2.0, c.1 - room.1 / 2.0), (c, 0.0), r)
    } else {
        letters(fonts, m, &text, (h.x, h.y), (c, h.turn), r)
    };
    let plated = step || m.fill > 0.0;
    let halo = if m.shadow && !plated { fat(&mask, w as usize, rim) } else { vec![] };
    let mut image = RgbaImage::new(w, t);
    let (ink, contrast) = (full(m.ink), full(on(m.ink)));
    let wide = Hold { x: h.x - plate, y: h.y - plate * 0.3, w: h.w + plate * 2.0, h: h.h + plate * 0.6, turn: h.turn };
    // As a box it has corners of its own.
    let form = Mark { tool: if step { Tool::Number } else { Tool::Box }, width: m.size * 0.5, ..Mark::default() };
    rows(&mut image, |py, row| {
        for (px, out) in row.chunks_exact_mut(4).enumerate() {
            let i = (py * w) as usize + px;
            let p = ((x + px as u32) as f32 + 0.5, (y + py) as f32 + 0.5);
            if plated {
                let d = area(&form, wide, p);
                let fill = if step { 1.0 } else { m.fill };
                if m.shadow {
                    over(out, [0.0; 3], 0.5 * fill * m.clear * (1.0 - smooth(-soft, soft, area(&form, wide, (p.0, p.1 - fall)))));
                }
                if step {
                    over(out, contrast, cover(d - rim) * 0.9 * m.clear);
                }
                over(out, ink, cover(d) * fill * m.clear);
                over(out, contrast, mask[i] * m.clear);
            } else {
                if let Some(a) = halo.get(i) {
                    over(out, contrast, a * 0.85 * m.clear);
                }
                over(out, ink, mask[i] * m.clear);
            }
        }
    });
    Some(Tile { x, y, image, around: 0.0 })
}

/// A part of the picture with some tiles on it.
fn below(base: &RgbaImage, tiles: &[Option<Arc<Tile>>], (x, y, w, h): (u32, u32, u32, u32)) -> RgbaImage {
    let mut part = imageops::crop_imm(base, x, y, w, h).to_image();
    tiles.iter().flatten().for_each(|t| lay(&mut part, (x, y), t));
    part
}

/// Puts a tile on a part of the picture that begins at `from`.
fn lay(part: &mut RgbaImage, from: (u32, u32), t: &Tile) {
    let (w, tw, th) = (part.width(), t.image.width(), t.image.height());
    rows(part, |py, row| {
        let y = from.1 + py;
        let on = y >= t.y && y < t.y + th;
        if !on && t.around <= 0.0 {
            return;
        }
        let (a, b) = if on { (t.x.saturating_sub(from.0).min(w), (t.x + tw).saturating_sub(from.0).min(w)) } else { (w, w) };
        if t.around > 0.0 {
            row.chunks_exact_mut(4).enumerate().filter(|(px, _)| *px < a as usize || *px >= b as usize).for_each(|(_, out)| over(out, [0.0; 3], t.around));
        }
        for px in a..b {
            let p = t.image.get_pixel(from.0 + px - t.x, y - t.y).0;
            let out = &mut row[px as usize * 4..px as usize * 4 + 4];
            if p[3] == 255 { out.copy_from_slice(&p) } else { over(out, [f32::from(p[0]), f32::from(p[1]), f32::from(p[2])], f32::from(p[3]) / 255.0) }
        }
    });
}

fn marker(base: &RgbaImage, m: &Mark, under: &[Option<Arc<Tile>>]) -> Option<Tile> {
    let (line, r) = (curve(&m.at), m.stroke() / 2.0);
    let (lo, hi) = span(Mark { width: 0.0, tool: Tool::Pen, ..m.clone() }.hold(&NONE), r + 1.5);
    let part = within(base.dimensions(), lo, hi)?;
    let mut image = below(base, under, part);
    let field = Field::new(&line, (lo, hi), r + 1.0);
    let at = |x: usize, y: usize| ((part.0 as usize + x) as f32 + 0.5, (part.1 as usize + y) as f32 + 0.5);
    let (mut sum, mut count) = (0.0, 1.0);
    for (i, p) in image.pixels().enumerate().step_by(7) {
        if field.at(at(i % part.2 as usize, i / part.2 as usize)) < r {
            sum += light([p[0], p[1], p[2]]);
            count += 1.0;
        }
    }
    // On something bright it takes light away, as ink does. In the dark it has to give some.
    let bright = smooth(85.0, 150.0, sum / count);
    rows(&mut image, |y, row| {
        for (x, out) in row.chunks_exact_mut(4).enumerate() {
            let a = cover(field.at(at(x, y as usize)) - r);
            for k in 0..3 {
                let (c, ink) = (f32::from(out[k]), f32::from(m.ink[k]));
                out[k] = ((c * ink / 255.0) * bright + (c + (255.0 - c * 0.4) * ink / 255.0 * 0.45).min(255.0) * (1.0 - bright)).round() as u8;
            }
            out[3] = (a * m.clear * f32::from(out[3])).round() as u8;
        }
    });
    Some(Tile { x: part.0, y: part.1, image, around: 0.0 })
}

static NONE: Fonts = Fonts { words: None, mono: None, more: Mutex::new(Vec::new()) };

fn lens(base: &RgbaImage, m: &Mark, under: &[Option<Arc<Tile>>]) -> Option<Tile> {
    let ((a, b), z, r) = (m.ends(), m.zoom(), m.size.max(8.0));
    let small = r / z;
    let part = within(base.dimensions(), (a.0 - small - 2.0, a.1 - small - 2.0), (a.0 + small + 3.0, a.1 + small + 3.0))?;
    let from = below(base, under, part);
    let see = |p: At| {
        let (x, y) = ((p.0 - part.0 as f32 - 0.5).clamp(0.0, part.2 as f32 - 1.0), (p.1 - part.1 as f32 - 0.5).clamp(0.0, part.3 as f32 - 1.0));
        let (x0, y0, tx, ty) = (x as u32, y as u32, x.fract(), y.fract());
        let q = |dx: u32, dy: u32| from.get_pixel((x0 + dx).min(part.2 - 1), (y0 + dy).min(part.3 - 1)).0.map(f32::from);
        let (c, d, e, f) = (q(0, 0), q(1, 0), q(0, 1), q(1, 1));
        [0, 1, 2].map(|k| (c[k] * (1.0 - tx) + d[k] * tx) * (1.0 - ty) + (e[k] * (1.0 - tx) + f[k] * tx) * ty)
    };
    let rim = (m.width * 0.7).max(1.5);
    let (soft, fall) = if m.shadow { (r * 0.16 + 4.0, r * 0.06 + 2.0) } else { (0.0, 0.0) };
    let more = |c: At, r: f32| ((c.0 - r, c.1 - r), (c.0 + r, c.1 + r));
    let ((l, t), (l2, t2)) = (more(a, small + rim + 2.0).0, more(b, r + rim + soft + fall + 2.0).0);
    let ((g, u), (g2, u2)) = (more(a, small + rim + 2.0).1, more(b, r + rim + soft + fall + 2.0).1);
    let (x, y, w, h) = within(base.dimensions(), (l.min(l2), t.min(t2)), (g.max(g2), u.max(u2)))?;
    let mut image = RgbaImage::new(w, h);
    let far = off(a, b, b);
    let ink = full(m.ink);
    rows(&mut image, |py, row| {
        for (px, out) in row.chunks_exact_mut(4).enumerate() {
            let p = ((x + px as u32) as f32 + 0.5, (y + py) as f32 + 0.5);
            let (big, little) = (off(p, b, b), off(p, a, a));
            // From the place to its bubble, a beam as wide as both.
            if far > r + small {
                let u = (sub(b, a).0 / far, sub(b, a).1 / far);
                let (along, side) = (sub(p, a).0 * u.0 + sub(p, a).1 * u.1, (sub(p, a).1 * u.0 - sub(p, a).0 * u.1).abs());
                let wide = small + (r - small) * (along / far);
                if along > 0.0 && along < far && little > small {
                    over(out, ink, (cover(side - wide) * 0.13 + cover((side - wide).abs() - rim * 0.3) * 0.55) * m.clear);
                }
            }
            over(out, ink, cover((little - small).abs() - rim * 0.45) * m.clear);
            if m.shadow {
                over(out, [0.0; 3], 0.5 * m.clear * (1.0 - smooth(-soft, soft, off((p.0, p.1 - fall), b, b) - r)));
            }
            let inside = cover(big - r);
            if inside > 0.0 {
                over(out, see((a.0 + (p.0 - b.0) / z, a.1 + (p.1 - b.1) / z)), inside);
            }
            over(out, ink, cover((big - r).abs() - rim / 2.0) * m.clear);
        }
    });
    Some(Tile { x, y, image, around: 0.0 })
}

fn spots(size: (u32, u32), marks: &[Mark], i: usize) -> Option<Tile> {
    // All of them are one darkness, and the lowest has it.
    if marks[..i].iter().any(|m| m.tool == Tool::Spot) {
        return None;
    }
    let all: Vec<(&Mark, Hold)> = marks.iter().filter(|m| m.tool == Tool::Spot).map(|m| (m, m.hold(&NONE))).collect();
    let dark = 0.25 + marks[i].force.clamp(0.0, 1.0) * 0.65;
    let bounds = all.iter().map(|(_, h)| span(*h, 2.0)).fold(((f32::MAX, f32::MAX), (f32::MIN, f32::MIN)), |(l, g), (a, b)| ((l.0.min(a.0), l.1.min(a.1)), (g.0.max(b.0), g.1.max(b.1))));
    let Some((x, y, w, h)) = within(size, bounds.0, bounds.1) else { return Some(Tile { x: 0, y: 0, image: RgbaImage::new(1, 1), around: dark }) };
    let mut image = RgbaImage::new(w, h);
    rows(&mut image, |py, row| {
        for (px, out) in row.chunks_exact_mut(4).enumerate() {
            let p = ((x + px as u32) as f32 + 0.5, (y + py) as f32 + 0.5);
            let d = all.iter().map(|(m, h)| area(m, *h, p)).fold(f32::MAX, f32::min);
            out[3] = ((1.0 - cover(d)) * dark * 255.0).round() as u8;
        }
    });
    Some(Tile { x, y, image, around: (dark * 255.0).round() / 255.0 })
}

/// One mark, over those before it. `under` are their tiles.
pub fn draw(base: &RgbaImage, marks: &[Mark], i: usize, under: &[Option<Arc<Tile>>], fonts: &Fonts) -> Option<Tile> {
    let (m, size) = (&marks[i], base.dimensions());
    if m.at.is_empty() || m.at.iter().any(|p| !p.0.is_finite() || !p.1.is_finite()) {
        return None;
    }
    let h = m.hold(fonts);
    match m.tool {
        Tool::Arrow | Tool::Line => shape(size, m, span(h, m.width * 2.2 + 6.0), |p| (arrow(m, p), 1e6)),
        Tool::Box | Tool::Ellipse => shape(size, m, span(h, m.width / 2.0), |p| {
            let d = area(m, h, p);
            (d.abs() - m.width / 2.0, d)
        }),
        Tool::Pen => {
            let reach = m.width / 2.0 + shade(m).0 + shade(m).1 + 2.0;
            let field = Field::new(&curve(&m.at), span(h, reach), reach);
            shape(size, m, span(h, m.width / 2.0), |p| (field.at(p) - m.width / 2.0, 1e6))
        }
        Tool::Marker => marker(base, m, under),
        Tool::Text | Tool::Stamp => (!m.words.trim().is_empty()).then(|| written(size, fonts, m, h, 0)).flatten(),
        Tool::Number => written(size, fonts, m, h, 1 + marks[..i].iter().filter(|m| m.tool == Tool::Number).count()),
        Tool::Blur | Tool::Mosaic => veil(base, m, h),
        Tool::Cover => {
            let (lo, hi) = span(h, 1.0);
            let (x, y, w, t) = within(size, lo, hi)?;
            let mut image = RgbaImage::new(w, t);
            rows(&mut image, |py, row| {
                for (px, out) in row.chunks_exact_mut(4).enumerate() {
                    if area(m, h, ((x + px as u32) as f32 + 0.5, (y + py) as f32 + 0.5)) < 0.5 {
                        out.copy_from_slice(&[m.ink[0], m.ink[1], m.ink[2], 255]);
                    }
                }
            });
            Some(Tile { x, y, image, around: 0.0 })
        }
        Tool::Spot => spots(size, marks, i),
        Tool::Lens => lens(base, m, under),
    }
}

/// Does this mark look different when another one below it changes?
pub fn leans(m: &Mark) -> bool {
    matches!(m.tool, Tool::Marker | Tool::Lens)
}

/// The tiles of all marks, the lowest first.
pub fn tiles(base: &RgbaImage, marks: &[Mark], fonts: &Fonts) -> Vec<Option<Arc<Tile>>> {
    (0..marks.len()).fold(vec![], |mut all, i| {
        let new = draw(base, marks, i, &all, fonts).map(Arc::new);
        all.push(new);
        all
    })
}

/// A part of the picture with everything on it: corner and size.
pub fn all(base: &RgbaImage, tiles: &[Option<Arc<Tile>>], part: (u32, u32, u32, u32)) -> RgbaImage {
    below(base, tiles, part)
}

// ---- round the picture ----

#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Back {
    /// From one colour of the theme to another.
    #[default]
    Theme,
    /// A picture, which fills it.
    Wall,
    Plain,
    /// Nothing: see-through.
    None,
}

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Frame {
    pub on: bool,
    pub back: Back,
    /// For the theme's shades; `from` alone when it is plain.
    pub from: Ink,
    pub to: Ink,
    pub wall: String,
    /// These from 0 to 1.
    pub pad: f32,
    pub round: f32,
    pub shadow: f32,
}

impl Default for Frame {
    fn default() -> Self {
        Self { on: false, back: Back::Theme, from: [0, 200, 220], to: [10, 14, 24], wall: String::new(), pad: 0.4, round: 0.4, shadow: 0.55 }
    }
}

impl Frame {
    /// How much goes round a picture of this size, in its pixels.
    pub fn pad(&self, (w, h): (u32, u32)) -> u32 {
        if !self.on { return 0 }
        (w.max(h) as f32 * 0.14 * self.pad.clamp(0.0, 1.0)).round().clamp(0.0, 400.0) as u32
    }
    pub fn corner(&self, (w, h): (u32, u32)) -> f32 {
        if !self.on { return 0.0 }
        (w.min(h) as f32 / 2.0).min(self.round.clamp(0.0, 1.0) * (12.0 + w.min(h) as f32 * 0.045))
    }
}

/// What goes round a picture of this size, `z` times as large, with a hole where the picture is.
/// `paper` is what shows where nothing is; without it that is see-through.
pub fn around(size: (u32, u32), f: &Frame, z: f32, wall: Option<&RgbaImage>, paper: Option<Ink>) -> RgbaImage {
    let (pad, r) = (f.pad(size) as f32 * z, f.corner(size) * z);
    let (w, h) = (size.0 as f32 * z, size.1 as f32 * z);
    let (fw, fh) = (((w + pad * 2.0).round() as u32).max(1), ((h + pad * 2.0).round() as u32).max(1));
    // How far outside of the picture a point is; below 0 it is inside.
    let out = |x: f32, y: f32| {
        let q = ((x - fw as f32 / 2.0).abs() - w / 2.0 + r, (y - fh as f32 / 2.0).abs() - h / 2.0 + r);
        q.0.max(0.0).hypot(q.1.max(0.0)) + q.0.max(q.1).min(0.0) - r
    };
    let wall = wall.filter(|_| f.back == Back::Wall).map(|w| {
        let k = (fw as f32 / w.width() as f32).max(fh as f32 / w.height() as f32);
        let (cw, ch) = (((fw as f32 / k) as u32).clamp(1, w.width()), ((fh as f32 / k) as u32).clamp(1, w.height()));
        let part = imageops::crop_imm(w, (w.width() - cw) / 2, (w.height() - ch) / 2, cw, ch).to_image();
        imageops::resize(&part, fw, fh, imageops::FilterType::Triangle)
    });
    let mut im = RgbaImage::new(fw, fh);
    let soft = (pad * 0.8).max(1.0);
    rows(&mut im, |y, row| {
        for (x, p) in row.chunks_exact_mut(4).enumerate() {
            let (px, py) = (x as f32 + 0.5, y as f32 + 0.5);
            let d = out(px, py);
            let inside = cover(d);
            if inside >= 1.0 {
                continue;
            }
            match (&f.back, &wall) {
                (Back::Wall, Some(w)) => p.copy_from_slice(&w.get_pixel(x as u32, y).0),
                (Back::None, _) => if let Some(c) = paper { p.copy_from_slice(&[c[0], c[1], c[2], 255]) },
                (Back::Plain, _) => p.copy_from_slice(&[f.from[0], f.from[1], f.from[2], 255]),
                _ => {
                    let t = (px / fw as f32 + py / fh as f32) / 2.0;
                    let c = [0, 1, 2].map(|i| (f32::from(f.from[i]) * (1.0 - t) + f32::from(f.to[i]) * t).round() as u8);
                    p.copy_from_slice(&[c[0], c[1], c[2], 255]);
                }
            }
            if f.shadow > 0.0 && pad > 0.0 {
                let far = out(px, py - pad * 0.14).max(0.0) / soft;
                over(p, [0.0; 3], f.shadow.min(1.0) * (1.0 - far).clamp(0.0, 1.0).powi(2));
            }
            p[3] = (f32::from(p[3]) * (1.0 - inside)).round() as u8;
        }
    });
    im
}

/// The picture with what goes round it.
pub fn framed(im: RgbaImage, f: &Frame, wall: Option<&RgbaImage>) -> RgbaImage {
    if !f.on {
        return im;
    }
    let (size, pad) = (im.dimensions(), f.pad(im.dimensions()));
    let ring = around(size, f, 1.0, wall, None);
    let mut out = RgbaImage::new(ring.width(), ring.height());
    rows(&mut out, |y, row| {
        for (x, p) in row.chunks_exact_mut(4).enumerate() {
            let (x, q) = (x as u32, ring.get_pixel(x as u32, y).0);
            let mine = (x >= pad && y >= pad && x < pad + size.0 && y < pad + size.1).then(|| im.get_pixel(x - pad, y - pad).0);
            match mine {
                // Under the edge of the ring only as much of the picture as the corner leaves.
                Some(c) => {
                    let a = f32::from(q[3]) / 255.0;
                    let inside = if f.back == Back::None { corner(size, f, x - pad, y - pad) } else { 1.0 };
                    p.copy_from_slice(&[c[0], c[1], c[2], (f32::from(c[3]) * inside).round() as u8]);
                    over(p, [f32::from(q[0]), f32::from(q[1]), f32::from(q[2])], a);
                }
                None => p.copy_from_slice(&q),
            }
        }
    });
    out
}

/// How much of a pixel lies inside of the round corners.
fn corner(size: (u32, u32), f: &Frame, x: u32, y: u32) -> f32 {
    let (w, h, r) = (size.0 as f32, size.1 as f32, f.corner(size));
    let q = ((x as f32 + 0.5 - w / 2.0).abs() - w / 2.0 + r, (y as f32 + 0.5 - h / 2.0).abs() - h / 2.0 + r);
    cover(q.0.max(0.0).hypot(q.1.max(0.0)) + q.0.max(q.1).min(0.0) - r)
}

/// A quarter to the right, as often as said.
pub fn quarter(im: &RgbaImage, times: u32) -> RgbaImage {
    match times % 4 {
        1 => imageops::rotate90(im),
        2 => imageops::rotate180(im),
        3 => imageops::rotate270(im),
        _ => im.clone(),
    }
}

/// The colour of a pixel, for the pipette.
pub fn pixel(im: &RgbaImage, x: u32, y: u32) -> Ink {
    let Rgba([r, g, b, _]) = *im.get_pixel(x.min(im.width() - 1), y.min(im.height() - 1));
    [r, g, b]
}

#[cfg(test)]
mod tests {
    use super::*;

    const TOOLS: [Tool; 14] = [Tool::Arrow, Tool::Line, Tool::Box, Tool::Ellipse, Tool::Pen, Tool::Marker, Tool::Text, Tool::Number, Tool::Blur, Tool::Mosaic, Tool::Cover, Tool::Spot, Tool::Lens, Tool::Stamp];

    fn m(tool: Tool, a: At, b: At) -> Mark {
        Mark { tool, at: vec![a, b], ink: [200, 40, 80], width: 6.0, words: "Fox".into(), clear: 1.0, size: 24.0, force: 0.5, shadow: true, ..Mark::default() }
    }
    fn fonts() -> Fonts {
        Fonts::new("JetBrainsMono Nerd Font", "JetBrainsMono Nerd Font")
    }
    fn whole(base: &RgbaImage, marks: &[Mark], f: &Fonts) -> RgbaImage {
        all(base, &tiles(base, marks, f), (0, 0, base.width(), base.height()))
    }
    fn hills(w: u32, h: u32) -> RgbaImage {
        RgbaImage::from_fn(w, h, |x, y| Rgba([(x % 256) as u8, (y * 2 % 256) as u8, 90, 255]))
    }

    #[test]
    fn marks_change_only_their_place() {
        let (base, f) = (hills(300, 220), fonts());
        for tool in TOOLS {
            let new = whole(&base, &[m(tool, (120.0, 90.0), (170.0, 120.0))], &f);
            assert!(new != base || f.words.is_none(), "{tool:?}");
            if tool != Tool::Spot {
                assert_eq!((new.get_pixel(2, 2), new.get_pixel(298, 218)), (base.get_pixel(2, 2), base.get_pixel(298, 218)), "{tool:?}");
            }
            // Over the edge, back to front, turned, far away and as small as can be is fine.
            for (a, b) in [((500.0, 90.0), (-40.0, -30.0)), ((900.0, 900.0), (990.0, 990.0)), ((5.0, 5.0), (5.0, 5.0)), ((f32::NAN, 1.0), (2.0, 2.0))] {
                whole(&base, &[Mark { turn: 33.0, ..m(tool, a, b) }], &f);
            }
        }
    }

    #[test]
    fn hidden_is_gone() {
        let (base, f) = (hills(200, 200), fonts());
        // Also through a mark that was there before, and at any opacity.
        let marks = [m(Tool::Box, (30.0, 30.0), (90.0, 90.0)), Mark { clear: 0.1, turn: 0.0, ..m(Tool::Cover, (140.0, 140.0), (10.0, 10.0)) }];
        let new = whole(&base, &marks, &f);
        assert!((10..140).all(|x| (10..140).all(|y| new.get_pixel(x, y).0 == [200, 40, 80, 255])));
        assert_eq!(new.get_pixel(141, 141), base.get_pixel(141, 141));
        // Half a pixel is a whole one.
        let new = whole(&base, &[m(Tool::Cover, (10.4, 10.4), (20.6, 20.6))], &f);
        assert_eq!((new.get_pixel(10, 10).0, new.get_pixel(20, 20).0), ([200, 40, 80, 255], [200, 40, 80, 255]));
    }

    #[test]
    fn blur_and_mosaic_keep_only_the_middle_values() {
        let base = RgbaImage::from_fn(300, 300, |x, y| Rgba(if (x / 2 + y / 2) % 2 == 0 { [255, 255, 255, 255] } else { [0, 0, 0, 255] }));
        for tool in [Tool::Blur, Tool::Mosaic] {
            let new = whole(&base, &[m(tool, (50.0, 50.0), (250.0, 250.0))], &fonts());
            let (lo, hi) = (55..245).flat_map(|x| (55..245).map(move |y| (x, y))).map(|(x, y)| new.get_pixel(x, y)[0]).fold((255, 0), |(l, h), v| (l.min(v), h.max(v)));
            assert!(lo > 115 && hi < 140, "{tool:?}: {lo} to {hi}");
            assert_eq!(new.get_pixel(40, 40), base.get_pixel(40, 40));
        }
    }

    #[test]
    fn nothing_swims_while_it_is_moved() {
        let (base, f) = (hills(300, 300), fonts());
        let (a, b) = (whole(&base, &[m(Tool::Blur, (50.0, 50.0), (150.0, 150.0))], &f), whole(&base, &[m(Tool::Blur, (57.0, 61.0), (157.0, 161.0))], &f));
        assert_eq!(a.get_pixel(100, 100), b.get_pixel(100, 100));
    }

    #[test]
    fn a_bubble_shows_no_more_than_there_is() {
        let base = RgbaImage::from_pixel(400, 300, Rgba([250, 250, 250, 255]));
        let marks = [m(Tool::Cover, (20.0, 20.0), (120.0, 120.0)), Mark { size: 60.0, ..m(Tool::Lens, (70.0, 70.0), (300.0, 200.0)) }];
        assert_eq!(whole(&base, &marks, &fonts()).get_pixel(300, 200).0, [200, 40, 80, 255]);
    }

    #[test]
    fn all_spots_are_one_darkness() {
        let base = RgbaImage::from_pixel(400, 300, Rgba([200, 200, 200, 255]));
        let marks = [m(Tool::Spot, (20.0, 20.0), (120.0, 120.0)), m(Tool::Spot, (200.0, 100.0), (300.0, 200.0))];
        let new = whole(&base, &marks, &fonts());
        assert_eq!((new.get_pixel(70, 70)[0], new.get_pixel(250, 150)[0]), (200, 200));
        // Between them, where the tile is, as dark as far away from it.
        assert_eq!(new.get_pixel(160, 60)[0], new.get_pixel(390, 290)[0]);
        assert!(new.get_pixel(5, 5)[0] < 110);
    }

    #[test]
    fn the_marker_leaves_words_readable() {
        for (paper, ink) in [([255, 255, 255, 255], [0, 0, 0, 255]), ([16, 18, 26, 255], [230, 230, 230, 255])] {
            let base = RgbaImage::from_fn(200, 60, |x, _| Rgba(if x % 10 < 3 { ink } else { paper }));
            let new = whole(&base, &[Mark { ink: [255, 220, 40], ..m(Tool::Marker, (20.0, 30.0), (180.0, 30.0)) }], &fonts());
            let (a, b) = (new.get_pixel(101, 30), new.get_pixel(107, 30));
            assert!((light([a[0], a[1], a[2]]) - light([b[0], b[1], b[2]])).abs() > 90.0, "{a:?} {b:?}");
            assert_ne!(b, base.get_pixel(107, 30));
        }
    }

    #[test]
    fn what_is_seen_is_what_is_hit() {
        let f = fonts();
        let ring = Mark { shadow: false, ..m(Tool::Ellipse, (100.0, 100.0), (200.0, 160.0)) };
        assert!(ring.hit(&f, (100.0, 130.0), 3.0) && !ring.hit(&f, (150.0, 130.0), 3.0));
        assert!(Mark { fill: 0.3, ..ring.clone() }.hit(&f, (150.0, 130.0), 3.0));
        // Standing on its end, it is reached above its old place.
        assert!(Mark { turn: 90.0, ..ring }.hit(&f, (150.0, 80.0), 3.0));
        let a = m(Tool::Arrow, (10.0, 10.0), (110.0, 110.0));
        assert!(a.hit(&f, (60.0, 60.0), 2.0) && !a.hit(&f, (90.0, 40.0), 2.0));
        assert!(m(Tool::Text, (10.0, 10.0), (10.0, 10.0)).hit(&f, (20.0, 25.0), 0.0) || f.words.is_none());
    }

    #[test]
    fn a_quarter_turn_takes_the_marks_along() {
        let f = fonts();
        let base = hills(300, 200);
        let marks = [m(Tool::Cover, (20.0, 30.0), (80.0, 60.0)), Mark { shadow: false, ..m(Tool::Arrow, (100.0, 50.0), (200.0, 150.0)) }];
        let new = quarter(&base, 1);
        let to = |p: At| (200.0 - p.1, p.0);
        let there: Vec<Mark> = marks.iter().map(|m| m.mapped(&f, to, 1.0, 90.0, false)).collect();
        let (a, b) = (quarter(&whole(&base, &marks, &f), 1), whole(&new, &there, &f));
        let worst = a.pixels().zip(b.pixels()).map(|(a, b)| (0..3).map(|i| a[i].abs_diff(b[i])).max().unwrap()).max().unwrap();
        assert!(worst < 12, "{worst}");
        // Words go along and stay words.
        let word = m(Tool::Text, (20.0, 30.0), (20.0, 30.0)).mapped(&f, to, 1.0, 90.0, false);
        assert_eq!(word.turn, 90.0);
        assert_eq!(m(Tool::Text, (20.0, 30.0), (20.0, 30.0)).mapped(&f, |p| (300.0 - p.0, p.1), 1.0, 0.0, true).turn, 0.0);
    }

    #[test]
    fn the_frame_leaves_the_picture_alone() {
        let base = RgbaImage::from_pixel(400, 300, Rgba([9, 9, 9, 255]));
        assert_eq!(framed(base.clone(), &Frame::default(), None), base);
        let f = Frame { on: true, ..Frame::default() };
        let (pad, big) = (f.pad((400, 300)), framed(base.clone(), &f, None));
        assert_eq!((big.dimensions(), big.get_pixel(pad + 200, pad + 150).0), ((400 + pad * 2, 300 + pad * 2), [9, 9, 9, 255]));
        assert!(big.pixels().all(|p| p[3] == 255) && big.get_pixel(0, 0)[1] > 150);
        let none = framed(base, &Frame { back: Back::None, shadow: 0.0, ..f }, None);
        assert_eq!((none.get_pixel(1, 1)[3], none.get_pixel(pad, pad)[3], none.get_pixel(pad + 200, pad)[3]), (0, 0, 255));
    }
}
