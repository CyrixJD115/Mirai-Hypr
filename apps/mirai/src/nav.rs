//! The list on the left. The names are those of the old Den, so that
//! `den open NAME` and `mirai-den NAME` lead to the same.

use serde_json::{Value, json};

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum How {
    /// Made from the catalogue: the page's name there, and what it says on top.
    Rows(&'static str, &'static str),
    /// The same, but the old Den has more on it.
    Part(&'static str, &'static str),
    Panels,
    Everything,
    About,
    Home,
    /// Only the old Den has it so far.
    Old,
}
use How::{About, Everything, Home, Old, Panels, Part, Rows};

pub struct Entry {
    pub name: &'static str,
    pub glyph: &'static str,
    pub how: How,
}

const fn e(name: &'static str, glyph: &'static str, how: How) -> Entry {
    Entry { name, glyph, how }
}

pub const NAV: [(&str, &[Entry]); 6] = [
    ("", &[e("Home", "\u{F02DC}", Home), e("Themes", "\u{F03D8}", Part("themes", "What everything wears")), e("Wallpapers", "\u{F087C}", Part("wallpapers", "Behind it all")), e("Looks", "\u{F0211}", Old)]),
    ("Hyprland", &[
        e("Windows", "\u{F05B2}", Rows("windows", "Shape, glass and focus")),
        e("Animations", "\u{F05D8}", Part("animations", "How things move")),
        e("Shortcuts", "\u{F030C}", Old),
        e("App rules", "\u{F0279}", Old),
    ]),
    ("Shell", &[
        e("Panels", "\u{F10AB}", Panels),
        e("Hologram", "\u{F0AFA}", Rows("hologram", "Light and motion")),
        e("Performance", "\u{F04C5}", Part("performance", "How often it draws")),
        e("Sounds", "\u{F0313}", Part("sounds", "What you hear")),
        e("Island", "\u{F1050}", Rows("island", "What matters now")),
        e("Launcher", "\u{F14DE}", Rows("launcher", "Finding things")),
        e("Sidebars", "\u{F10AC}", Rows("sidebars", "Left and right")),
        e("Desktop", "\u{F0379}", Rows("widgets", "Wallpaper and clock")),
        e("Widgets", "\u{F072C}", Old),
        e("Alerts", "\u{F009A}", Rows("alerts", "What tells you things")),
    ]),
    ("System", &[
        e("Agents", "\u{F06A9}", Old),
        e("Reactions", "\u{F0241}", Old),
        e("Plugins", "\u{F0431}", Old),
        e("Login & lock", "\u{F033E}", Part("lock", "While you are away")),
        e("Input", "\u{F037D}", Rows("input", "Hands on")),
        e("Everything", "\u{F0493}", Everything),
    ]),
    ("Computer", &[
        e("Displays", "\u{F0379}", Old),
        e("Sound", "\u{F057E}", Old),
        e("Network", "\u{F05A9}", Old),
        e("Power", "\u{F0079}", Old),
        e("Updates", "\u{F06B0}", Old),
        e("Backups", "\u{F006F}", Part("backups", "A way back")),
    ]),
    ("Extras", &[
        e("General", "\u{F0493}", Rows("general", "Hands on")),
        e("Terminal", "\u{F018D}", Rows("terminal", "Where you type")),
        e("Fyzen Explorer", "\u{F024B}", Rows("fyzen", "Your file manager")),
        e("Screenshots", "\u{F0E51}", Part("shots", "What you catch")),
        e("Gaming", "\u{F0297}", Part("gaming", "While you play")),
        e("Dictation", "\u{F036C}", Old),
        e("Lights", "\u{F0335}", Part("lights", "What glows")),
        e("Phone", "\u{F011C}", Old),
        e("About", "\u{F02FD}", About),
    ]),
];

pub fn all() -> impl Iterator<Item = &'static Entry> {
    NAV.iter().flat_map(|(_, items)| items.iter())
}

/// By its name in the list, or as the catalogue calls it.
pub fn find(name: &str) -> Option<&'static Entry> {
    let name = name.trim();
    // Both are panels now; menus and habits still say the old names.
    let name = if name.eq_ignore_ascii_case("dock") { "Panels" } else { name };
    all().find(|e| e.name.eq_ignore_ascii_case(name)).or_else(|| all().find(|e| shows(e.how) == Some(name)))
}

/// The catalogue's page that it shows.
pub fn shows(how: How) -> Option<&'static str> {
    match how {
        Rows(p, _) | Part(p, _) => Some(p),
        Panels => Some("bar"),
        Everything => Some("everything"),
        About | Home | Old => None,
    }
}

pub fn list() -> Value {
    NAV.iter().map(|(name, items)| json!({ "name": name, "items": items.iter().map(|e| json!({ "name": e.name, "glyph": e.glyph, "old": e.how == Old })).collect::<Value>() })).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_page_of_the_catalogue_has_a_place() {
        for (page, _) in den_core::settings::PAGES {
            assert!(all().any(|e| shows(e.how) == Some(page)), "{page}");
        }
        for s in den_core::settings::catalog() {
            assert!(all().any(|e| shows(e.how) == Some(s.page)), "{}", s.id);
        }
        assert_eq!(find("login & LOCK").map(|e| e.name), Some("Login & lock"));
        assert_eq!(find("widgets").map(|e| e.name), Some("Widgets"), "a name in the list comes first");
        assert_eq!((find("bar").map(|e| e.name), find("dock").map(|e| e.name)), (Some("Panels"), Some("Panels")));
        assert!(find("nowhere").is_none());
    }
}
