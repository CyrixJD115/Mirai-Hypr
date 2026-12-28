//! The map, drawn as light. OpenFreeMap gives the shapes that people drew for
//! OpenStreetMap: roads, water, rails, houses with their heights. Here each
//! kind becomes a mask without colour; tile.frag gives it that of the theme.
//!
//! The picture has two halves, 512 px each. Left: red the big roads, green the
//! small ones, blue rails and borders. Right: red water, green houses, blue
//! the glow around the roads.
use serde_json::{Value, json};
use std::{collections::{HashMap, VecDeque}, fs, path::PathBuf, sync::{Arc, Mutex, OnceLock}};
use tiny_skia::{BlendMode, Color, FillRule, LineCap, LineJoin, Paint, Path, PathBuilder, Pixmap, Stroke, StrokeDash, Transform};

pub const MOST: u32 = 17;
const DEEP: u32 = 14; // finer than this the shapes do not come; they are drawn larger
const SIZE: usize = 512;
const PAD: usize = 24; // so that the glow does not end at the edge
const FULL: usize = SIZE + 2 * PAD;

// --- Mapbox Vector Tiles: protobuf, as little of it as is needed ----------------
struct Reader<'a>(&'a [u8]);
enum Field<'a> {
    Number(u64),
    Bytes(&'a [u8]),
}
impl<'a> Reader<'a> {
    fn number(&mut self) -> Option<u64> {
        let mut n = 0;
        for shift in (0..64).step_by(7) {
            let (b, rest) = self.0.split_first()?;
            self.0 = rest;
            n |= u64::from(b & 127) << shift;
            if b & 128 == 0 {
                return Some(n);
            }
        }
        None
    }
    fn take(&mut self, n: usize) -> Option<&'a [u8]> {
        let (a, b) = self.0.split_at_checked(n)?;
        self.0 = b;
        Some(a)
    }
}
impl<'a> Iterator for Reader<'a> {
    type Item = (u64, Field<'a>);
    fn next(&mut self) -> Option<Self::Item> {
        let key = self.number()?;
        let f = match key & 7 {
            0 => Field::Number(self.number()?),
            1 => Field::Bytes(self.take(8)?),
            2 => { let n = self.number()?; Field::Bytes(self.take(usize::try_from(n).ok()?)?) }
            5 => Field::Bytes(self.take(4)?),
            _ => return None,
        };
        Some((key >> 3, f))
    }
}
#[derive(Clone, Debug, PartialEq)]
enum Tag { Text(String), Number(f64), Flag(bool) }
#[derive(Default, Debug)]
struct Shape {
    kind: u64, // 1 points, 2 lines, 3 areas
    tags: HashMap<String, Tag>,
    lines: Vec<Vec<(f32, f32)>>, // 0 to 1 over the piece
}
impl Shape {
    fn text(&self, k: &str) -> &str { match self.tags.get(k) { Some(Tag::Text(t)) => t, _ => "" } }
    fn number(&self, k: &str) -> Option<f64> { match self.tags.get(k) { Some(Tag::Number(n)) => Some(*n), _ => None } }
    fn is(&self, k: &str) -> bool { matches!(self.tags.get(k), Some(Tag::Flag(true))) || self.number(k) == Some(1.) }
}
fn tag(b: &[u8]) -> Option<Tag> {
    Some(match Reader(b).next()? {
        (1, Field::Bytes(t)) => Tag::Text(String::from_utf8_lossy(t).into_owned()),
        (2, Field::Bytes(n)) => Tag::Number(f64::from(f32::from_le_bytes(n.try_into().ok()?))),
        (3, Field::Bytes(n)) => Tag::Number(f64::from_le_bytes(n.try_into().ok()?)),
        (4 | 5, Field::Number(n)) => Tag::Number(n as i64 as f64),
        (6, Field::Number(n)) => Tag::Number(unzig(n) as f64),
        (7, Field::Number(n)) => Tag::Flag(n != 0),
        _ => return None,
    })
}
fn unzig(n: u64) -> i64 { (n >> 1) as i64 ^ -((n & 1) as i64) }

fn lines(b: &[u8], extent: f32) -> Vec<Vec<(f32, f32)>> {
    let (mut r, mut out, mut x, mut y) = (Reader(b), Vec::<Vec<(f32, f32)>>::new(), 0i64, 0i64);
    while let Some(c) = r.number() {
        for _ in 0..c >> 3 {
            match c & 7 {
                k @ (1 | 2) => {
                    let (Some(dx), Some(dy)) = (r.number(), r.number()) else { return out };
                    (x, y) = (x.wrapping_add(unzig(dx)), y.wrapping_add(unzig(dy)));
                    if k == 1 { out.push(Vec::new()) }
                    if let Some(l) = out.last_mut() { l.push((x as f32 / extent, y as f32 / extent)) }
                }
                7 => if let Some(l) = out.last_mut() && let Some(f) = l.first().copied() { l.push(f) },
                _ => return out,
            }
        }
    }
    out
}
fn read(data: &[u8], want: &[&str]) -> HashMap<String, Vec<Shape>> {
    let mut all = HashMap::new();
    for (f, layer) in Reader(data) {
        let (3, Field::Bytes(layer)) = (f, layer) else { continue };
        let (mut name, mut extent, mut keys, mut values, mut shapes) = (String::new(), 4096., vec![], vec![], vec![]);
        for part in Reader(layer) {
            match part {
                (1, Field::Bytes(b)) => name = String::from_utf8_lossy(b).into_owned(),
                (2, Field::Bytes(b)) => shapes.push(b),
                (3, Field::Bytes(b)) => keys.push(String::from_utf8_lossy(b).into_owned()),
                (4, Field::Bytes(b)) => values.push(tag(b)),
                (5, Field::Number(n)) => extent = (n as f32).max(1.),
                _ => {}
            }
        }
        if !want.contains(&&name[..]) { continue }
        let out = shapes.into_iter().map(|b| {
            let mut s = Shape::default();
            for part in Reader(b) {
                match part {
                    (2, Field::Bytes(b)) => {
                        let mut r = Reader(b);
                        while let (Some(k), Some(v)) = (r.number(), r.number()) {
                            if let (Some(k), Some(Some(v))) = (keys.get(k as usize), values.get(v as usize)) { s.tags.insert(k.clone(), v.clone()); }
                        }
                    }
                    (3, Field::Number(n)) => s.kind = n,
                    (4, Field::Bytes(b)) => s.lines = lines(b, extent),
                    _ => {}
                }
            }
            s
        }).collect();
        all.insert(name, out);
    }
    all
}

// --- fetching ---------------------------------------------------------------------
type Shapes = HashMap<String, Vec<Shape>>;
type Slot = Arc<OnceLock<Result<Arc<Shapes>, String>>>;
/// Many pieces are cut from the same shapes: whoever needs them first fetches
/// them, the others wait for that. The last few stay in memory.
fn shapes(z: u32, x: u32, y: u32) -> Result<Arc<Shapes>, String> {
    static LAST: Mutex<VecDeque<((u32, u32, u32), Slot)>> = Mutex::new(VecDeque::new());
    let slot = {
        let mut last = LAST.lock().unwrap();
        if let Some((_, s)) = last.iter().find(|s| s.0 == (z, x, y)) { s.clone() } else {
            let s = Slot::default();
            last.push_back(((z, x, y), s.clone()));
            if last.len() > 8 { last.pop_front(); }
            s
        }
    };
    let got = slot.get_or_init(|| get(z, x, y).map(Arc::new)).clone();
    if got.is_err() {
        LAST.lock().unwrap().retain(|s| s.0 != (z, x, y)); // the next one may be luckier
    }
    got
}
fn get(z: u32, x: u32, y: u32) -> Result<Shapes, String> {
    let info: Value = serde_json::from_slice(&crate::cached("map.json", "https://tiles.openfreemap.org/planet", 24., 4 << 20)?).map_err(|e| e.to_string())?;
    let url = info["tiles"][0].as_str().filter(|u| u.starts_with("https://")).ok_or("no address for the map")?;
    let data = crate::cached(&format!("tiles/shapes/{z}-{x}-{y}"), &url.replace("{z}", &z.to_string()).replace("{x}", &x.to_string()).replace("{y}", &y.to_string()), 24. * 30., 16 << 20)?;
    Ok(read(&data, &["water", "waterway", "transportation", "transportation_name", "boundary", "building", "place"]))
}

// --- drawing ----------------------------------------------------------------------
struct Sheet(Pixmap);
impl Sheet {
    fn new() -> Self { Self(Pixmap::new(FULL as u32, FULL as u32).expect("a size that is not zero")) }
    fn paint(strong: f32, over: bool) -> Paint<'static> {
        let mut p = Paint::default();
        p.set_color(Color::from_rgba(1., 1., 1., strong.clamp(0., 1.)).unwrap_or(Color::WHITE));
        p.blend_mode = if over { BlendMode::Source } else { BlendMode::SourceOver };
        p
    }
    fn line(&mut self, path: &Path, width: f32, strong: f32, over: bool, dash: Option<[f32; 2]>) {
        let stroke = Stroke { width, line_cap: if dash.is_some() { LineCap::Butt } else { LineCap::Round }, line_join: LineJoin::Round, dash: dash.and_then(|d| StrokeDash::new(d.to_vec(), 0.)), ..Stroke::default() };
        self.0.stroke_path(path, &Self::paint(strong, over), &stroke, Transform::identity(), None);
    }
    fn fill(&mut self, path: &Path, strong: f32, over: bool) {
        self.0.fill_path(path, &Self::paint(strong, over), FillRule::EvenOdd, Transform::identity(), None);
    }
    fn at(&self, x: usize, y: usize) -> u8 { self.0.data()[(y * FULL + x) * 4 + 3] }
}
struct View { k: f32, dx: f32, dy: f32 }
impl View {
    fn on(&self, p: (f32, f32)) -> (f32, f32) { ((p.0 * self.k - self.dx) * SIZE as f32 + PAD as f32, (p.1 * self.k - self.dy) * SIZE as f32 + PAD as f32) }
    fn path(&self, s: &Shape, up: f32) -> Option<Path> {
        let mut b = PathBuilder::new();
        for l in &s.lines {
            for (i, p) in l.iter().enumerate() {
                let (x, y) = self.on(*p);
                if i == 0 { b.move_to(x, y - up) } else { b.line_to(x, y - up) }
            }
            if s.kind == 3 { b.close() }
        }
        // What lies wholly outside costs nothing.
        b.finish().filter(|p| { let r = p.bounds(); let f = FULL as f32 + 8.; r.right() > -8. && r.bottom() > -8. && r.left() < f && r.top() < f })
    }
}
/// How wide at zoom 12, how bright, and whether it is a big one.
fn road(class: &str) -> Option<(f32, f32, bool)> {
    Some(match class {
        "motorway" => (3.0, 1.0, true),
        "trunk" => (2.5, 0.9, true),
        "primary" => (2.1, 0.75, true),
        "secondary" => (1.6, 0.6, true),
        "tertiary" => (1.3, 0.9, false),
        "minor" | "busway" => (0.9, 0.62, false),
        "service" | "track" => (0.6, 0.4, false),
        "path" | "pier" | "raceway" => (0.4, 0.24, false),
        _ => return None,
    })
}
fn blur(v: &mut [f32], r: usize) {
    let mut line = vec![0.; FULL];
    for _ in 0..3 {
        for (step, jump) in [(1, FULL), (FULL, 1)] {
            for row in 0..FULL {
                let at = |i: usize| row * jump + i * step;
                let mut sum: f32 = (0..=r).map(|i| v[at(i)]).sum::<f32>() + r as f32 * v[at(0)];
                for i in 0..FULL {
                    line[i] = sum / (2 * r + 1) as f32;
                    sum += v[at((i + r + 1).min(FULL - 1))] - v[at(i.saturating_sub(r))];
                }
                for i in 0..FULL { v[at(i)] = line[i] }
            }
        }
    }
}
fn latitude(y: f64) -> f64 { (std::f64::consts::PI * (1. - 2. * y)).sinh().atan().to_degrees() }

fn draw(z: u32, x: u32, y: u32, all: &Shapes, below: Option<&[Shape]>) -> (image::RgbImage, Vec<Value>) {
    let up = z.saturating_sub(DEEP);
    let (parent_x, parent_y) = (x >> up, y >> up);
    let view = View { k: (1 << up) as f32, dx: (x - (parent_x << up)) as f32, dy: (y - (parent_y << up)) as f32 };
    let layer = |n: &str| all.get(n).map_or(&[][..], |v| v);
    let (mut big, mut small, mut rail, mut water, mut house) = (Sheet::new(), Sheet::new(), Sheet::new(), Sheet::new(), Sheet::new());

    for s in layer("water") { if let Some(p) = view.path(s, 0.) { water.fill(&p, 1., false) } }
    for s in layer("waterway") { if s.kind == 2 && let Some(p) = view.path(s, 0.) { water.line(&p, if s.text("class") == "river" { 1.6 } else { 0.9 }, 0.7, false, None) } }

    let grow = 1.36f32.powi(z as i32 - 12);
    let mut roads: Vec<(f32, f32, bool, Path)> = Vec::new();
    for s in layer("transportation").iter().filter(|s| s.kind == 2) {
        let Some(p) = view.path(s, 0.) else { continue };
        let class = s.text("class");
        if matches!(class, "rail" | "transit") {
            rail.line(&p, (1.0 * grow).clamp(0.7, 2.2), 0.75, false, Some([7., 4.]));
        } else if let Some((w, strong, main)) = road(class) {
            if class == "path" && z < 15 { continue }
            let deep = if s.text("brunnel") == "tunnel" { 0.45 } else { 1. };
            roads.push(((w * grow).clamp(0.7, 26.), strong * deep, main, p));
        }
    }
    roads.sort_by(|a, b| a.1.total_cmp(&b.1));
    // First all of them in full, then hollow: crossings stay open, only the edges shine.
    for (w, strong, main, p) in &roads { (if *main { &mut big } else { &mut small }).line(p, *w, *strong, false, None) }
    for (w, strong, main, p) in &roads {
        if *w > 4.5 { (if *main { &mut big } else { &mut small }).line(p, w - 2.4, strong * 0.22, true, None) }
    }
    for (w, strong, main, p) in &roads {
        if *main && *w > 9. { big.line(p, 1.1, strong * 0.8, false, Some([9., 12.])) }
    }
    for s in layer("boundary").iter().filter(|s| !s.is("maritime")) {
        if let Some(p) = view.path(s, 0.) && s.number("admin_level").is_some_and(|l| l <= if z < 8 { 4. } else { 8. }) {
            rail.line(&p, 1.1, if s.number("admin_level") == Some(2.) { 0.9 } else { 0.4 }, false, Some([3., 3.]));
        }
    }

    if z >= DEEP {
        // Metres to pixels; the houses lean to the north, as seen from a high place in the south.
        let metre = SIZE as f64 * f64::from(1u32 << z) / (40_075_017. * latitude((f64::from(y) + 0.5) / f64::from(1u32 << z)).to_radians().cos());
        let lean = View { dy: view.dy - view.k, ..view };
        let mut houses: Vec<(f32, &View, &Shape)> = [(&view, layer("building")), (&lean, below.unwrap_or_default())].into_iter()
            .flat_map(|(v, l)| l.iter().map(move |s| (s.lines.iter().flatten().map(|p| v.on(*p).1).fold(f32::MIN, f32::max), v, s)))
            .filter(|h| h.2.kind == 3 && !h.2.is("hide_3d")).collect();
        houses.sort_by(|a, b| a.0.total_cmp(&b.0));
        for (_, v, s) in houses {
            let rise = if z > DEEP { (s.number("render_height").unwrap_or(5.).clamp(3., 900.) * metre * 0.6) as f32 } else { 0. };
            let Some(roof) = v.path(s, rise).or_else(|| v.path(s, 0.)) else { continue };
            if rise > 1.5 {
                let low = (s.number("render_min_height").unwrap_or(0.).max(0.) * metre * 0.6) as f32;
                let (mut walls, mut posts) = (PathBuilder::new(), PathBuilder::new());
                for l in &s.lines {
                    for w in l.windows(2) {
                        let ((ax, ay), (bx, by)) = (v.on(w[0]), v.on(w[1]));
                        let mut quad = PathBuilder::new();
                        quad.move_to(ax, ay - low); quad.line_to(bx, by - low); quad.line_to(bx, by - rise); quad.line_to(ax, ay - rise); quad.close();
                        if let Some(q) = quad.finish() { house.fill(&q, 0.13, true) }
                        walls.move_to(ax, ay - low); walls.line_to(bx, by - low);
                        posts.move_to(ax, ay - low); posts.line_to(ax, ay - rise);
                    }
                }
                if let Some(p) = posts.finish() { house.line(&p, 0.8, 0.34, false, None) }
                if let Some(p) = walls.finish() { house.line(&p, 0.8, 0.3, false, None) }
            }
            house.fill(&roof, 0.24, true);
            house.line(&roof, if z > 15 { 1.2 } else { 0.8 }, if z > DEEP { 0.95 } else { 0.5 }, false, None);
        }
    }

    let mut glow: Vec<f32> = (0..FULL * FULL).map(|i| { let (x, y) = (i % FULL, i / FULL); f32::from(big.at(x, y)) + 0.35 * f32::from(small.at(x, y)) }).collect();
    blur(&mut glow, 4);
    let mut out = image::RgbImage::new(2 * SIZE as u32, SIZE as u32);
    for (px, py, c) in out.enumerate_pixels_mut() {
        let (hx, hy) = (px as usize % SIZE + PAD, py as usize + PAD);
        c.0 = if (px as usize) < SIZE { [big.at(hx, hy), small.at(hx, hy), rail.at(hx, hy)] } else { [water.at(hx, hy), house.at(hx, hy), (glow[hy * FULL + hx] * 1.5).min(255.) as u8] };
    }

    // --- names
    let n = f64::from(1u32 << z);
    let spot = |p: (f32, f32)| {
        let (fx, fy) = (p.0 * view.k - view.dx, p.1 * view.k - view.dy);
        ((0. ..1.).contains(&fx) && (0. ..1.).contains(&fy)).then(|| (latitude((f64::from(y) + f64::from(fy)) / n), (f64::from(x) + f64::from(fx)) / n * 360. - 180.))
    };
    let called = |s: &Shape| ["name:en", "name:latin", "name"].iter().map(|k| s.text(k)).find(|t| !t.is_empty()).map(|t| t.chars().take(60).collect::<String>());
    let mut names = Vec::new();
    for s in layer("place") {
        let least = match s.text("class") { "town" => 9, "village" => 11, "suburb" => 12, "quarter" | "neighbourhood" | "hamlet" => 14, _ => continue };
        if z >= least && let (Some(at), Some(name)) = (s.lines.first().and_then(|l| spot(*l.first()?)), called(s)) {
            names.push((s.number("rank").unwrap_or(30.) + f64::from(least) * 3., json!({"name": name, "lat": at.0, "lon": at.1, "kind": "place", "turn": 0})));
        }
    }
    if z > DEEP {
        let mut had = std::collections::HashSet::new();
        for s in layer("transportation_name") {
            let Some((width, _, main)) = road(s.text("class")).filter(|r| r.0 > 0.7) else { continue };
            let Some(l) = s.lines.iter().max_by_key(|l| l.len()).filter(|l| l.len() > 1) else { continue };
            let i = (l.len() - 1) / 2;
            let mid = ((l[i].0 + l[i + 1].0) / 2., (l[i].1 + l[i + 1].1) / 2.);
            if let (Some(at), Some(name)) = (spot(mid), called(s)) && had.insert(name.clone()) {
                let mut turn = (l[i + 1].1 - l[i].1).atan2(l[i + 1].0 - l[i].0).to_degrees();
                if turn.abs() > 90. { turn -= 180f32.copysign(turn) }
                names.push((if main { 60. } else { 80. } - f64::from(width), json!({"name": name, "lat": at.0, "lon": at.1, "kind": "road", "turn": turn.round()})));
            }
        }
    }
    names.sort_by(|a, b| a.0.total_cmp(&b.0));
    names.truncate(12);
    (out, names.into_iter().map(|n| n.1).collect())
}

/// Drawn once, kept on disk.
pub fn piece(z: u32, x: u32, y: u32) -> Result<(PathBuf, Value), String> {
    if z > MOST || x >= 1 << z || y >= 1 << z {
        return Err("no such piece".into());
    }
    let base = crate::cache_dir().join("tiles/light-1").join(format!("{z}-{x}-{y}"));
    let (picture, names) = (base.with_extension("png"), base.with_extension("json"));
    let fresh = fs::metadata(&picture).and_then(|m| m.modified()).ok().and_then(|t| t.elapsed().ok()).is_some_and(|a| a.as_secs() < 30 * 86400);
    if fresh && let Some(n) = fs::read(&names).ok().and_then(|b| serde_json::from_slice(&b).ok()) {
        return Ok((picture, n));
    }
    let up = z.saturating_sub(DEEP);
    let (sz, sx, sy) = (z - up, x >> up, y >> up);
    let all = shapes(sz, sx, sy)?;
    // A tower may reach in from the piece to the south.
    let south = (up > 0 && y & ((1 << up) - 1) == (1 << up) - 1 && sy + 1 < 1 << sz).then(|| shapes(sz, sx, sy + 1).ok()).flatten();
    let (out, list) = draw(z, x, y, &all, south.as_ref().and_then(|s| s.get("building")).map(|v| &v[..]));
    let mut png = Vec::new();
    out.write_to(&mut std::io::Cursor::new(&mut png), image::ImageFormat::Png).map_err(|e| e.to_string())?;
    let list = Value::Array(list);
    crate::write(&names, list.to_string().as_bytes()).and_then(|()| crate::write(&picture, &png)).map_err(|e| e.to_string())?;
    Ok((picture, list))
}

#[cfg(test)]
mod tests {
    use super::*;
    fn field(n: u8, b: &[u8]) -> Vec<u8> { [&[n << 3 | 2, b.len() as u8][..], b].concat() }
    /// One motorway from the left edge to the right one, in the middle.
    fn tile() -> Vec<u8> {
        let zig = |n: u32| { let n = n << 1; vec![n as u8 & 127 | 128, (n >> 7) as u8 & 127 | 128, (n >> 14) as u8] };
        let geometry = [vec![9], zig(0), zig(2048), vec![10], zig(4096), zig(0)].concat();
        let shape = [field(2, &[0, 0]), vec![3 << 3, 2], field(4, &geometry)].concat();
        let layer = [field(1, b"transportation"), field(2, &shape), field(3, b"class"), field(4, &field(1, b"motorway")), vec![5 << 3, 0x80, 0x20]].concat();
        field(3, &layer)
    }
    #[test]
    fn a_road_is_read_and_shines() {
        let t = tile();
        let all = read(&t, &["transportation"]);
        let s = &all["transportation"][0];
        assert_eq!((s.text("class"), &s.lines[0][..]), ("motorway", &[(0., 0.5), (1., 0.5)][..]));
        let (p, _) = draw(12, 5, 5, &all, None);
        assert!(p.get_pixel(256, 256).0[0] > 200 && p.get_pixel(256, 100).0[0] == 0);
        assert!(p.get_pixel(512 + 256, 262).0[2] > 0, "it glows");
        // Drawn larger from the same shapes: at zoom 15 it lies on the edge of two pieces.
        let (p, _) = draw(15, 0, 0, &all, None);
        assert!(p.get_pixel(256, 511).0[0] > 20 && p.get_pixel(256, 256).0[0] == 0);
    }
    #[test]
    fn broken_pieces_do_no_harm() {
        let t = tile();
        for n in 0..t.len() {
            let _ = draw(3, 0, 0, &read(&t[..n], &["transportation"]), None);
            let mut bad = t.clone();
            bad[n] ^= 0xff;
            let _ = draw(16, 1, 2, &read(&bad, &["transportation"]), None);
        }
        assert!(piece(3, 8, 0).is_err() && piece(18, 0, 0).is_err());
    }
}
