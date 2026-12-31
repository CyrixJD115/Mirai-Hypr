//! The list on the left. The names are those of the old Den, so that
//! `den open NAME` and `mirai-den NAME` lead to the same.

use serde_json::{Value, json};

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum How {
    /// Made from the catalogue: the page's name there, and what it says on top.
    Rows(&'static str, &'static str),
    /// A page of its own: its file in `qml/pages`, the catalogue's page whose
    /// rows are on it as well, and what it says on top. See `src/pages`.
    Own(&'static str, &'static str, &'static str),
    Panels,
    Everything,
    About,
    Home,
}
use How::{About, Everything, Home, Own, Panels, Rows};

pub struct Entry {
    pub name: &'static str,
    pub glyph: &'static str,
    pub how: How,
}

const fn e(name: &'static str, glyph: &'static str, how: How) -> Entry {
    Entry { name, glyph, how }
}

pub const NAV: [(&str, &[Entry]); 6] = [
    ("", &[e("Home", "\u{F02DC}", Home), e("Themes", "\u{F03D8}", Own("Themes", "themes", "What everything wears")), e("Wallpapers", "\u{F087C}", Own("Wallpapers", "wallpapers", "Behind it all")), e("Looks", "\u{F0211}", Own("Looks", "", "Whole desktops to keep"))]),
    ("Hyprland", &[
        e("Windows", "\u{F05B2}", Rows("windows", "Shape, glass and focus")),
        e("Animations", "\u{F05D8}", Own("Animations", "animations", "How things move")),
        e("Shortcuts", "\u{F030C}", Own("Shortcuts", "", "What your hands know")),
        e("App rules", "\u{F0279}", Own("Rules", "", "Who opens where")),
    ]),
    ("Shell", &[
        e("Panels", "\u{F10AB}", Panels),
        e("Hologram", "\u{F0AFA}", Rows("hologram", "From modern to futuristic")),
        e("Performance", "\u{F04C5}", Own("Performance", "performance", "How often it draws")),
        e("Sounds", "\u{F0313}", Own("Sounds", "sounds", "What you hear")),
        e("Island", "\u{F1050}", Rows("island", "What matters now")),
        e("Launcher", "\u{F14DE}", Rows("launcher", "Finding things")),
        e("Sidebars", "\u{F10AC}", Rows("sidebars", "Left and right")),
        e("Desktop", "\u{F0379}", Rows("widgets", "Wallpaper and clock")),
        e("Widgets", "\u{F072C}", Own("Widgets", "", "Small things that live on the desktop")),
        e("Alerts", "\u{F009A}", Rows("alerts", "What tells you things")),
    ]),
    ("System", &[
        e("Agents", "\u{F06A9}", Own("Agents", "", "Who may help you")),
        e("Reactions", "\u{F0241}", Own("Reactions", "", "When this, then that")),
        e("Plugins", "\u{F0431}", Own("Plugins", "", "What Hyprland learned")),
        e("Login & lock", "\u{F033E}", Own("Login", "lock", "While you are away")),
        e("Input", "\u{F037D}", Rows("input", "Hands on")),
        e("Everything", "\u{F0493}", Everything),
    ]),
    ("Computer", &[
        e("Displays", "\u{F0379}", Own("Displays", "", "What you look at")),
        e("Sound", "\u{F057E}", Own("Sound", "", "Loud and quiet")),
        e("Network", "\u{F05A9}", Own("Network", "", "With and without wires")),
        e("Power", "\u{F0079}", Own("Power", "", "How long it lasts")),
        e("Updates", "\u{F06B0}", Own("Updates", "", "What is new")),
        e("Backups", "\u{F006F}", Own("Backups", "backups", "A way back")),
    ]),
    ("Extras", &[
        e("General", "\u{F0493}", Rows("general", "Hands on")),
        e("Terminal", "\u{F018D}", Rows("terminal", "Where you type")),
        e("Fyzen Explorer", "\u{F024B}", Rows("fyzen", "Your file manager")),
        e("Screenshots", "\u{F0E51}", Own("Screenshots", "shots", "What you catch")),
        e("Gaming", "\u{F0297}", Own("Gaming", "gaming", "While you play")),
        e("Dictation", "\u{F036C}", Own("Dictation", "", "Speak, and it is written")),
        e("Lights", "\u{F0335}", Own("Lights", "lights", "What glows")),
        e("Phone", "\u{F011C}", Own("Phone", "", "The one in your pocket")),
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
        Own(_, "", _) => None,
        Rows(p, _) | Own(_, p, _) => Some(p),
        Panels => Some("bar"),
        Everything => Some("everything"),
        About | Home => None,
    }
}

/// `old` says of a name whether only the old Den has all of it.
pub fn list(old: impl Fn(&str) -> bool) -> Value {
    NAV.iter().map(|(name, items)| json!({ "name": name, "items": items.iter().map(|e| json!({ "name": e.name, "glyph": e.glyph, "old": old(e.name) })).collect::<Value>() })).collect()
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
