//! Marks on a picture, drawn without a window so that they can be tested and
//! come out the same in the file as on the screen.

use ab_glyph::{Font, FontVec, PxScale, ScaleFont, point};
use image::{Rgba, RgbaImage, imageops};

pub type At = (f32, f32);
pub type Ink = [u8; 3];

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Tool {
    Arrow,
    Box,
    Pen,
    Marker,
    Text,
    Number,
    /// Covers with one flat colour: a mosaic or blur can be undone.
    Hide,
    Crop,
}

pub const TOOLS: [(Tool, &str, &str); 8] = [
    (Tool::Arrow, "\u{F0734}", "Arrow"), (Tool::Box, "\u{F0763}", "Box"), (Tool::Pen, "\u{F03EB}", "Pen"), (Tool::Marker, "\u{F0652}", "Marker"),
    (Tool::Text, "\u{F027F}", "Text"), (Tool::Number, "\u{F0B3A}", "Number"), (Tool::Hide, "\u{F0209}", "Hide"), (Tool::Crop, "\u{F019E}", "Crop"),
];

#[derive(Clone, PartialEq, Debug)]
pub struct Mark {
    pub tool: Tool,
    /// In the picture's pixels. Two for most tools, many for the pen.
    pub at: Vec<At>,
    pub ink: Ink,
    pub width: f32,
    pub words: String,
}

/// What goes round the picture.
#[derive(Clone, Copy, PartialEq, Debug)]
pub struct Frame {
    pub on: bool,
    pub from: Ink,
    pub to: Ink,
}

pub fn font() -> Option<FontVec> {
    let out = std::process::Command::new("fc-match").args(["-f", "%{file}", "JetBrainsMono Nerd Font:bold"]).output().ok()?;
    FontVec::try_from_vec(std::fs::read(String::from_utf8(out.stdout).ok()?.trim()).ok()?).ok()
}

fn blend(p: &mut Rgba<u8>, c: Ink, a: f32) {
    let a = a.clamp(0.0, 1.0);
    for i in 0..3 {
        p[i] = (f32::from(p[i]) * (1.0 - a) + f32::from(c[i]) * a).round() as u8;
    }
    p[3] = p[3].max((a * 255.0) as u8);
}

/// How far a point is from a line between two others.
fn off(p: At, a: At, b: At) -> f32 {
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let t = (((p.0 - a.0) * dx + (p.1 - a.1) * dy) / (dx * dx + dy * dy).max(1e-6)).clamp(0.0, 1.0);
    (p.0 - a.0 - t * dx).hypot(p.1 - a.1 - t * dy)
}

/// Everything within `reach` of these lines, with soft edges.
fn lines(im: &mut RgbaImage, all: &[(At, At)], reach: f32, c: Ink, a: f32) {
    let span = |f: fn(&(At, At)) -> [f32; 2]| all.iter().flat_map(f).fold((f32::MAX, f32::MIN), |(lo, hi), v| (lo.min(v), hi.max(v)));
    let ((x0, x1), (y0, y1)) = (span(|l| [l.0.0, l.1.0]), span(|l| [l.0.1, l.1.1]));
    let edge = |v: f32, max: u32| v.clamp(0.0, max as f32) as u32;
    let (w, h) = im.dimensions();
    for y in edge(y0 - reach - 1.0, h)..edge(y1 + reach + 2.0, h) {
        for x in edge(x0 - reach - 1.0, w)..edge(x1 + reach + 2.0, w) {
            let p = (x as f32 + 0.5, y as f32 + 0.5);
            let d = all.iter().map(|l| off(p, l.0, l.1)).fold(f32::MAX, f32::min);
            if d < reach + 0.5 {
                blend(im.get_pixel_mut(x, y), c, (reach + 0.5 - d).min(1.0) * a);
            }
        }
    }
}

/// Left, top, right, bottom, whichever way it was drawn, inside the picture.
pub fn corners(im: (u32, u32), a: At, b: At) -> (u32, u32, u32, u32) {
    let c = |v: f32, max: u32| v.round().clamp(0.0, max as f32) as u32;
    (c(a.0.min(b.0), im.0), c(a.1.min(b.1), im.1), c(a.0.max(b.0), im.0), c(a.1.max(b.1), im.1))
}

fn write(im: &mut RgbaImage, f: &FontVec, words: &str, at: At, size: f32, c: Ink, middle: bool) {
    let s = f.as_scaled(PxScale::from(size));
    let wide = |line: &str| line.chars().map(|c| s.h_advance(s.glyph_id(c))).sum::<f32>();
    for (n, line) in words.lines().enumerate() {
        let mut x = if middle { at.0 - wide(line) / 2.0 } else { at.0 };
        let y = at.1 + n as f32 * size * 1.2 + if middle { (s.ascent() + s.descent()) / 2.0 } else { s.ascent() };
        for ch in line.chars() {
            let id = s.glyph_id(ch);
            if let Some(o) = f.outline_glyph(id.with_scale_and_position(PxScale::from(size), point(x, y))) {
                let b = o.px_bounds();
                o.draw(|px, py, a| {
                    let (x, y) = (b.min.x as i64 + i64::from(px), b.min.y as i64 + i64::from(py));
                    if let (Ok(x), Ok(y)) = (u32::try_from(x), u32::try_from(y)) && x < im.width() && y < im.height() {
                        blend(im.get_pixel_mut(x, y), c, a);
                    }
                });
            }
            x += s.h_advance(id);
        }
    }
}

/// Black or white, whichever can be read on it.
fn on(c: Ink) -> Ink {
    let light = f32::from(c[0]) * 0.299 + f32::from(c[1]) * 0.587 + f32::from(c[2]) * 0.114;
    if light > 140.0 { [10, 14, 24] } else { [255; 3] }
}

/// The lines an arrow is made of.
pub fn arrow(a: At, b: At, width: f32) -> [(At, At); 3] {
    let long = (b.0 - a.0).hypot(b.1 - a.1);
    let (head, turn) = ((width * 4.5).min(long * 0.5), (a.1 - b.1).atan2(a.0 - b.0));
    let end = |by: f32| (b.0 + head * (turn + by).cos(), b.1 + head * (turn + by).sin());
    [(a, b), (b, end(0.5)), (b, end(-0.5))]
}

pub fn mark(im: &mut RgbaImage, m: &Mark, font: Option<&FontVec>, number: usize) {
    let (Some(&a), Some(&b)) = (m.at.first(), m.at.last()) else { return };
    match m.tool {
        Tool::Arrow => lines(im, &arrow(a, b, m.width), m.width / 2.0, m.ink, 1.0),
        Tool::Box => {
            let (c, d) = ((b.0, a.1), (a.0, b.1));
            lines(im, &[(a, c), (c, b), (b, d), (d, a)], m.width / 2.0, m.ink, 1.0);
        }
        Tool::Pen => {
            let all: Vec<(At, At)> = if m.at.len() == 1 { vec![(a, a)] } else { m.at.windows(2).map(|w| (w[0], w[1])).collect() };
            lines(im, &all, m.width / 2.0, m.ink, 1.0);
        }
        Tool::Marker => lines(im, &[(a, b)], m.width * 1.8, m.ink, 0.38),
        Tool::Number => {
            let r = 9.0 + m.width * 1.7;
            lines(im, &[(a, a)], r + 2.0, on(m.ink), 0.9);
            lines(im, &[(a, a)], r, m.ink, 1.0);
            if let Some(f) = font {
                write(im, f, &number.to_string(), a, r * 1.25, on(m.ink), true);
            }
        }
        Tool::Text => {
            if let Some(f) = font {
                let size = 12.0 + m.width * 3.0;
                for d in [(-1.5, 0.0), (1.5, 0.0), (0.0, -1.5), (0.0, 1.5)] {
                    write(im, f, &m.words, (a.0 + d.0, a.1 + d.1), size, on(m.ink), false);
                }
                write(im, f, &m.words, a, size, m.ink, false);
            }
        }
        Tool::Hide => {
            let (x0, y0, x1, y1) = corners(im.dimensions(), a, b);
            for y in y0..y1 {
                for x in x0..x1 {
                    im.put_pixel(x, y, Rgba([m.ink[0] / 4, m.ink[1] / 4, m.ink[2] / 4, 255]));
                }
            }
        }
        Tool::Crop => {}
    }
}

/// The picture with everything on it, but not yet cut or framed.
pub fn all(base: &RgbaImage, marks: &[Mark], font: Option<&FontVec>) -> RgbaImage {
    let mut im = base.clone();
    let mut number = 0;
    // What is hidden must not be seen through a mark made before.
    for m in marks {
        number += usize::from(m.tool == Tool::Number);
        mark(&mut im, m, font, number);
    }
    im
}

/// As it goes out: cut, then framed.
pub fn finish(base: &RgbaImage, marks: &[Mark], font: Option<&FontVec>, frame: Frame) -> RgbaImage {
    let mut im = all(base, marks, font);
    if let Some(m) = marks.iter().rev().find(|m| m.tool == Tool::Crop) && let (Some(a), Some(b)) = (m.at.first(), m.at.last()) {
        let (x0, y0, x1, y1) = corners(im.dimensions(), *a, *b);
        if x1 > x0 + 4 && y1 > y0 + 4 {
            im = imageops::crop_imm(&im, x0, y0, x1 - x0, y1 - y0).to_image();
        }
    }
    if frame.on { framed(&im, frame) } else { im }
}

fn framed(im: &RgbaImage, f: Frame) -> RgbaImage {
    let (w, h) = im.dimensions();
    let pad = (w.max(h) / 18).clamp(24, 110);
    let (fw, fh, r) = (w + pad * 2, h + pad * 2, (w.min(h) as f32 / 40.0).clamp(6.0, 18.0));
    // How far outside the rounded picture a point is; below 0 is inside.
    let out = |x: f32, y: f32| {
        let (hx, hy) = (w as f32 / 2.0, h as f32 / 2.0);
        let (qx, qy) = ((x - fw as f32 / 2.0).abs() - hx + r, (y - fh as f32 / 2.0).abs() - hy + r);
        qx.max(0.0).hypot(qy.max(0.0)) + qx.max(qy).min(0.0) - r
    };
    RgbaImage::from_fn(fw, fh, |x, y| {
        let t = (x as f32 / fw as f32 + y as f32 / fh as f32) / 2.0;
        let mut p = Rgba([0, 0, 0, 255]);
        for i in 0..3 {
            p[i] = (f32::from(f.from[i]) * (1.0 - t) + f32::from(f.to[i]) * t) as u8;
        }
        let (px, py) = (x as f32 + 0.5, y as f32 + 0.5);
        let shade = out(px, py - pad as f32 * 0.12).max(0.0) / (pad as f32 * 0.75);
        blend(&mut p, [0, 0, 0], 0.55 * (1.0 - shade).clamp(0.0, 1.0).powi(2));
        let inside = (0.5 - out(px, py)).clamp(0.0, 1.0);
        if inside > 0.0 && x >= pad && y >= pad && x < pad + w && y < pad + h {
            let q = im.get_pixel(x - pad, y - pad);
            blend(&mut p, [q[0], q[1], q[2]], inside * f32::from(q[3]) / 255.0);
        }
        p
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn m(tool: Tool, a: At, b: At) -> Mark {
        Mark { tool, at: vec![a, b], ink: [200, 40, 80], width: 6.0, words: "Fox".into() }
    }

    #[test]
    fn marks_change_only_their_place() {
        let base = RgbaImage::from_fn(200, 120, |x, y| Rgba([(x % 256) as u8, (y * 2) as u8, 90, 255]));
        let f = font();
        for tool in [Tool::Arrow, Tool::Box, Tool::Pen, Tool::Marker, Tool::Hide, Tool::Number, Tool::Text] {
            let new = all(&base, &[m(tool, (60.0, 40.0), (110.0, 70.0))], f.as_ref());
            assert!((tool == Tool::Text && f.is_none()) || new != base, "{tool:?}");
            assert_eq!((new.get_pixel(2, 2), new.get_pixel(198, 118)), (base.get_pixel(2, 2), base.get_pixel(198, 118)), "{tool:?}");
            // Over the edge and back to front is fine.
            all(&base, &[m(tool, (500.0, 90.0), (-40.0, -30.0))], f.as_ref());
        }
    }

    #[test]
    fn hidden_is_gone() {
        let base = RgbaImage::from_fn(50, 50, |x, y| Rgba([(x * 5) as u8, (y * 5) as u8, 0, 255]));
        let new = all(&base, &[m(Tool::Hide, (40.0, 40.0), (10.0, 10.0))], None);
        let one = *new.get_pixel(10, 10);
        assert!((10..40).all(|x| (10..40).all(|y| *new.get_pixel(x, y) == one)));
        assert_eq!(new.get_pixel(40, 40), base.get_pixel(40, 40));
    }

    #[test]
    fn cut_and_framed() {
        let base = RgbaImage::from_pixel(400, 300, Rgba([9, 9, 9, 255]));
        let frame = Frame { on: false, from: [0, 200, 240], to: [40, 40, 90] };
        let cut = [m(Tool::Crop, (300.0, 200.0), (100.0, 50.0))];
        assert_eq!(finish(&base, &cut, None, frame).dimensions(), (200, 150));
        let big = finish(&base, &cut, None, Frame { on: true, ..frame });
        assert_eq!((big.dimensions(), big.get_pixel(124, 99)[0]), ((248, 198), 9));
        assert!(big.pixels().all(|p| p[3] == 255) && big.get_pixel(0, 0)[1] > 150);
    }
}
