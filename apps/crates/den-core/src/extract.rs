//! Colours from a picture: a theme that looks like it, and can be read.

use den_core::lch::{apart, code, to_lch};
use den_core::packs::Colors;
use std::path::Path;

/// Turn a hue a little towards another.
fn towards(h: f32, to: f32, most: f32) -> f32 {
    let d = (to - h + 540.0).rem_euclid(360.0) - 180.0;
    h + (d * 0.2).clamp(-most, most)
}

pub fn colors(pixels: impl Iterator<Item = [u8; 3]>) -> Colors {
    const BINS: usize = 36;
    let (mut weight, mut chroma, mut dark) = ([0.0_f32; BINS], [0.0_f32; BINS], [0.0_f32; BINS]);
    let mut all = 0.0;
    for p in pixels {
        let (l, c, h) = to_lch(p);
        let i = (h / 10.0) as usize % BINS;
        all += 1.0;
        if l < 0.45 {
            dark[i] += c.min(0.1);
        }
        if c > 0.035 && (0.25..0.97).contains(&l) {
            // Vivid ones count for more than large dull areas.
            weight[i] += c * c * (1.0 - (l - 0.7).abs());
            chroma[i] = chroma[i].max(c);
        }
    }
    let soft = |v: &[f32; BINS], i: usize| v[(i + BINS - 1) % BINS] * 0.5 + v[i] + v[(i + 1) % BINS] * 0.5;
    let best = |v: &[f32; BINS], ok: &dyn Fn(f32) -> bool| (0..BINS).filter(|i| ok(*i as f32 * 10.0 + 5.0)).max_by(|a, b| soft(v, *a).total_cmp(&soft(v, *b))).filter(|i| soft(v, *i) > all * 0.000_02);
    let main = best(&weight, &|_| true);
    // A grey picture gets a cool, quiet accent.
    let (hue, strong) = main.map_or((235.0, 0.03), |i| (i as f32 * 10.0 + 5.0, chroma[i].clamp(0.11, 0.17)));
    let second = best(&weight, &|h| apart(h, hue) >= 40.0).map_or(hue + if strong < 0.05 { 0.0 } else { 45.0 }, |i| i as f32 * 10.0 + 5.0);
    let deep = best(&dark, &|_| true).map_or(hue, |i| i as f32 * 10.0 + 5.0);
    let term = |h: f32| code((0.75, if strong < 0.05 { 0.09 } else { 0.14 }, towards(h, hue, 12.0)));
    [
        ("mode", "dark".to_owned()),
        ("accent", code((0.82, strong, hue))),
        ("blue", code((0.73, strong * 0.85, second))),
        ("background", code((0.18, 0.03_f32.min(strong), deep))),
        ("darker_background", code((0.10, 0.02_f32.min(strong), deep))),
        ("foreground", code((0.95, 0.012, hue))),
        ("dark_foreground", code((0.70, 0.045_f32.min(strong), deep))),
        ("muted", code((0.42, 0.055_f32.min(strong), deep))),
        ("red", term(12.0)),
        ("orange", term(55.0)),
        ("yellow", code((0.86, 0.12, towards(90.0, hue, 8.0)))),
        ("green", term(160.0)),
        ("magenta", term(310.0)),
    ]
    .map(|(k, v)| (k.to_owned(), v))
    .into()
}

pub fn from_file(path: &Path) -> Result<Colors, String> {
    let still = den_core::walls::make_still(&path.to_string_lossy())?;
    let fail = |e: &dyn std::fmt::Display| format!("{}: {e}", path.display());
    let reader = image::ImageReader::open(&still).and_then(|r| r.with_guessed_format()).map_err(|e| fail(&e))?;
    let small = reader.decode().map_err(|e| fail(&e))?.thumbnail(128, 128).into_rgba8();
    Ok(colors(small.pixels().filter(|p| p[3] > 128).map(|p| [p[0], p[1], p[2]])))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn hue(code: &str) -> f32 {
        let p = |i| u8::from_str_radix(&code[i..i + 2], 16).unwrap();
        to_lch([p(1), p(3), p(5)]).2
    }

    #[test]
    fn there_and_back() {
        for c in ["#00E0F0", "#F06A98", "#081020", "#FFFFFF", "#808080"] {
            let p = |i| u8::from_str_radix(&c[i..i + 2], 16).unwrap();
            assert_eq!(code(to_lch([p(1), p(3), p(5)])), c);
        }
    }

    #[test]
    fn takes_what_stands_out() {
        // Mostly night blue, with an orange fox and a little green.
        let night = std::iter::repeat_n([10, 16, 40], 9000);
        let c = colors(night.chain(std::iter::repeat_n([240, 130, 30], 800)).chain(std::iter::repeat_n([40, 200, 120], 200)));
        assert!(apart(hue(&c["accent"]), 60.0) < 25.0, "{c:?}");
        assert!(apart(hue(&c["blue"]), hue(&c["accent"])) > 35.0);
        assert!(apart(hue(&c["background"]), 270.0) < 25.0);
        assert!(c.iter().all(|(k, v)| k == "mode" || v.len() == 7));
    }

    #[test]
    fn grey_stays_quiet() {
        let c = colors((0..=255).map(|v| [v, v, v]));
        assert!(to_lch([0x10; 3]).1 < 0.01 && c["accent"].len() == 7);
        let p = |i| u8::from_str_radix(&c["accent"][i..i + 2], 16).unwrap();
        assert!(to_lch([p(1), p(3), p(5)]).1 < 0.06, "{}", c["accent"]);
    }
}
