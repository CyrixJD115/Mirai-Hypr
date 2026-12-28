//! The FurArchy look for Iced programs: colours that follow the desktop's
//! theme, motion, widgets, and the living scene behind them.

pub mod curve;
pub mod effect;
pub mod fan;
pub mod gauge;
pub mod holo;
pub mod motion;
pub mod picker;
pub mod scene;
pub mod widgets;

pub use holo::round;

use den_core::theme::Palette;
use iced::{Color, Font, font};

pub const FONT: Font = Font::with_name("JetBrainsMono Nerd Font");
pub const LIGHT: Font = Font { weight: font::Weight::Light, ..FONT };

/// Use the graphics chip that is already awake: these windows don't need the
/// big one, and waking it costs battery. Call this first in `main`.
pub fn prefer_low_power() {
    if std::env::var_os("WGPU_POWER_PREF").is_none() {
        // SAFETY: called before any other thread exists.
        unsafe { std::env::set_var("WGPU_POWER_PREF", "low") };
    }
    // With a built-in GPU there is no need to load NVIDIA's driver, which
    // takes memory and wakes the other chip.
    let vendor = |v: &str| std::fs::read_dir("/sys/class/drm").into_iter().flatten().flatten().any(|c| std::fs::read_to_string(c.path().join("device/vendor")).is_ok_and(|t| t.trim() == v));
    if vendor("0x8086") || vendor("0x1002") {
        for (k, v) in [("VK_LOADER_DRIVERS_DISABLE", "*nvidia*"), ("WGPU_BACKEND", "vulkan")] {
            if std::env::var_os(k).is_none() {
                // SAFETY: still the only thread.
                unsafe { std::env::set_var(k, v) };
            }
        }
    }
}

/// `#rrggbb`, else grey.
pub fn hex(s: &str) -> Color {
    let part = |i: usize| s.get(i..i + 2).and_then(|p| u8::from_str_radix(p, 16).ok());
    match (part(1), part(3), part(5)) {
        (Some(r), Some(g), Some(b)) => Color::from_rgb8(r, g, b),
        _ => Color::from_rgb8(128, 128, 128),
    }
}

pub fn to_hex(c: Color) -> String {
    let [r, g, b, _] = c.into_rgba8();
    format!("#{r:02X}{g:02X}{b:02X}")
}

pub fn mix(a: Color, b: Color, t: f32) -> Color {
    let m = |a: f32, b: f32| a + (b - a) * t;
    Color { r: m(a.r, b.r), g: m(a.g, b.g), b: m(a.b, b.b), a: m(a.a, b.a) }
}

pub fn fade(c: Color, a: f32) -> Color {
    Color { a: c.a * a.clamp(0.0, 1.0), ..c }
}

/// The colours of a window, ready to draw with.
#[derive(Clone, Copy, PartialEq, Debug)]
pub struct Skin {
    pub accent: Color,
    pub second: Color,
    pub danger: Color,
    pub good: Color,
    pub bg: Color,
    pub ink: Color,
    pub fg: Color,
    pub dim: Color,
    pub line: Color,
}

impl From<&Palette> for Skin {
    fn from(p: &Palette) -> Self {
        Self {
            accent: hex(&p.accent), second: hex(&p.second), danger: hex(&p.danger), good: hex(&p.good), bg: hex(&p.bg),
            ink: hex(&p.ink), fg: hex(&p.fg), dim: hex(&p.dim), line: hex(&p.line),
        }
    }
}

impl Skin {
    pub fn mix(&self, to: &Self, t: f32) -> Self {
        let m = |a, b| mix(a, b, t);
        Self {
            accent: m(self.accent, to.accent), second: m(self.second, to.second), danger: m(self.danger, to.danger),
            good: m(self.good, to.good), bg: m(self.bg, to.bg), ink: m(self.ink, to.ink), fg: m(self.fg, to.fg),
            dim: m(self.dim, to.dim), line: m(self.line, to.line),
        }
    }

    /// The same colours, see-through: for things that fade in.
    pub fn faded(&self, a: f32) -> Self {
        let f = |c| fade(c, a);
        Self {
            accent: f(self.accent), second: f(self.second), danger: f(self.danger), good: f(self.good), bg: f(self.bg),
            ink: f(self.ink), fg: f(self.fg), dim: f(self.dim), line: f(self.line),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn colours_survive_the_trip() {
        for c in ["#00E0F0", "#081020", "#FFFFFF"] {
            assert_eq!(to_hex(hex(c)), c);
        }
        assert_eq!(to_hex(hex("oops")), "#808080");
        assert_eq!(to_hex(mix(hex("#000000"), hex("#FFFFFF"), 0.5)), "#808080");
    }
}
