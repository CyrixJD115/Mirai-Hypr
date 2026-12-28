//! Where on a wallpaper something is easiest to read, or where most goes on.

use std::path::Path;

const W: usize = 96;
const H: usize = 54;

/// The middle of the calmest (or liveliest) place for something `w` by `h`
/// large, all as parts of the screen.
pub fn find(wallpaper: &Path, w: f64, h: f64, busy: bool, others: &[[f64; 4]]) -> Result<(f64, f64), String> {
    let still = den_core::walls::make_still(&wallpaper.to_string_lossy())?;
    let fail = |e: &dyn std::fmt::Display| format!("{}: {e}", wallpaper.display());
    let reader = image::ImageReader::open(&still).and_then(|r| r.with_guessed_format()).map_err(|e| fail(&e))?;
    let small = reader.decode().map_err(|e| fail(&e))?.thumbnail(400, 400).resize_to_fill(W as u32, H as u32, image::imageops::FilterType::Triangle).into_luma8();
    Ok(best(&small.into_raw(), w, h, busy, others))
}

fn best(light: &[u8], w: f64, h: f64, busy: bool, others: &[[f64; 4]]) -> (f64, f64) {
    let at = |x: usize, y: usize| f64::from(light[y * W + x]);
    // How much changes from one point to the next, summed up from the corner.
    let mut sum = vec![0.0; (W + 1) * (H + 1)];
    for y in 0..H {
        for x in 0..W {
            let d = (at(x, y) - at((x + 1).min(W - 1), y)).abs() + (at(x, y) - at(x, (y + 1).min(H - 1))).abs();
            sum[(y + 1) * (W + 1) + x + 1] = d + sum[y * (W + 1) + x + 1] + sum[(y + 1) * (W + 1) + x] - sum[y * (W + 1) + x];
        }
    }
    // Not under the bar or the dock.
    let (left, top) = (2, 5);
    let (pw, ph) = (((w * W as f64).ceil() as usize).clamp(1, W - 2 * left), ((h * H as f64).ceil() as usize).clamp(1, H - 2 * top));
    let mut found = (f64::MAX, W / 2, H / 2);
    for y in top..=H - top - ph {
        for x in left..=W - left - pw {
            let s = |x: usize, y: usize| sum[y * (W + 1) + x];
            let inside = s(x + pw, y + ph) - s(x, y + ph) - s(x + pw, y) + s(x, y);
            // Of equally good ones, the one nearer the edge leaves more room.
            let middle = 1.0 - ((x as f64 + pw as f64 / 2.0) / W as f64 - 0.5).abs();
            // On top of another widget is worse than anything.
            let (cx, cy) = ((x as f64 + pw as f64 / 2.0) / W as f64, (y as f64 + ph as f64 / 2.0) / H as f64);
            let over: f64 = others.iter().map(|o| ((w + o[2]) / 2.0 - (cx - o[0]).abs()).max(0.0) * ((h + o[3]) / 2.0 - (cy - o[1]).abs()).max(0.0)).sum();
            let score = if busy { -inside } else { inside } / (pw * ph) as f64 + middle * 0.05 + over * 1e6;
            if score < found.0 {
                found = (score, x, y);
            }
        }
    }
    ((found.1 as f64 + pw as f64 / 2.0) / W as f64, (found.2 as f64 + ph as f64 / 2.0) / H as f64)
}

/// What sort of picture it is, by its colours alone: `plants`, `space`,
/// `landscape`, `minimalist`, `abstract` or `city`.
pub fn sort(wallpaper: &Path) -> Result<&'static str, String> {
    let still = den_core::walls::make_still(&wallpaper.to_string_lossy())?;
    let fail = |e: &dyn std::fmt::Display| format!("{}: {e}", wallpaper.display());
    let reader = image::ImageReader::open(&still).and_then(|r| r.with_guessed_format()).map_err(|e| fail(&e))?;
    let small = reader.decode().map_err(|e| fail(&e))?.thumbnail(400, 400).resize_to_fill(W as u32, H as u32, image::imageops::FilterType::Triangle).into_rgb8();
    let all: Vec<_> = small.pixels().map(|p| den_core::lch::to_lch(p.0)).collect();
    Ok(sort_of(&all))
}

fn sort_of(all: &[den_core::lch::Lch]) -> &'static str {
    let n = all.len().max(1) as f32;
    let part = |f: &dyn Fn(&den_core::lch::Lch) -> bool| all.iter().filter(|p| f(p)).count() as f32 / n;
    let light = |s: &[den_core::lch::Lch]| s.iter().map(|p| p.0).sum::<f32>() / s.len().max(1) as f32;
    let change = all.chunks(W).flat_map(|r| r.windows(2)).map(|p| (p[0].0 - p[1].0).abs()).sum::<f32>() / n;
    let vivid = part(&|p| p.1 > 0.08);
    if part(&|p| p.1 > 0.04 && (110.0..165.0).contains(&p.2)) > 0.35 {
        "plants"
    } else if part(&|p| p.0 < 0.28) > 0.6 {
        "space"
    } else if change < 0.008 {
        "minimalist"
    } else if light(&all[..all.len() / 3]) > light(&all[all.len() * 2 / 3..]) + 0.12 {
        "landscape"
    } else if vivid > 0.45 {
        "abstract"
    } else {
        "city"
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tells_pictures_apart() {
        let fill = |f: &dyn Fn(usize) -> (f32, f32, f32)| (0..W * H).map(f).collect::<Vec<_>>();
        assert_eq!(sort_of(&fill(&|_| (0.5, 0.1, 140.0))), "plants");
        assert_eq!(sort_of(&fill(&|_| (0.1, 0.02, 250.0))), "space");
        assert_eq!(sort_of(&fill(&|_| (0.8, 0.01, 60.0))), "minimalist");
        assert_eq!(sort_of(&fill(&|i| (if i < W * H / 2 { 0.9 } else { 0.4 } - (i % 2) as f32 * 0.05, 0.02, 60.0))), "landscape");
        assert_eq!(sort_of(&fill(&|i| (0.6 + (i % 2) as f32 * 0.1, 0.15, 20.0))), "abstract");
        assert_eq!(sort_of(&[]), "minimalist");
    }

    #[test]
    fn finds_calm_and_lively_places() {
        // Stripes on the left two thirds, plain on the right.
        let light: Vec<u8> = (0..W * H).map(|i| if i % W < 64 && i % 2 == 0 { 200 } else { 20 }).collect();
        assert!(best(&light, 0.2, 0.2, false, &[]).0 > 0.75);
        assert!(best(&light, 0.2, 0.2, true, &[]).0 < 0.6);
        let (_, y) = best(&light, 0.2, 0.2, false, &[[0.85, 0.3, 0.3, 0.5]]);
        assert!(y > 0.6, "not on top of another one");
        let (x, y) = best(&light, 5.0, 5.0, false, &[]); // larger than the screen
        assert!((0.0..=1.0).contains(&x) && (0.0..=1.0).contains(&y));
    }
}
