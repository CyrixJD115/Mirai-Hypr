//! What Mirai is and where it comes from, told in one place for `den about` and
//! the About page. docs/ABOUT.md tells it at greater length.

use crate::{packs, settings, theme};
use serde_json::{Value, json};

pub const LEAD: &str = "Mirai (未来) means future. It is a desktop environment of its own, built around Hyprland, for a time when people and AI agents share a computer.";

/// In this order: what came first, what it is, and where it goes.
pub const STORY: [(&str, &str); 5] = [
    ("It began as Furarchy", "Furarchy was a desktop for Arch Linux that went through several forms, one of them around KDE Plasma. It grew into something larger that needed a name of its own. Furarchy lives on as the theme with the fox tail, and in the folders that keep your settings."),
    ("More than Hyprland", "Hyprland places and draws the windows. Mirai brings the rest: panels you build yourself, an island, widgets, a lock screen, one place for every setting, and apps of its own, from a file manager to a map of your connections. All of it wears one theme."),
    ("Made with agents in mind", "Agents such as Claude Code and Codex can see and change this desktop through tools made for it. You decide what they may do, and what they change through Den can be undone. Without any AI, everything works the same."),
    ("Rust, QML and Rt", "The apps are written in Rust and the shell in QML. Rt, a framework by the same author, brings the two together: a Rust app gets a real Qt Quick interface, with no C++ to write. The new Den is the first app here made with it. More are to follow."),
    ("Still an alpha", "This is the beginning. Some of it is in use every day, some is new, and much more is planned. Things will change, and some will break."),
];

pub const MAKERS: [(&str, &str); 3] = [
    ("CyrixJD115", "The mind behind it: the ideas, the look, and where it goes"),
    ("Claude", "By Anthropic. Design and code"),
    ("ChatGPT", "By OpenAI, mostly Astra. Design and code"),
];

pub const LINKS: [(&str, &str); 3] = [
    ("Mirai", "https://github.com/CyrixJD115/Mirai-Hypr"),
    ("Rt", "https://github.com/CyrixJD115/Rt"),
    ("Fyzen Explorer", "https://github.com/CyrixJD115/Fyzen-Explorer"),
];

/// The two themes of the story: where it began, and what it became.
const THEMES: [(&str, &str, &str); 2] = [
    (theme::FURARCHY, "Where it began", "The dev's favourite"),
    (theme::DEFAULT, "What it became", "The look all others follow"),
];

/// All of it for a window, with what this checkout really has.
pub fn page() -> Value {
    let folders = theme::folders();
    let themes: Vec<Value> = THEMES.iter().filter_map(|(id, when, note)| {
        let p = packs::resolve(&folders, id)?;
        Some(json!({ "id": p.name, "title": p.title, "logo": p.logo, "accent": theme::Palette::from_colors(&p.colors).accent, "when": when, "note": note }))
    }).collect();
    let shipped = folders.last().map_or(0, |d| packs::list_in(std::slice::from_ref(d)).len());
    let parts = settings::panels::Catalog::read().map_or(0, |c| c.parts.len());
    json!({
        "lead": LEAD,
        "story": STORY.map(|(name, text)| json!({ "name": name, "text": text })),
        "makers": MAKERS.map(|(name, text)| json!({ "name": name, "text": text })),
        "links": LINKS.map(|(name, at)| json!({ "name": name, "at": at })),
        "themes": themes,
        "numbers": [{ "n": settings::catalog().len(), "of": "settings" }, { "n": parts, "of": "parts for panels" }, { "n": shipped, "of": "themes" }],
    })
}

/// The same for a terminal, in lines of at most `wide` letters.
pub fn text(wide: usize) -> String {
    let fold = |s: &str, by: &str| {
        let mut out = String::new();
        let mut at = usize::MAX;
        for word in s.split(' ') {
            let long = word.chars().count();
            if at.saturating_add(long + 1) > wide {
                out += if out.is_empty() { by } else { "\n" };
                if out.ends_with('\n') { out += by; }
                at = by.len() + long;
            } else {
                out.push(' ');
                at += long + 1;
            }
            out += word;
        }
        out + "\n"
    };
    let mut out = fold(LEAD, "");
    for (name, text) in STORY {
        out += &format!("\n{name}\n{}", fold(text, "  "));
    }
    out += "\nMade by\n";
    for (name, text) in MAKERS {
        out += &format!("  {name:<12} {text}\n");
    }
    out += "\nThe two themes of this story\n";
    for (id, when, note) in THEMES {
        out += &format!("  den theme {:<10} {when}. {note}\n", packs::short_name(id));
    }
    out.push('\n');
    for (name, at) in LINKS {
        out += &format!("  {name:<15} {at}\n");
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tells_the_whole_story_in_any_width() {
        let page = page();
        let titles: Vec<&str> = page["themes"].as_array().unwrap().iter().filter_map(|t| t["title"].as_str()).collect();
        assert_eq!(titles, ["Furarchy", "Mirai"]);
        assert!(page["numbers"].as_array().unwrap().iter().all(|n| n["n"].as_u64().unwrap() > 0), "{}", page["numbers"]);
        for wide in [40, 80] {
            let text = text(wide);
            let story = text.split("\nMade by\n").next().unwrap();
            assert!(story.lines().all(|l| l.chars().count() <= wide), "{text}");
            assert_eq!(story.split_whitespace().count(), LEAD.split(' ').count() + STORY.iter().map(|(a, b)| a.split(' ').count() + b.split(' ').count()).sum::<usize>());
        }
    }
}
