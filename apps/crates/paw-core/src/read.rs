//! What stands in a picture. Everything is read on this computer.

use image::{GrayImage, Luma, RgbaImage, imageops};
use std::process::{Command, Stdio};

const HOW_TO: &str = "In a terminal: sudo pacman -S tesseract tesseract-data-eng, and the same for other languages, such as tesseract-data-deu";

/// The languages that words can be read in, by tesseract's names: `eng`, `por`.
pub fn languages() -> Result<Vec<String>, String> {
    let out = Command::new("tesseract").arg("--list-langs").stdin(Stdio::null()).output().map_err(|_| format!("Tesseract reads the words, and it is not installed. {HOW_TO}"))?;
    // The first line is about the folder. `osd` and `equ` are no languages.
    let all: Vec<String> = String::from_utf8_lossy(&out.stdout).lines().skip(1).map(str::trim).filter(|l| !l.is_empty() && *l != "osd" && *l != "equ").map(str::to_owned).collect();
    if all.is_empty() { Err(format!("Tesseract has no language to read. {HOW_TO}")) } else { Ok(all) }
}

/// The words, read by tesseract, one below and beside the other as they stand in the picture.
pub fn words(im: &RgbaImage) -> Result<String, String> {
    let known = languages()?.join("+");
    let page = page(im);
    let mut data = format!("P5\n{} {}\n255\n", page.width(), page.height()).into_bytes();
    data.extend(page.as_raw());
    // First as a page with parts of its own. A single word or a few signs need the plainer ways.
    for way in ["3", "6", "11"] {
        let out = crate::feed("tesseract", &["-", "-", "-l", &known, "--psm", way, "--dpi", "300", "tsv"], &data)?;
        let text = layout(&String::from_utf8_lossy(&out));
        // Edges and icons are read as bars and dots.
        if text.chars().any(char::is_alphanumeric) {
            return Ok(text);
        }
    }
    Err("there are no words that can be read".into())
}

/// How light each pixel is; what is see-through is white, like a page.
fn grey(im: &RgbaImage) -> GrayImage {
    GrayImage::from_fn(im.width(), im.height(), |x, y| {
        let [r, g, b, a] = im.get_pixel(x, y).0.map(u32::from);
        Luma([(((r * 299 + g * 587 + b * 114) / 1000 * a + 255 * (255 - a)) / 255) as u8])
    })
}

/// Dark on light, with some room around and letters as large as tesseract wants them.
fn page(im: &RgbaImage) -> GrayImage {
    let mut g = grey(im);
    let (w, h) = g.dimensions();
    let mut count = [0u32; 256];
    g.pixels().for_each(|p| count[usize::from(p[0])] += 1);
    let all = w * h;
    // The shade that so many pixels do not reach.
    let shade = |many: u32| {
        let mut sum = 0;
        count.iter().position(|n| { sum += n; sum > many }).unwrap_or(255) as f32
    };
    // What only a few pixels have says nothing about light and dark. The ground is what there is most of.
    let (low, middle, high) = (shade(all / 500), shade(all / 2), shade(all - all / 500 - 1));
    let light_on_dark = middle < f32::midpoint(low, high);
    let fresh = |v: f32| {
        let v = ((v - low) / (high - low).max(1.0)).clamp(0.0, 1.0);
        Luma([((if light_on_dark { 1.0 - v } else { v }) * 255.0) as u8])
    };
    g.pixels_mut().for_each(|p| *p = fresh(f32::from(p[0])));
    let times = (1..=3).rev().find(|t| u64::from(all) * t * t <= 24_000_000).unwrap_or(1) as u32;
    if times > 1 {
        g = imageops::resize(&g, w * times, h * times, imageops::FilterType::CatmullRom);
    }
    let mut page = GrayImage::from_pixel(g.width() + 40, g.height() + 40, fresh(middle));
    imageops::replace(&mut page, &g, 20, 20);
    page
}

struct Line {
    block: u32,
    part: u32,
    top: f64,
    bottom: f64,
    /// Where each begins and ends, and what it is.
    words: Vec<(f64, f64, String)>,
}

impl Line {
    fn left(&self) -> f64 {
        self.words.first().map_or(0.0, |w| w.0)
    }

    fn right(&self) -> f64 {
        self.words.last().map_or(0.0, |w| w.1)
    }

    /// At the same height, and next to each other.
    fn beside(&self, o: &Self) -> bool {
        (self.top + self.bottom - o.top - o.bottom).abs() < (self.bottom - self.top).min(o.bottom - o.top) && (self.left() > o.right() || o.left() > self.right())
    }
}

/// Tesseract's table of words as text. Lines keep how far they are in, and the cells of
/// a table stay beside each other.
fn layout(tsv: &str) -> String {
    let (mut lines, mut last): (Vec<Line>, Option<[&str; 4]>) = (vec![], None);
    for row in tsv.lines().skip(1) {
        let cells: Vec<&str> = row.splitn(12, '\t').collect();
        let [level, page, block, part, line, _, x, y, w, h, sure, word] = cells[..] else { continue };
        let n = |s: &str| s.parse::<f64>().unwrap_or(0.0);
        // What it is hardly sure of are pictures and frames.
        if level != "5" || word.trim().is_empty() || n(sure) < 20.0 {
            continue;
        }
        let (x, y, key) = (n(x), n(y), Some([page, block, part, line]));
        if key != last {
            last = key;
            lines.push(Line { block: n(block) as u32, part: n(part) as u32, top: y, bottom: y + n(h), words: vec![] });
        }
        let line = lines.last_mut().expect("just made");
        (line.top, line.bottom) = (line.top.min(y), line.bottom.max(y + n(h)));
        line.words.push((x, x + n(w), word.trim().to_owned()));
    }
    let mut widths: Vec<f64> = lines.iter().flat_map(|l| &l.words).map(|(x, to, w)| (to - x) / w.chars().count() as f64).collect();
    if widths.is_empty() {
        return String::new();
    }
    widths.sort_by(f64::total_cmp);
    let letter = widths[widths.len() / 2].max(1.0);

    let mut blocks: Vec<Vec<Line>> = vec![];
    for l in lines {
        match blocks.last_mut() {
            Some(b) if b[0].block == l.block => b.push(l),
            _ => blocks.push(vec![l]),
        }
    }
    // Blocks beside each other with only a few words in a line are the columns of a table.
    // Those with many are the columns of an article, and are read one after the other.
    let short = |b: &[Line]| b.iter().map(|l| l.words.len()).sum::<usize>() <= b.len() * 3;
    let mut rows: Vec<Vec<Line>> = vec![];
    for b in blocks {
        let table = |before: &[Line]| {
            let pairs = b.iter().filter(|l| before.iter().any(|o| o.beside(l))).count();
            pairs * 5 >= b.len().min(before.len()) * 3 && (short(&b) || short(before))
        };
        let Some(before) = rows.last_mut().filter(|before| table(before)) else {
            rows.push(b);
            continue;
        };
        for l in b {
            match before.iter_mut().find(|o| o.beside(&l)) {
                Some(o) => {
                    o.words.extend(l.words);
                    o.words.sort_by(|a, b| a.0.total_cmp(&b.0));
                }
                None => before.push(l),
            }
        }
        before.sort_by(|a, b| a.top.total_cmp(&b.top));
    }

    let sides: Vec<(f64, f64)> = rows.iter().map(|b| (b.iter().map(Line::left).fold(f64::MAX, f64::min), b.iter().map(Line::right).fold(0.0, f64::max))).collect();
    let mut out: Vec<String> = vec![];
    for (block, (from, to)) in rows.iter().zip(&sides) {
        if !out.is_empty() {
            out.push(String::new());
        }
        // How far in a line is, it is in what stands above and below it too.
        let left = sides.iter().filter(|s| s.0 < *to && s.1 > *from).map(|s| s.0).fold(f64::MAX, f64::min);
        let mut part = (block[0].block, block[0].part);
        for l in block {
            if (l.block, l.part) != part && l.block == part.0 {
                out.push(String::new());
            }
            part = (l.block, l.part);
            let mut text = " ".repeat(((l.left() - left) / letter).round() as usize);
            let mut end = l.left();
            for (i, (x, to, word)) in l.words.iter().enumerate() {
                if i > 0 {
                    // Ordinary gaps are one space; wider ones line things up.
                    let column = ((x - left) / letter).round() as usize;
                    text += &" ".repeat(if x - end < letter * 3.0 { 1 } else { column.saturating_sub(text.chars().count()).max(2) });
                }
                text += word;
                end = *to;
            }
            out.push(text);
        }
    }
    out.join("\n")
}

/// The addresses of pages in a text.
pub fn links(text: &str) -> Vec<String> {
    let mut out: Vec<String> = vec![];
    for w in text.split(|c: char| c.is_whitespace() || "<>\"'\u{201C}\u{201D}".contains(c)) {
        let small = w.to_ascii_lowercase();
        let Some(at) = ["https://", "http://", "www."].iter().filter_map(|s| small.find(s)).min() else { continue };
        let mut link = &w[at..];
        // A sentence may end behind it, or a bracket close that was opened before.
        while let Some(end) = link.chars().last().filter(|c| ".,;:!?".contains(*c) || (*c == ')' && !link.contains('(')) || (*c == ']' && !link.contains('['))) {
            link = &link[..link.len() - end.len_utf8()];
        }
        let link = if small[at..].starts_with("www.") { format!("https://{link}") } else { link.to_owned() };
        if link.split_once("://").is_some_and(|(_, host)| host.contains('.') || host.starts_with("localhost")) && !out.contains(&link) {
            out.push(link);
        }
    }
    out
}

/// What QR and bar codes in it say.
pub fn codes(im: &RgbaImage) -> Result<Vec<String>, String> {
    let grey = grey(im);
    let (w, h) = grey.dimensions();
    let mut out: Vec<String> = vec![];
    let add = |out: &mut Vec<String>, code: String| {
        if !code.is_empty() && !out.contains(&code) {
            out.push(code);
        }
    };
    // Also light ones on a dark ground, and small ones that are easier to see when they are larger.
    let larger = (w.max(h) < 1200).then(|| imageops::resize(&grey, w * 2, h * 2, imageops::FilterType::Nearest));
    for g in std::iter::once(&grey).chain(&larger) {
        for flip in [0, 255] {
            let mut ready = rqrr::PreparedImage::prepare_from_greyscale(g.width() as usize, g.height() as usize, |x, y| g.get_pixel(x as u32, y as u32)[0] ^ flip);
            for code in ready.detect_grids() {
                if let Ok((_, text)) = code.decode() {
                    add(&mut out, text);
                }
            }
        }
    }
    // Bar codes, and what is too bent for the above. It guesses at letters like ü, so a
    // QR code that was read is not asked for again.
    let mut args = vec!["--quiet", "--raw", "--nodbus"];
    if !out.is_empty() {
        args.push("-Sqrcode.disable");
    }
    args.push("png:-");
    let bars = crate::feed("zbarimg", &args, &crate::keep::png(im)?);
    for line in bars.as_deref().map(String::from_utf8_lossy).unwrap_or_default().lines() {
        add(&mut out, line.to_owned());
    }
    match (out.is_empty(), bars) {
        (false, _) => Ok(out),
        (_, Err(e)) if e.contains("not installed") => Err("there is no QR code in it. To read bar codes too: sudo pacman -S zbar".into()),
        _ => Err("there is no code in it that can be read".into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use image::Rgba;

    fn tsv(rows: &[(u32, u32, u32, f64, f64, &str)]) -> String {
        let rows = rows.iter().map(|(block, part, line, x, y, word)| format!("5\t1\t{block}\t{part}\t{line}\t1\t{x}\t{y}\t{}\t20\t90\t{word}", word.len() * 10));
        std::iter::once("level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext".to_owned()).chain(rows).collect::<Vec<_>>().join("\n")
    }

    #[test]
    fn lines_stay_where_they_are() {
        let code = tsv(&[(1, 1, 1, 0.0, 0.0, "fn"), (1, 1, 1, 30.0, 0.0, "main()"), (1, 1, 2, 40.0, 30.0, "go();"), (1, 2, 1, 0.0, 90.0, "end")]);
        assert_eq!(layout(&code), "fn main()\n    go();\n\nend");
        // A table comes as one block for each column.
        let table = tsv(&[(1, 1, 1, 0.0, 0.0, "Name"), (1, 1, 2, 0.0, 30.0, "Fox"), (2, 1, 1, 200.0, 2.0, "Tails"), (2, 1, 2, 200.0, 31.0, "9")]);
        assert_eq!(layout(&table), "Name                Tails\nFox                 9");
        // Two columns of an article are read one after the other.
        let words = ["one", "two", "three", "four", "five"];
        let side = |block: u32, from: f64| (1..=2).flat_map(move |l| (0..5).map(move |i| (block, 1, l, from + f64::from(i) * 60.0, f64::from(l) * 30.0, words[i as usize])));
        let article: Vec<_> = side(1, 0.0).chain(side(2, 500.0)).collect();
        assert_eq!(layout(&tsv(&article)).lines().count(), 5);
        assert_eq!(layout("level\n"), "");
        assert_eq!(layout("nonsense\n1\t2\n5\ta\tb\tc\td\te\tf\tg\th\ti\t95\tword"), "word");
    }

    #[test]
    fn links_in_a_text() {
        let t = "See https://a.org/x?y=1, (http://b.net/z). or www.c.de! <https://en.wikipedia.org/wiki/Fox_(animal)> https:// http://nothing HTTPS://A.ORG \u{130}www.x.y";
        assert_eq!(links(t), ["https://a.org/x?y=1", "http://b.net/z", "https://www.c.de", "https://en.wikipedia.org/wiki/Fox_(animal)", "HTTPS://A.ORG", "https://www.x.y"]);
    }

    #[test]
    fn dark_and_light_become_the_same_page() {
        for (ground, ink) in [(20, 210), (240, 60)] {
            let mut im = RgbaImage::from_pixel(100, 40, Rgba([ground, ground, ground, 255]));
            (30..60).for_each(|x| (10..14).for_each(|y| im.put_pixel(x, y, Rgba([ink, ink, ink, 255]))));
            let p = page(&im);
            assert_eq!(p.dimensions(), (340, 160));
            assert!(p.get_pixel(2, 2)[0] > 250 && p.get_pixel(100, 100)[0] > 250 && p.get_pixel(20 + 45 * 3, 20 + 12 * 3)[0] < 5);
        }
        assert_eq!(page(&RgbaImage::new(3000, 2000)).width(), 6040);
    }
}
