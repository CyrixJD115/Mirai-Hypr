//! The picture that is worked on: its marks, how it is cut and framed, and every
//! step back and forth. Marks stay what they are until the picture goes out.

use crate::files::Files;
use image::{RgbaImage, imageops};
use paw_core::paint::{self, At, Fonts, Frame, Hold, Mark, Tile, Tool};
use serde::Serialize;
use serde_json::{Value, json};
use std::hash::{DefaultHasher, Hash, Hasher};
use std::sync::Arc;

/// Corner and size, in pixels.
pub type Part = (u32, u32, u32, u32);

#[derive(Clone)]
struct Now {
    base: Arc<RgbaImage>,
    marks: Vec<Mark>,
    crop: Option<Part>,
    frame: Frame,
}

impl Now {
    fn same(&self, o: &Now) -> bool {
        Arc::ptr_eq(&self.base, &o.base) && self.marks == o.marks && self.crop == o.crop && self.frame == o.frame
    }
    fn part(&self) -> Part {
        self.crop.unwrap_or((0, 0, self.base.width(), self.base.height()))
    }
}

/// A mark's tile, and the file the window shows it from.
#[derive(Clone)]
struct Seen {
    key: u64,
    tile: Option<Arc<Tile>>,
    file: String,
}

pub struct Sheet {
    now: Now,
    past: Vec<(String, Now)>,
    next: Vec<(String, Now)>,
    /// As it was when it was copied or saved last.
    kept: Now,
    seen: Vec<Seen>,
    /// What the last step did to which mark: more of the same is the same step.
    last: String,
    ids: u64,
    base: String,
    pub fonts: Arc<Fonts>,
    /// For the name of the file.
    pub title: String,
    /// All of the desk, which is on the screens already and needs no file.
    pub desk: bool,
}

/// Enough to draw with, taken in a moment: the sheet itself is free meanwhile.
pub struct View {
    now: Now,
    tiles: Vec<Option<Arc<Tile>>>,
    fonts: Arc<Fonts>,
}

/// Where the window shows a mark, before it belongs to the picture.
#[derive(Serialize, Default)]
pub struct Drawn {
    /// The mark that has the tile: all spots have one together.
    key: u64,
    file: String,
    x: u32,
    y: u32,
    w: u32,
    h: u32,
    around: f32,
    hold: Hold,
}

fn number(v: impl Serialize) -> u64 {
    let mut h = DefaultHasher::new();
    serde_json::to_string(&v).unwrap_or_default().hash(&mut h);
    h.finish()
}

impl Sheet {
    pub fn new(base: RgbaImage, title: String, fonts: Arc<Fonts>, frame: Frame) -> Self {
        let now = Now { base: Arc::new(base), marks: vec![], crop: None, frame };
        Self { kept: now.clone(), now, past: vec![], next: vec![], seen: vec![], last: String::new(), ids: 0, base: String::new(), fonts, title, desk: false }
    }

    pub fn size(&self) -> (u32, u32) {
        self.now.base.dimensions()
    }

    pub fn marked(&self) -> bool {
        !self.now.marks.is_empty()
    }

    /// Was something done that is nowhere else yet?
    pub fn unsaved(&self) -> bool {
        !self.now.same(&self.kept)
    }

    /// It went out as `view` had it. What was drawn since then did not.
    pub fn keep(&mut self, view: &View) {
        self.kept = view.now.clone();
    }

    /// Something changes, and can be undone. The same `more` again is one step with the last.
    fn step(&mut self, name: &str, more: &str) {
        if more.is_empty() || more != self.last {
            self.past.push((name.into(), self.now.clone()));
            // Large pictures are shared between the steps, small ones cost nothing.
            if self.past.len() > 200 {
                self.past.remove(0);
            }
        }
        self.last = more.into();
        self.next.clear();
    }

    pub fn undo(&mut self, back: bool) -> Option<String> {
        let (from, to) = if back { (&mut self.past, &mut self.next) } else { (&mut self.next, &mut self.past) };
        let (name, was) = from.pop()?;
        to.push((name.clone(), std::mem::replace(&mut self.now, was)));
        self.last.clear();
        Some(name)
    }

    /// A new mark, or an old one that has changed. `more` while it is being dragged.
    pub fn put(&mut self, mut m: Mark, more: &str) -> u64 {
        match self.now.marks.iter().position(|o| o.id == m.id && m.id != 0) {
            Some(i) => {
                if self.now.marks[i] != m {
                    let more = if more.is_empty() { String::new() } else { format!("{more} {}", m.id) };
                    self.step("Change", &more);
                    self.now.marks[i] = m.clone();
                }
            }
            None => {
                self.ids += 1;
                m.id = self.ids;
                self.step(name(m.tool), "");
                self.now.marks.push(m.clone());
            }
        }
        m.id
    }

    pub fn mark(&self, id: u64) -> Option<&Mark> {
        self.now.marks.iter().find(|m| m.id == id)
    }

    pub fn remove(&mut self, id: u64) {
        if self.mark(id).is_some() {
            self.step("Delete", "");
            self.now.marks.retain(|m| m.id != id);
        }
    }

    pub fn clear(&mut self) {
        if self.marked() {
            self.step("Delete all marks", "");
            self.now.marks.clear();
        }
    }

    pub fn double(&mut self, id: u64) -> Option<u64> {
        let m = self.mark(id)?.clone();
        let by = (self.size().0 as f32 * 0.02).clamp(12.0, 40.0);
        Some(self.put(Mark { id: 0, at: m.at.iter().map(|p| (p.0 + by, p.1 + by)).collect(), ..m }, ""))
    }

    /// Above or below its neighbours; all the way with a large step.
    pub fn order(&mut self, id: u64, by: i64) {
        let Some(i) = self.now.marks.iter().position(|m| m.id == id) else { return };
        let to = (i as i64 + by).clamp(0, self.now.marks.len() as i64 - 1) as usize;
        if to != i {
            self.step("Order", "");
            let m = self.now.marks.remove(i);
            self.now.marks.insert(to, m);
        }
    }

    /// The highest mark at a place.
    pub fn at(&self, p: At, reach: f32) -> Option<u64> {
        self.now.marks.iter().rev().find(|m| m.hit(&self.fonts, p, reach)).map(|m| m.id)
    }

    pub fn crop(&mut self, part: Option<[f32; 4]>) {
        let (w, h) = self.size();
        let part = part.map(|[x, y, pw, ph]| {
            let c = |v: f32, max: u32| v.round().clamp(0.0, max as f32) as u32;
            let (x0, y0) = (c(x, w - 1), c(y, h - 1));
            (x0, y0, (c(x + pw, w).max(x0 + 1)) - x0, (c(y + ph, h).max(y0 + 1)) - y0)
        }).filter(|p| *p != (0, 0, w, h));
        if part != self.now.crop {
            self.step("Crop", "crop");
            self.now.crop = part;
        }
    }

    pub fn frame(&mut self, f: Frame) {
        if f != self.now.frame {
            self.step("Frame", "frame");
            self.now.frame = f;
        }
    }

    fn change(&mut self, what: &str, base: RgbaImage, to: impl Fn(At) -> At, grow: f32, turn: f32, mirror: bool) {
        self.step(what, "");
        let fonts = self.fonts.clone();
        let size = base.dimensions();
        self.now.base = Arc::new(base);
        self.now.marks.iter_mut().for_each(|m| *m = m.mapped(&fonts, &to, grow, turn, mirror));
        self.now.crop = self.now.crop.map(|(x, y, w, h)| {
            let (a, b) = (to((x as f32, y as f32)), to(((x + w) as f32, (y + h) as f32)));
            let c = |v: f32, max: u32| v.round().clamp(0.0, max as f32) as u32;
            let (x0, y0) = (c(a.0.min(b.0), size.0 - 1), c(a.1.min(b.1), size.1 - 1));
            (x0, y0, (c(a.0.max(b.0), size.0) - x0).max(1), (c(a.1.max(b.1), size.1) - y0).max(1))
        });
    }

    pub fn turn(&mut self, right: bool) {
        let (w, h) = (self.size().0 as f32, self.size().1 as f32);
        let base = paint::quarter(&self.now.base, if right { 1 } else { 3 });
        self.change("Turn", base, |p| if right { (h - p.1, p.0) } else { (p.1, w - p.0) }, 1.0, if right { 90.0 } else { -90.0 }, false);
    }

    pub fn mirror(&mut self, across: bool) {
        let (w, h) = (self.size().0 as f32, self.size().1 as f32);
        let base = if across { imageops::flip_horizontal(&*self.now.base) } else { imageops::flip_vertical(&*self.now.base) };
        self.change("Mirror", base, |p| if across { (w - p.0, p.1) } else { (p.0, h - p.1) }, 1.0, 0.0, true);
    }

    /// To this width; what is cut away does not count.
    pub fn resize(&mut self, wide: u32) -> Result<(), String> {
        let (w, h) = self.size();
        let k = wide as f32 / self.now.part().2 as f32;
        let to = |v: u32| (v as f32 * k).round().max(1.0) as u32;
        if !(0.01..=16.0).contains(&k) || u64::from(to(w)) * u64::from(to(h)) > 120_000_000 {
            return Err("that size makes no sense".into());
        }
        if k != 1.0 {
            let how = if k < 1.0 { imageops::FilterType::Lanczos3 } else { imageops::FilterType::CatmullRom };
            let base = imageops::resize(&*self.now.base, to(w), to(h), how);
            self.change("Resize", base, |p| (p.0 * k, p.1 * k), k, 0.0, false);
        }
        Ok(())
    }

    /// A picture that was pasted or dropped, which takes the place of this one.
    pub fn replace(&mut self, base: RgbaImage) {
        self.step("Another picture", "");
        self.now = Now { base: Arc::new(base), marks: vec![], crop: None, frame: self.now.frame.clone() };
    }

    /// Of a part of the picture a sheet of its own, with its marks. `base` is that
    /// part, perhaps sharper by `k`.
    pub fn cut(&self, base: RgbaImage, from: At, k: f32, title: String) -> Sheet {
        let mut new = Sheet::new(base, title, self.fonts.clone(), self.now.frame.clone());
        new.now.marks = self.now.marks.iter().map(|m| m.mapped(&self.fonts, |p| ((p.0 - from.0) * k, (p.1 - from.1) * k), k, 0.0, false)).collect();
        new.ids = self.ids;
        new
    }

    /// Draws what is new, and says all of it to the window.
    pub fn show(&mut self, files: &Files) -> Result<(Value, Vec<Value>), String> {
        let place = Arc::as_ptr(&self.now.base) as usize;
        let spots = number(self.now.marks.iter().filter(|m| m.tool == Tool::Spot).collect::<Vec<_>>());
        let (mut below, mut steps, mut seen) = (number(place), 0, Vec::<Seen>::new());
        let mut old = std::mem::take(&mut self.seen);
        for (i, m) in self.now.marks.iter().enumerate() {
            steps += u32::from(m.tool == Tool::Number);
            let key = number((place, Mark { id: 0, ..m.clone() }, if m.tool == Tool::Number { steps } else { 0 }, if m.tool == Tool::Spot { spots } else { 0 }, if paint::leans(m) { below } else { 0 }, m.tool == Tool::Spot && !self.now.marks[..i].iter().any(|m| m.tool == Tool::Spot)));
            below = number((below, key));
            let one = match old.iter().position(|s| s.key == key) {
                Some(n) => old.swap_remove(n),
                None => {
                    let under: Vec<_> = seen.iter().map(|s| s.tile.clone()).collect();
                    let tile = paint::draw(&self.now.base, &self.now.marks, i, &under, &self.fonts).map(Arc::new);
                    let file = tile.as_ref().map(|t| files.write(&t.image)).transpose()?.unwrap_or_default();
                    Seen { key, tile, file }
                }
            };
            seen.push(one);
        }
        old.iter().filter(|s| !s.file.is_empty()).for_each(|s| files.drop(&s.file));
        self.seen = seen;
        let rows = self.now.marks.iter().zip(&self.seen).map(|(m, s)| {
            let (x, y, w, h, around) = s.tile.as_ref().map_or((0, 0, 0, 0, 0.0), |t| (t.x, t.y, t.image.width(), t.image.height(), t.around));
            json!({ "key": m.id, "file": s.file, "x": x, "y": y, "w": w, "h": h, "around": around, "hold": m.hold(&self.fonts), "mark": m })
        }).collect();
        let (w, h) = self.size();
        let name = |all: &[(String, Now)]| all.last().map(|s| s.0.clone()).unwrap_or_default();
        Ok((json!({
            "w": w, "h": h, "file": self.base, "crop": self.now.crop, "frame": self.now.frame, "undo": name(&self.past), "redo": name(&self.next), "unsaved": self.unsaved(), "title": self.title,
        }), rows))
    }

    /// The picture itself, as a file for the window. After it changed that is another one.
    pub fn base(&self) -> Arc<RgbaImage> {
        self.now.base.clone()
    }
    pub fn based(&mut self, file: String) {
        self.base = file;
    }

    pub fn view(&self) -> View {
        View { now: self.now.clone(), tiles: self.seen.iter().map(|s| s.tile.clone()).collect(), fonts: self.fonts.clone() }
    }
}

impl View {
    /// A mark that is still being drawn, over those below it.
    pub fn draft(mut self, m: Mark, files: &Files) -> Result<Drawn, String> {
        let hold = m.hold(&self.fonts);
        let spot = m.tool == Tool::Spot;
        let mut i = match self.now.marks.iter().position(|o| o.id == m.id && m.id != 0) {
            Some(i) => {
                self.now.marks[i] = m;
                i
            }
            None => {
                self.now.marks.push(m);
                self.now.marks.len() - 1
            }
        };
        if spot {
            i = self.now.marks.iter().position(|m| m.tool == Tool::Spot).unwrap_or(i);
        }
        let key = self.now.marks[i].id;
        let tile = paint::draw(&self.now.base, &self.now.marks, i, &self.tiles[..i.min(self.tiles.len())], &self.fonts);
        let Some(t) = tile else { return Ok(Drawn { key, hold, ..Drawn::default() }) };
        Ok(Drawn { key, file: files.write(&t.image)?, x: t.x, y: t.y, w: t.image.width(), h: t.image.height(), around: t.around, hold })
    }

    /// How large the picture is when it goes out, without its frame.
    pub fn size(&self) -> (u32, u32) {
        let p = self.now.part();
        (p.2, p.3)
    }

    pub fn frame(&self) -> &Frame {
        &self.now.frame
    }

    /// With its marks, and cut.
    pub fn flat(&self) -> RgbaImage {
        paint::all(&self.now.base, &self.tiles, self.now.part())
    }

    fn wall(&self) -> Option<RgbaImage> {
        let f = &self.now.frame;
        (f.on && f.back == paint::Back::Wall).then(|| image::open(&f.wall).ok().map(|i| i.to_rgba8())).flatten()
    }

    /// As it goes out.
    pub fn finished(&self) -> RgbaImage {
        paint::framed(self.flat(), &self.now.frame, self.wall().as_ref())
    }

    /// What goes round the picture, no larger than it is shown.
    pub fn ring(&self, zoom: f32, paper: [u8; 3], files: &Files) -> Result<Value, String> {
        let (f, size) = (&self.now.frame, self.size());
        if !f.on {
            return Ok(json!({ "file": "", "pad": 0 }));
        }
        let im = paint::around(size, f, zoom.clamp(0.02, 1.0), self.wall().as_ref(), Some(paper));
        Ok(json!({ "file": files.write(&im)?, "pad": f.pad(size) }))
    }
}

/// What a step is called.
fn name(t: Tool) -> &'static str {
    match t {
        Tool::Arrow => "Arrow",
        Tool::Line => "Line",
        Tool::Box => "Rectangle",
        Tool::Ellipse => "Ellipse",
        Tool::Pen => "Pen",
        Tool::Marker => "Marker",
        Tool::Text => "Words",
        Tool::Number => "Step",
        Tool::Blur => "Blur",
        Tool::Mosaic => "Mosaic",
        Tool::Cover => "Cover",
        Tool::Spot => "Spotlight",
        Tool::Lens => "Magnifier",
        Tool::Stamp => "Stamp",
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use image::Rgba;

    fn sheet() -> (Sheet, Files) {
        let base = RgbaImage::from_fn(300, 200, |x, y| Rgba([x as u8, y as u8, 7, 255]));
        (Sheet::new(base, "Fox".into(), Arc::new(Fonts::new("JetBrainsMono Nerd Font", "JetBrainsMono Nerd Font")), Frame::default()), Files::at(std::env::temp_dir().join(format!("pawprint-{}-{:?}", std::process::id(), std::thread::current().id()))).unwrap())
    }
    fn cover(x: f32) -> Mark {
        Mark { tool: Tool::Cover, at: vec![(x, 10.0), (x + 20.0, 30.0)], ink: [1, 2, 3], ..Mark::default() }
    }

    #[test]
    fn every_step_goes_back_and_forth() {
        let (mut s, files) = sheet();
        let first = s.view().finished();
        let id = s.put(cover(10.0), "");
        s.put(Mark { id, ..cover(40.0) }, "drag");
        s.put(Mark { id, ..cover(60.0) }, "drag");
        s.double(id);
        s.crop(Some([5.0, 5.0, 100.0, 50.0]));
        s.turn(true);
        s.resize(100).unwrap();
        s.frame(Frame { on: true, ..Frame::default() });
        let (all, rows) = s.show(&files).unwrap();
        let last = s.view().finished();
        assert_eq!((rows.len(), &all["unsaved"], &all["undo"]), (2, &json!(true), &json!("Frame")));
        let names: Vec<String> = std::iter::from_fn(|| s.undo(true)).collect();
        assert_eq!(names, ["Frame", "Resize", "Turn", "Crop", "Cover", "Change", "Cover"], "one drag is one step");
        s.show(&files).unwrap();
        assert!(s.view().finished() == first && !s.unsaved());
        while s.undo(false).is_some() {}
        s.show(&files).unwrap();
        assert!(s.view().finished() == last);
        files.clear();
    }

    #[test]
    fn a_tile_is_drawn_once() {
        let (mut s, files) = sheet();
        let id = s.put(cover(10.0), "");
        s.put(Mark { tool: Tool::Marker, width: 6.0, clear: 1.0, ..cover(10.0) }, "");
        let was = s.show(&files).unwrap().1;
        s.put(cover(200.0), "");
        let now = s.show(&files).unwrap().1;
        assert_eq!((&was[0]["file"], &was[1]["file"]), (&now[0]["file"], &now[1]["file"]));
        // The marker shows what is under it, so it follows.
        s.put(Mark { id, ink: [200, 0, 0], ..cover(10.0) }, "");
        assert_ne!(s.show(&files).unwrap().1[1]["file"], now[1]["file"]);
        files.clear();
    }

    #[test]
    fn what_is_cut_out_of_the_desk_takes_its_marks_along() {
        let (mut s, files) = sheet();
        s.put(cover(50.0), "");
        let mut part = s.cut(imageops::crop_imm(&*s.base(), 40, 0, 100, 100).to_image(), (40.0, 0.0), 1.0, "Part".into());
        part.show(&files).unwrap();
        let im = part.view().finished();
        assert_eq!((im.dimensions(), im.get_pixel(15, 15).0, im.get_pixel(5, 15).0), ((100, 100), [1, 2, 3, 255], [45, 15, 7, 255]));
        assert!(part.unsaved());
        files.clear();
    }

    #[test]
    fn a_draft_looks_as_it_will() {
        let (mut s, files) = sheet();
        let m = Mark { width: 5.0, clear: 1.0, shadow: true, tool: Tool::Arrow, ..cover(50.0) };
        let d = s.view().draft(m.clone(), &files).unwrap();
        s.put(m, "");
        let row = &s.show(&files).unwrap().1[0];
        assert_eq!(std::fs::read(&d.file).unwrap(), std::fs::read(row["file"].as_str().unwrap()).unwrap());
        assert_eq!((d.x, d.y, d.w), (row["x"].as_u64().unwrap() as u32, row["y"].as_u64().unwrap() as u32, row["w"].as_u64().unwrap() as u32));
        files.clear();
    }
}
