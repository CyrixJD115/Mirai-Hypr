//! Finding, making and applying theme packs.
//!
//! A pack contains a palette, an optional logo and backgrounds. The manifest
//! names the cover, ordered gallery, effect and optional halo. Only personal
//! packs made in Den may be changed or deleted here.

use crate::{desktop, theme};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

pub const EFFECTS: [&str; 6] = ["strands", "drift", "embers", "aurora", "grid", "none"];
pub type Colors = BTreeMap<String, String>;
/// The colours that stand for a theme, in the order Home shows them.
pub const BITS: [&str; 10] = ["accent", "blue", "magenta", "red", "orange", "yellow", "green", "foreground", "dark_foreground", "muted"];

#[derive(Clone, PartialEq, Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Pack {
    pub name: String,
    pub title: String,
    pub colors_file: PathBuf,
    pub logo: String,
    pub colors: Colors,
    pub wallpaper: String,
    pub wallpapers: Vec<String>,
    pub effect: String,
    pub mark: Vec<f64>,
    /// Made in Den, so it may be edited and deleted.
    pub mine: bool,
    /// Made from a wallpaper by itself: worn, but not offered.
    pub auto: bool,
}

/// A manifest can only select images in its own pack. A local file with the
/// same name still takes precedence over the shipped image.
fn asset(folders: &[PathBuf], name: &str, sub: &str, file: &str) -> Option<String> {
    if file.starts_with('.') || file.contains(['/', '\\']) || !crate::theme_file::image_name(file) {
        return None;
    }
    folders.iter().map(|d| d.join(name).join(sub).join(file)).find(|p| p.is_file()).map(|p| p.display().to_string())
}

/// Older hand-built packs can leave the gallery unspecified.
fn pictures(folders: &[PathBuf], name: &str, preferred: Option<&str>) -> Vec<String> {
    let mut walls = BTreeMap::new();
    for base in folders {
        for entry in std::fs::read_dir(base.join(name).join("backgrounds")).into_iter().flatten().flatten() {
            let Ok(file) = entry.file_name().into_string() else { continue };
            let path = entry.path();
            if !file.starts_with('.') && crate::theme_file::image_name(&file) && path.is_file() {
                walls.entry((Some(file.as_str()) != preferred, file)).or_insert(path);
            }
        }
    }
    walls.into_values().map(|p| p.display().to_string()).collect()
}

pub fn list_in(folders: &[PathBuf]) -> Vec<Pack> {
    let mut names: Vec<String> = folders
        .iter()
        .flat_map(|d| std::fs::read_dir(d).into_iter().flatten().flatten())
        .filter_map(|e| e.file_name().into_string().ok())
        .filter(|n| !n.starts_with('.'))
        .collect();
    names.sort_by(|a, b| {
        let order = |s: &str| match s { theme::DEFAULT => 0, theme::FURARCHY => 1, _ => 2 };
        order(a).cmp(&order(b)).then_with(|| a.cmp(b))
    });
    names.dedup();
    names.into_iter().filter_map(|n| load(folders, n)).collect()
}

fn load(folders: &[PathBuf], name: String) -> Option<Pack> {
    let (colors_file, mut colors) = theme::read_palette(folders, &name)?;
    // Keep extra application settings such as Hyprland's rgba border strings.
    colors.extend(complete(&colors));
    // Later folders are the shipped defaults; the user's file wins per field.
    let mut meta = serde_json::Map::new();
    for d in folders.iter().rev() {
        let read = std::fs::read(d.join(&name).join("theme.json")).ok();
        if let Some(Value::Object(m)) = read.and_then(|t| serde_json::from_slice(&t).ok()) {
            meta.extend(m);
        }
    }
    // A local override must never turn a shipped pack into an editable one.
    let personal = !folders.iter().skip(1).any(|base| base.join(&name).join("colors.toml").is_file());
    let text = |k: &str| meta.get(k).and_then(Value::as_str).map(str::to_owned);
    let preferred = text("wallpaper");
    let logo = asset(folders, &name, "", text("logo").as_deref().unwrap_or("logo.png")).unwrap_or_default();
    let wallpapers = if let Some(items) = meta.get("wallpapers").and_then(Value::as_array) {
        // Resolve the declared collection directly. Inherited directories may
        // contain unrelated wallpapers from older desktop installations.
        let mut seen = std::collections::HashSet::new();
        preferred.as_deref().into_iter().chain(items.iter().filter_map(Value::as_str))
            .filter(|file| seen.insert(*file))
            .filter_map(|file| asset(folders, &name, "backgrounds", file)).collect()
    } else {
        pictures(folders, &name, preferred.as_deref())
    };
    let wallpaper = wallpapers.first().cloned().unwrap_or_default();
    let original = preferred.as_deref().is_some_and(|n| Path::new(&wallpaper).file_name().is_some_and(|f| f == n));
    let mark: Vec<f64> = meta.get("mark").and_then(Value::as_array).into_iter().flatten().filter_map(Value::as_f64).collect();
    Some(Pack {
        title: text("title").unwrap_or_else(|| short_name(&name).into()),
        effect: text("effect").filter(|e| EFFECTS.contains(&e.as_str())).unwrap_or_else(|| "drift".into()),
        wallpaper,
        wallpapers,
        mark: if original && mark.len() == 3 { mark } else { vec![] },
        mine: personal && meta.get("den") == Some(&Value::Bool(true)),
        auto: personal && meta.get("auto") == Some(&Value::Bool(true)),
        colors_file,
        logo,
        colors,
        name,
    })
}

pub fn list() -> Vec<Pack> {
    list_in(&theme::folders())
}

pub fn short_name(name: &str) -> &str {
    if name == theme::FURARCHY { "furarchy" } else { name.trim_start_matches("furarchy-") }
}

/// Load a single pack for a settings change. Only listing or cycling needs
/// the other packs, which can contain large collections of user pictures.
pub fn resolve(folders: &[PathBuf], name: &str) -> Option<Pack> {
    if name.is_empty() || name.starts_with('.') || name.contains(['/', '\0']) {
        return None;
    }
    load(folders, name.into()).or_else(|| {
        let id = if name == "furarchy" { theme::FURARCHY.into() } else { format!("furarchy-{name}") };
        load(folders, id)
    })
}

/// By full or short name, including the original Vortex alias.
pub fn find<'a>(packs: &'a [Pack], name: &str) -> Option<&'a Pack> {
    packs.iter().find(|p| p.name == name).or_else(|| packs.iter().find(|p| short_name(&p.name) == name || (name == "vortex" && p.name == theme::FURARCHY)))
}

/// A colour by the name a template has for it, which is not always ours.
fn named<'a>(key: &str, colors: &'a Colors) -> &'a str {
    // foot writes its colours without the #.
    if let Some(key) = key.strip_suffix("_strip") {
        return named(key, colors).trim_start_matches('#');
    }
    let key = match key {
        "selection_background" => "selection",
        "selection_foreground" => "foreground",
        "purple" => "magenta",
        "theme_type" => "mode",
        key => key,
    };
    colors.get(key).or_else(|| colors.get("foreground")).map_or("", String::as_str)
}

fn fill(template: &str, colors: &Colors) -> String {
    let mut out = String::new();
    let mut rest = template;
    while let Some((before, after)) = rest.split_once("{{") {
        out += before;
        let Some((key, tail)) = after.split_once("}}") else {
            out += "{{";
            rest = after;
            continue;
        };
        // One that the template makes see-through itself (…}}60) would hardly be seen.
        let thin = tail.len() > 1 && tail.as_bytes()[..2].iter().all(u8::is_ascii_hexdigit);
        out += named(if thin && key.trim() == "selection_background" { "accent" } else { key.trim() }, colors);
        rest = tail;
    }
    out + rest
}

/// GTK programs: named colours, in a file of our own that theirs reads.
fn gtk_css(c: &Colors) -> String {
    let names = [
        ("accent_color", "accent"), ("accent_bg_color", "accent"), ("accent_fg_color", "darker_background"), ("window_bg_color", "background"), ("window_fg_color", "foreground"),
        ("view_bg_color", "dark_background"), ("view_fg_color", "foreground"), ("headerbar_bg_color", "dark_background"), ("headerbar_fg_color", "foreground"), ("headerbar_backdrop_color", "background"),
        ("sidebar_bg_color", "dark_background"), ("sidebar_fg_color", "foreground"), ("sidebar_backdrop_color", "background"), ("card_bg_color", "lighter_background"), ("card_fg_color", "foreground"),
        ("popover_bg_color", "lighter_background"), ("popover_fg_color", "foreground"), ("dialog_bg_color", "background"), ("dialog_fg_color", "foreground"),
        ("destructive_bg_color", "red"), ("destructive_fg_color", "darker_background"), ("success_color", "green"), ("warning_color", "yellow"), ("error_color", "red"),
        ("theme_bg_color", "background"), ("theme_fg_color", "foreground"), ("theme_base_color", "dark_background"), ("theme_text_color", "foreground"),
        ("theme_selected_bg_color", "accent"), ("theme_selected_fg_color", "darker_background"), ("borders", "muted"),
    ];
    names.iter().map(|(n, k)| format!("@define-color {n} {};\n", c[*k])).collect()
}

/// KDE programs such as Dolphin: a colour scheme.
fn kde_scheme(c: &Colors) -> String {
    let rgb = |k: &str| { let p = |i| u8::from_str_radix(c[k].get(i..i + 2).unwrap_or("00"), 16).unwrap_or(0); format!("{},{},{}", p(1), p(3), p(5)) };
    let mut out = "[General]\nColorScheme=Den\nName=Den\n\n[KDE]\ncontrast=4\n".to_owned();
    for (part, back, other) in [("Window", "background", "dark_background"), ("View", "dark_background", "background"), ("Button", "lighter_background", "background"), ("Tooltip", "lighter_background", "background"), ("Complementary", "dark_background", "background"), ("Header", "dark_background", "background"), ("Selection", "accent", "accent")] {
        let (text, quiet) = if part == "Selection" { ("darker_background", "darker_background") } else { ("foreground", "dark_foreground") };
        out += &format!("\n[Colors:{part}]\nBackgroundNormal={}\nBackgroundAlternate={}\nForegroundNormal={}\nForegroundInactive={}\nForegroundActive={}\nForegroundLink={}\nForegroundVisited={}\nForegroundNegative={}\nForegroundNeutral={}\nForegroundPositive={}\nDecorationFocus={}\nDecorationHover={}\n",
            rgb(back), rgb(other), rgb(text), rgb(quiet), rgb(if part == "Selection" { text } else { "accent" }), rgb("blue"), rgb("magenta"), rgb("red"), rgb("yellow"), rgb("green"), rgb("accent"), rgb("accent"));
    }
    out + &format!("\n[WM]\nactiveBackground={0}\nactiveForeground={1}\ninactiveBackground={0}\ninactiveForeground={2}\n", rgb("dark_background"), rgb("foreground"), rgb("dark_foreground"))
}

fn discord_css(c: &Colors) -> String {
    let vars = [
        ("background-primary", "background"), ("background-secondary", "dark_background"), ("background-secondary-alt", "darker_background"), ("background-tertiary", "darker_background"), ("background-floating", "lighter_background"),
        ("background-base-low", "background"), ("background-base-lower", "dark_background"), ("background-base-lowest", "darker_background"), ("background-surface-high", "lighter_background"), ("background-surface-higher", "lighter_background"),
        ("chat-background-default", "lighter_background"), ("channeltextarea-background", "lighter_background"), ("text-default", "foreground"), ("text-normal", "foreground"), ("text-muted", "dark_foreground"), ("header-primary", "foreground"), ("header-secondary", "dark_foreground"),
        ("interactive-normal", "dark_foreground"), ("interactive-hover", "foreground"), ("interactive-active", "accent"), ("brand-500", "accent"), ("brand-experiment", "accent"), ("text-link", "blue"), ("border-subtle", "muted"),
    ];
    let lines: String = vars.iter().map(|(n, k)| format!("  --{n}: {} !important;\n", c[*k])).collect();
    format!("/**\n * @name Den\n * @description Follows the desktop's theme\n */\n.theme-dark, .theme-darker, .theme-midnight, :root {{\n{lines}}}\n")
}

/// Programs that only follow when the user says so.
fn dress_others(home: &Path, pack: &Pack, c: &Colors) {
    let all = desktop::read(&desktop::file()).unwrap_or_default();
    let on = |k: &str| all.get(k) == Some(&Value::Bool(true));
    let keep = |file: PathBuf, text: String| {
        if let Err(e) = desktop::write(&file, text.as_bytes()) {
            eprintln!("den: {}: {e}", file.display());
        }
    };
    for v in ["gtk-3.0", "gtk-4.0"] {
        let dir = crate::config_dir().join(v);
        let (main, line) = (dir.join("gtk.css"), "@import 'den.css';");
        let now = std::fs::read_to_string(&main).unwrap_or_default();
        if on("dressGtk") {
            keep(dir.join("den.css"), gtk_css(c));
            if !now.contains(line) {
                // Imports only count at the beginning.
                let at = now.rfind("@import").and_then(|i| now[i..].find(';').map(|e| i + e + 1)).unwrap_or(0);
                keep(main, format!("{}{}{line}\n{}", &now[..at], if at > 0 { "\n" } else { "" }, &now[at..]));
            }
        } else if now.contains(line) {
            keep(main, now.replacen(&format!("\n{line}\n"), "", 1).replacen(&format!("{line}\n"), "", 1));
        }
    }
    let scheme = |name: &str| Command::new("plasma-apply-colorscheme").arg(name).stdout(Stdio::null()).stderr(Stdio::null()).status().is_ok_and(|s| s.success());
    let (globals, memory) = (crate::config_dir().join("kdeglobals"), crate::state_dir().join("kde-scheme-before"));
    let now = std::fs::read_to_string(globals).unwrap_or_default().lines().find_map(|l| l.strip_prefix("ColorScheme=").map(str::to_owned)).unwrap_or_default();
    let ours = now.starts_with("Den");
    if on("dressKde") {
        if !ours && !now.is_empty() {
            keep(memory, now);
        }
        // The same name twice changes nothing, so two take turns.
        let name = if std::fs::read_to_string(crate::config_dir().join("kdeglobals")).is_ok_and(|t| t.contains("ColorScheme=DenA")) { "DenB" } else { "DenA" };
        keep(home.join(format!(".local/share/color-schemes/{name}.colors")), kde_scheme(c).replace("=Den\n", &format!("={name}\n")));
        scheme(name);
    } else if ours {
        scheme(std::fs::read_to_string(memory).ok().as_deref().map(str::trim).filter(|s| !s.is_empty()).unwrap_or("BreezeDark"));
    }
    let holo = crate::style::position(&all) >= crate::style::HALF;
    if let Err(e) = crate::fetch::dress(pack, on("dressFetch"), holo) {
        eprintln!("den: fastfetch: {e}");
    }
    if on("dressDiscord") {
        for d in ["vesktop", "Vencord"].map(|d| crate::config_dir().join(d)).into_iter().filter(|d| d.is_dir()) {
            keep(d.join("themes/den.theme.css"), discord_css(c));
        }
    }
}

/// The colours for terminals: always dark if asked, their hues turned towards
/// the accent (`harmony` 0 to 1, by at most `most` degrees), and letters that
/// stand out more (`boost` 0 to 1).
fn for_terminals(c: &Colors, dark: bool, harmony: f32, most: f32, boost: f32) -> Colors {
    use crate::lch::{code, from_code};
    let mut c = c.clone();
    if dark && c.get("mode").is_some_and(|m| m == "light") {
        for (k, v) in c.iter_mut().filter(|(k, _)| k.contains("ground") || *k == "selection" || *k == "muted") {
            let (l, chroma, h) = from_code(v);
            *v = code(if k.contains("background") || k == "selection" { (0.14 + (1.0 - l) * 0.8, chroma, h) } else { (1.0 - l * 0.45, chroma, h) });
        }
        c.insert("mode".into(), "dark".into());
    }
    let to = from_code(&c["accent"]).2;
    let darker = from_code(&c["background"]).0 < 0.5;
    for (k, v) in &mut c {
        let name = k.trim_start_matches("bright_");
        if harmony > 0.0 && ["red", "yellow", "orange", "green", "cyan", "blue", "magenta"].contains(&name) {
            let (l, chroma, h) = from_code(v);
            let way = (to - h + 540.0).rem_euclid(360.0) - 180.0;
            *v = code((l, chroma, h + (way * harmony).clamp(-most, most)));
        }
        if boost > 0.0 && k.ends_with("foreground") {
            let (l, chroma, h) = from_code(v);
            *v = code((if darker { l + (1.0 - l) * boost } else { l * (1.0 - boost) }, chroma * (1.0 - boost * 0.5), h));
        }
    }
    c
}

/// Terminals, btop and those the user chose. A program that isn't there is
/// simply skipped. The shell follows its settings file, and Hyprland is told
/// by the settings.
pub fn dress_programs(pack: &Pack) {
    let Some(home) = std::env::var_os("HOME").map(PathBuf::from) else { return };
    let colors = complete(&pack.colors);
    let all = desktop::read(&desktop::file()).unwrap_or_default();
    let number = |k: &str| all.get(k).and_then(Value::as_f64).unwrap_or(0.0) as f32;
    let in_terminals = for_terminals(&colors, all.get("termDark") == Some(&Value::Bool(true)), number("termHarmony"), all.get("termHarmonyMost").and_then(Value::as_f64).unwrap_or(100.0) as f32, number("termBoost"));
    let templates = home.join(".local/share/furarchy/default/themed");
    let place = |f: &str| home.join(".local/state/furarchy/current/theme").join(f);
    for (template, target) in [
        ("kitty.conf.tpl", place("kitty.conf")), ("ghostty.conf.tpl", place("ghostty.conf")), ("alacritty.toml.tpl", place("alacritty.toml")), ("foot.ini.tpl", place("foot.ini")),
        ("helix.toml.tpl", place("helix.toml")), ("neovim.lua.tpl", place("neovim.lua")), ("obsidian.css.tpl", place("obsidian.css")), ("vscode-theme.json.tpl", place("vscode-theme.json")),
        ("btop.theme.tpl", crate::config_dir().join("btop/themes/furarchy.theme")),
    ] {
        let terminal = ["kitty", "ghostty", "alacritty", "foot"].iter().any(|t| template.starts_with(t));
        if terminal && all.get("dressTerminals") == Some(&Value::Bool(false)) {
            continue;
        }
        let Ok(text) = std::fs::read_to_string(templates.join(template)) else { continue };
        if target.parent().is_some_and(Path::is_dir)
            && let Err(e) = desktop::write(&target, fill(&text, if terminal { &in_terminals } else { &colors }).as_bytes())
        {
            eprintln!("den: {}: {e}", target.display());
        }
    }
    let quiet = |program: &str, args: &[&str]| {
        let _ = Command::new(program).args(args).stdout(Stdio::null()).stderr(Stdio::null()).status();
    };
    quiet("pkill", &["-USR1", "-x", "kitty"]); // both mean "read your settings again"
    quiet("pkill", &["-USR2", "-x", "btop"]);
    quiet("pkill", &["-USR2", "-x", "ghostty"]);
    dress_others(&home, pack, &colors);
    crate::kitty::dress(false);
}

fn mix(a: &str, b: &str, t: f64) -> String {
    let part = |s: &str, i: usize| u8::from_str_radix(s.get(i..i + 2).unwrap_or("00"), 16).unwrap_or(0) as f64;
    let c = |i| (part(a, i) * (1.0 - t) + part(b, i) * t).round() as u8;
    format!("#{:02X}{:02X}{:02X}", c(1), c(3), c(5))
}

/// Fill in what a pack leaves out, so nine colours are enough to make one.
pub fn complete(given: &Colors) -> Colors {
    let mut c: Colors = given.iter().filter(|(k, v)| *k == "mode" || theme::is_color(v)).map(|(k, v)| (k.clone(), v.clone())).collect();
    let base = [
        ("accent", "#00E0F0"), ("blue", "#60A8F0"), ("red", "#F06A98"), ("green", "#00D8A8"), ("background", "#081020"),
        ("darker_background", "#000010"), ("foreground", "#E8F4FC"), ("dark_foreground", "#7E9ABC"), ("muted", "#305070"),
        ("yellow", "#F0D488"), ("orange", "#F0A860"), ("magenta", "#9878E8"),
    ];
    for (k, v) in base {
        c.entry(k.into()).or_insert_with(|| v.into());
    }
    c.entry("mode".into()).or_insert_with(|| "dark".into());
    let derived = [
        ("cyan", "accent", "accent", 0.0), ("brown", "orange", "background", 0.4),
        ("selection", "background", "accent", 0.18), ("dark_background", "background", "darker_background", 0.5),
        ("lighter_background", "background", "muted", 0.3), ("light_foreground", "foreground", "dark_foreground", 0.35),
        ("bright_foreground", "foreground", "#FFFFFF", 0.5), ("bright_red", "red", "#FFFFFF", 0.25),
        ("bright_yellow", "yellow", "#FFFFFF", 0.35), ("bright_green", "green", "#FFFFFF", 0.25),
        ("bright_cyan", "accent", "#FFFFFF", 0.3), ("bright_blue", "blue", "#FFFFFF", 0.3),
        ("bright_magenta", "magenta", "#FFFFFF", 0.3),
    ];
    for (k, a, b, t) in derived {
        if !c.contains_key(k) {
            let (a, b) = (c[a].clone(), if b.starts_with('#') { b.to_owned() } else { c[b].clone() });
            c.insert(k.into(), mix(&a, &b, t));
        }
    }
    c
}

/// What the studio sends to save.
#[derive(Clone, PartialEq, Debug, Deserialize)]
pub struct Draft {
    /// Empty for a new pack.
    pub name: String,
    pub title: String,
    pub colors: Colors,
    pub effect: String,
    #[serde(default)]
    pub logo: String,
    #[serde(default)]
    pub wallpapers: Vec<String>,
    /// The cover is always placed first when saving.
    pub wallpaper: String,
    #[serde(default)]
    pub mark: Vec<f64>,
}

impl From<&Pack> for Draft {
    fn from(p: &Pack) -> Self {
        Self {
            name: p.name.clone(), title: p.title.clone(), colors: complete(&p.colors), effect: p.effect.clone(),
            wallpaper: p.wallpaper.clone(), wallpapers: p.wallpapers.clone(), logo: p.logo.clone(), mark: p.mark.clone(),
        }
    }
}

/// Neon Den becomes neon-den.
fn slug(title: &str) -> String {
    let s: String = title.to_lowercase().chars().map(|c| if c.is_alphanumeric() { c } else { '-' }).collect();
    s.split('-').filter(|p| !p.is_empty()).collect::<Vec<_>>().join("-").chars().take(40).collect()
}

/// Save a pack made in Den, and answer its name.
pub fn save(folders: &[PathBuf], draft: &Draft) -> Result<String, String> {
    let title = draft.title.trim();
    if title.is_empty() || slug(title).is_empty() {
        return Err("give the theme a name with letters or numbers".into());
    }
    if title.chars().count() > 80 || title.chars().any(char::is_control) {
        return Err("Use a title of up to 80 characters on one line".into());
    }
    if let Some((k, v)) = draft.colors.iter().find(|(k, v)| !k.chars().all(|c| c.is_ascii_alphanumeric() || c == '_') || (*k == "mode" && *v != "dark") || (*k != "mode" && !theme::is_color(v))) {
        return Err(format!("{k}: '{v}' is not a colour like #00E0F0"));
    }
    if !EFFECTS.contains(&draft.effect.as_str()) {
        return Err(format!("there is no effect '{}'", draft.effect));
    }
    let all = list_in(folders);
    let name = if draft.name.is_empty() {
        let base = slug(title);
        let taken = |n: &str| ["next", "list", "import", "export", "check", "template", "prompt"].contains(&n) || find(&all, n).is_some() || folders.iter().any(|d| d.join(n).exists());
        (1..).map(|i| if i == 1 { base.clone() } else { format!("{base}-{i}") }).find(|n| !taken(n)).expect("endless")
    } else if all.iter().any(|p| p.name == draft.name && p.mine) {
        draft.name.clone()
    } else {
        return Err("this theme was not made in Den: save a copy instead".into());
    };
    let dir = folders[0].join(&name);
    let fail = |e: std::io::Error| format!("{}: {e}", dir.display());
    let (logo, pictures) = crate::theme_file::copy_assets(&dir, draft)?;
    let cover = pictures.first().map_or("", String::as_str);
    let meta = json!({"title": title, "logo": logo, "wallpaper": cover, "wallpapers": pictures, "effect": draft.effect, "mark": draft.mark, "den": true});
    desktop::write(&dir.join("theme.json"), &serde_json::to_vec_pretty(&meta).expect("plain data")).map_err(fail)?;
    // Last: a pack without colours does not count, so half a pack never shows.
    let mut text = String::from("# Made in Den. Change it there or here; the desktop follows.\n");
    for (k, v) in complete(&draft.colors) {
        text += &format!("{k} = \"{v}\"\n");
    }
    desktop::write(&dir.join("colors.toml"), text.as_bytes()).map_err(fail)?;
    Ok(name)
}

/// The theme that belongs to a wallpaper. Always the same name for the same
/// colours, so that going back finds it again; old ones are cleared away.
pub fn save_auto(folders: &[PathBuf], title: &str, colors: &Colors) -> Result<String, String> {
    use std::hash::{DefaultHasher, Hash, Hasher};
    const KEPT: usize = 40;
    let mut h = DefaultHasher::new();
    colors.hash(&mut h);
    let name = format!("wall-{:016x}", h.finish());
    let dir = folders[0].join(&name);
    let fail = |e: std::io::Error| format!("{}: {e}", dir.display());
    let meta = json!({"title": title, "effect": "none", "auto": true});
    desktop::write(&dir.join("theme.json"), &serde_json::to_vec_pretty(&meta).expect("plain data")).map_err(fail)?;
    let text: String = complete(colors).iter().map(|(k, v)| format!("{k} = \"{v}\"\n")).collect();
    desktop::write(&dir.join("colors.toml"), text.as_bytes()).map_err(fail)?;
    let mut old: Vec<_> = std::fs::read_dir(&folders[0]).into_iter().flatten().flatten().filter(|e| e.file_name().to_string_lossy().starts_with("wall-")).filter_map(|e| Some((e.metadata().ok()?.modified().ok()?, e.path()))).collect();
    old.sort();
    for (_, path) in &old[..old.len().saturating_sub(KEPT)] {
        // Only the two files written here; anything else stays.
        let _ = std::fs::remove_file(path.join("theme.json")).and_then(|()| std::fs::remove_file(path.join("colors.toml"))).and_then(|()| std::fs::remove_dir(path));
    }
    Ok(name)
}

/// Moves a pack made in Den to the trash.
pub fn delete(folders: &[PathBuf], name: &str) -> Result<(), String> {
    let all = list_in(folders);
    if !all.iter().any(|p| p.name == name && p.mine) {
        return Err("only themes made in Den can be deleted here".into());
    }
    let done = Command::new("gio").arg("trash").arg(folders[0].join(name)).status();
    if done.is_ok_and(|s| s.success()) { Ok(()) } else { Err("could not move the theme to the trash".into()) }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn place(test: &str) -> Vec<PathBuf> {
        let d = std::env::temp_dir().join(format!("den-packs-{}-{test}", std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        let shipped = d.join("shipped/furarchy-ember");
        std::fs::create_dir_all(shipped.join("backgrounds")).unwrap();
        std::fs::write(shipped.join("colors.toml"), "accent = \"#FF8A3C\"\n").unwrap();
        std::fs::write(shipped.join("theme.json"), r#"{"title":"Ember","effect":"embers","wallpaper":"b.png","mark":[0.5,0.5,0.1]}"#).unwrap();
        for f in ["a.png", "b.png", "notes.txt"] {
            let path = shipped.join("backgrounds").join(f);
            if f.ends_with(".png") { image::RgbaImage::new(4, 4).save(path).unwrap(); }
            else { std::fs::write(path, f).unwrap(); }
        }
        vec![d.join("user"), d.join("shipped")]
    }

    fn draft(title: &str) -> Draft {
        Draft { name: String::new(), title: title.into(), colors: [("accent".into(), "#112233".into())].into(), effect: "grid".into(), logo: String::new(), wallpapers: vec![], wallpaper: String::new(), mark: vec![] }
    }

    #[test]
    fn finds_packs() {
        let at = place("find");
        let all = list_in(&at);
        assert_eq!(all.len(), 1);
        let p = find(&all, "ember").unwrap();
        assert_eq!((p.title.as_str(), p.effect.as_str(), p.wallpapers.len(), p.mine), ("Ember", "embers", 2, false));
        assert!(p.wallpaper.ends_with("b.png"));
        assert!(find(&all, "nope").is_none());
        assert_eq!(resolve(&at, "ember").as_ref(), Some(p));
        assert!(resolve(&at, "../shipped/furarchy-ember").is_none());
    }

    #[test]
    fn local_overrides_do_not_duplicate_or_hide_shipped_wallpapers() {
        let at = place("override");
        let local = at[0].join("furarchy-ember");
        let walls = local.join("backgrounds");
        std::fs::create_dir_all(walls.join("folder.jpg")).unwrap();
        std::fs::write(local.join("colors.toml"), "accent = ").unwrap();
        for file in ["b.png", ".preview.jpg", "extra.webp"] {
            std::fs::write(walls.join(file), file).unwrap();
        }
        let all = list_in(&at);
        let p = find(&all, "ember").unwrap();
        assert_eq!(p.colors["accent"], "#FF8A3C");
        assert_eq!(p.wallpapers.len(), 3);
        assert_eq!(p.wallpapers[0], walls.join("b.png").to_string_lossy());
        assert_eq!(p.wallpaper, p.wallpapers[0]);
        assert!(p.colors.contains_key("selection"));
    }

    #[test]
    fn declared_gallery_keeps_order_and_local_overrides_without_inheriting_strays() {
        let at = place("gallery");
        let shipped = at[1].join("furarchy-ember");
        let local = at[0].join("furarchy-ember");
        let walls = local.join("backgrounds");
        std::fs::create_dir_all(&walls).unwrap();
        for file in ["a.png", "unrelated.png"] {
            std::fs::write(walls.join(file), file).unwrap();
        }
        std::fs::write(shipped.join("theme.json"), r#"{"wallpaper":"b.png","wallpapers":["a.png","b.png","missing.png","../other.png"]}"#).unwrap();
        std::fs::write(local.join("theme.json"), r#"{"den":true,"auto":true}"#).unwrap();
        let p = resolve(&at, "ember").unwrap();
        assert_eq!(p.wallpapers, [shipped.join("backgrounds/b.png").display().to_string(), walls.join("a.png").display().to_string()]);
        assert!(!p.mine && !p.auto);
    }

    #[test]
    fn fresh_checkout_has_distinct_collections_and_legacy_aliases() {
        let all = list_in(&[Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../themes")]);
        assert_eq!((short_name(&all[0].name), short_name(&all[1].name)), ("mirai", "furarchy"));
        assert_eq!(find(&all, "vortex"), find(&all, "furarchy"));
        assert_eq!(find(&all, "furarchy-vortex"), find(&all, "furarchy"));
        assert_eq!(all.len(), 8);
        let mut logos = std::collections::HashSet::new();
        let mut images = std::collections::HashSet::new();
        for p in &all {
            assert!(logos.insert(std::fs::read(&p.logo).unwrap()), "reused logo in {}", p.name);
            assert_eq!(p.wallpapers.len(), 3, "{}", p.name);
            for path in &p.wallpapers {
                assert!(images.insert(std::fs::read(path).unwrap()), "reused wallpaper in {}", p.name);
            }
        }
        for p in all {
            assert!(!p.wallpaper.is_empty(), "{}", p.name);
            assert_eq!(p.wallpapers.first(), Some(&p.wallpaper));
            let dir = p.colors_file.parent().unwrap();
            let meta: Value = serde_json::from_slice(&std::fs::read(dir.join("theme.json")).unwrap()).unwrap();
            assert!(Path::new(&p.wallpaper).ends_with(meta["wallpaper"].as_str().unwrap()));
            assert_eq!(theme::read_colors(&p.colors_file).unwrap(), p.colors, "{}", p.name);
            let embedded = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../fyzen-explorer/assets/themes").join(&p.name);
            assert_eq!(std::fs::read(p.colors_file).unwrap(), std::fs::read(embedded.join("colors.toml")).unwrap(), "{}", p.name);
        }
    }

    #[test]
    fn makes_changes_and_protects_packs() {
        let at = place("save");
        let mut d = draft("Neon Den!");
        d.wallpaper = at[1].join("furarchy-ember/backgrounds/a.png").display().to_string();
        assert_eq!(save(&at, &d).unwrap(), "neon-den");
        assert_eq!(save(&at, &d).unwrap(), "neon-den-2", "never replaces another");
        let all = list_in(&at);
        let p = find(&all, "neon-den").unwrap();
        assert!(p.mine && p.wallpaper.ends_with("user/neon-den/backgrounds/a.png"));
        assert_eq!(p.colors["accent"], "#112233");
        assert!(p.colors.len() > 20, "the rest is filled in");

        d.name = "neon-den".into();
        d.wallpaper = p.wallpaper.clone();
        d.title = "Renamed".into();
        assert_eq!(save(&at, &d).unwrap(), "neon-den");
        assert_eq!(find(&list_in(&at), "neon-den").unwrap().title, "Renamed");

        d.name = "furarchy-ember".into();
        assert!(save(&at, &d).unwrap_err().contains("copy"));
        assert!(delete(&at, "furarchy-ember").is_err());
        for bad in ["", "  ", "!!!"] {
            assert!(save(&at, &draft(bad)).is_err(), "{bad:?}");
        }
        assert_eq!(slug("../../etc"), "etc");
        let mut c = draft("x");
        c.colors.insert("red".into(), "\"\nevil = 1".into());
        assert!(save(&at, &c).is_err());
    }

    #[test]
    fn fills_templates_and_missing_colours() {
        let c = complete(&[("accent".to_string(), "#FFFFFF".to_string()), ("junk".into(), "x".into())].into());
        assert!(!c.contains_key("junk"));
        assert_eq!(fill("a {{ accent }} b {{nope}} {{ open", &c), format!("a #FFFFFF b {} {{{{ open", c["foreground"]));
        assert_eq!(mix("#000000", "#FFFFFF", 0.5), "#808080");
    }

    #[test]
    fn templates_have_names_of_their_own() {
        let c = complete(&Colors::new());
        // Marked text was white on white, as were all colours of foot.
        assert_eq!(fill("{{ selection_foreground }} {{ selection_background }}", &c), format!("{} {}", c["foreground"], c["selection"]));
        assert_ne!(c["foreground"], c["selection"]);
        assert_eq!(fill("{{ purple_strip }} {{ selection_background_strip }}", &c), format!("{} {}", &c["magenta"][1..], &c["selection"][1..]));
        assert_eq!(fill("{{ theme_type }}", &c), "dark");
        assert_eq!(fill("{{ selection_background }}60", &c), format!("{}60", c["accent"]));
    }
}
