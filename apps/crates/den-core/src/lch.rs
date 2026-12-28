//! Colours as lightness, colourfulness and hue, the way eyes see them.

/// Lightness 0 to 1, colourfulness 0 to about 0.35, and hue in degrees.
pub type Lch = (f32, f32, f32);

pub fn to_lch([r, g, b]: [u8; 3]) -> Lch {
    let f = |v: u8| { let v = f32::from(v) / 255.0; if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) } };
    let (r, g, b) = (f(r), f(g), f(b));
    let l = (0.412_221_47 * r + 0.536_332_54 * g + 0.051_445_995 * b).cbrt();
    let m = (0.211_903_5 * r + 0.680_699_5 * g + 0.107_396_96 * b).cbrt();
    let s = (0.088_302_46 * r + 0.281_718_84 * g + 0.629_978_7 * b).cbrt();
    let (a, b) = (1.977_998_5 * l - 2.428_592_2 * m + 0.450_593_7 * s, 0.025_904_037 * l + 0.782_771_77 * m - 0.808_675_77 * s);
    (0.210_454_26 * l + 0.793_617_8 * m - 0.004_072_047 * s, a.hypot(b), b.atan2(a).to_degrees().rem_euclid(360.0))
}

fn linear((l, c, h): Lch) -> [f32; 3] {
    let (a, b) = (c * h.to_radians().cos(), c * h.to_radians().sin());
    let x = (l + 0.396_337_78 * a + 0.215_803_76 * b).powi(3);
    let y = (l - 0.105_561_346 * a - 0.063_854_17 * b).powi(3);
    let z = (l - 0.089_484_18 * a - 1.291_485_5 * b).powi(3);
    [4.076_741_7 * x - 3.307_711_6 * y + 0.230_969_94 * z, -1.268_438 * x + 2.609_757_4 * y - 0.341_319_4 * z, -0.004_196_086_3 * x - 0.703_418_6 * y + 1.707_614_7 * z]
}

/// As a code. Colours no screen can show lose colourfulness, not lightness.
pub fn code((l, mut c, h): Lch) -> String {
    let mut rgb = linear((l, c, h));
    while c > 0.0 && rgb.iter().any(|v| !(-0.0005..=1.0005).contains(v)) {
        c = (c - 0.004).max(0.0);
        rgb = linear((l, c, h));
    }
    let f = |v: f32| { let v = v.clamp(0.0, 1.0); ((if v <= 0.003_130_8 { v * 12.92 } else { 1.055 * v.powf(1.0 / 2.4) - 0.055 }) * 255.0).round() as u8 };
    format!("#{:02X}{:02X}{:02X}", f(rgb[0]), f(rgb[1]), f(rgb[2]))
}

pub fn apart(a: f32, b: f32) -> f32 {
    let d = (a - b).rem_euclid(360.0);
    d.min(360.0 - d)
}

/// From a code like `#00E0F0`.
pub fn from_code(c: &str) -> Lch {
    let p = |i| c.get(i..i + 2).and_then(|t| u8::from_str_radix(t, 16).ok()).unwrap_or(0);
    to_lch([p(1), p(3), p(5)])
}
