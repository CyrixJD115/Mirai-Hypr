//! The fonts. Programs name what they are for, and the style says which they
//! are: Iced has a few families without a font of their own, and those stand for the uses.

use den_core::style::Fonts;
use iced::advanced::graphics::text::font_system;
use iced::{Font, font};
use std::borrow::Cow;
use std::sync::Mutex;

/// Names, texts and everything without a use of its own.
pub const FONT: Font = Font { family: font::Family::SansSerif, ..Font::DEFAULT };
/// Titles and large numbers.
pub const LIGHT: Font = Font { family: font::Family::Fantasy, weight: font::Weight::Light, ..Font::DEFAULT };
/// Small labels.
pub const LABEL: Font = Font { family: font::Family::Cursive, ..Font::DEFAULT };
/// Codes and paths, and the signs on buttons.
pub const MONO: Font = Font { family: font::Family::Monospace, ..Font::DEFAULT };

macro_rules! cut {
    ($name:literal) => {
        include_bytes!(concat!("../../../../shell/assets/fonts/SpaceGrotesk-", $name, ".ttf")).as_slice()
    };
}
/// The font to read comes with the program.
const CUTS: [&[u8]; 4] = [cut!("Light"), cut!("Regular"), cut!("Medium"), cut!("Bold")];

static WORN: Mutex<Option<Fonts>> = Mutex::new(None);

pub(crate) fn wear(fonts: &Fonts) {
    let mut worn = WORN.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
    if worn.as_ref() == Some(fonts) {
        return;
    }
    let Ok(mut system) = font_system().write() else { return };
    if fonts.main != fonts.mono || fonts.title != fonts.mono || fonts.label != fonts.mono {
        for cut in CUTS {
            system.load_font(Cow::Borrowed(cut));
        }
    }
    let db = system.raw().db_mut();
    db.set_sans_serif_family(&fonts.main);
    db.set_fantasy_family(&fonts.title);
    db.set_cursive_family(&fonts.label);
    db.set_monospace_family(&fonts.mono);
    // What is on the screen is only measured again after something was loaded, if only nothing.
    system.load_font(Cow::Owned(vec![]));
    *worn = Some(fonts.clone());
}

/// The font to read has smaller letters: a little more makes it look as large.
pub(crate) fn sized(size: f32, family: impl Fn(&Fonts) -> &String) -> f32 {
    let worn = WORN.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
    if size < 20.0 && worn.as_ref().is_some_and(|f| *family(f) != f.mono) { size + 1.0 } else { size }
}
