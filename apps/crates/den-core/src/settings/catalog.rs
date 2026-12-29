//! Every setting worth a place of its own: what it is called, what it does,
//! and what it may be. The window draws its pages from this, and search and
//! agents read it too. Adding a line here is all a new setting needs.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Kind {
    Switch,
    Number {
        min: f64,
        max: f64,
        step: f64,
        #[serde(default)]
        unit: String,
    },
    /// Value and name.
    Choice { of: Vec<(Value, String)> },
    /// `#rrggbb` or `#rrggbbaa`.
    Color,
    Text {
        #[serde(default)]
        hint: String,
    },
    /// Towns for the weather: "Dallas, Texas (TX); Oslo, Norway".
    Places,
    /// What stands in a bar, in order, with "|" between start, middle and end:
    /// "clock | workspaces, space | tray". "space2" is a second space.
    Parts { of: Vec<(String, String)> },
    /// A curve like that of a fan: `[[40, 100], [70, 50]]`, per cent of load
    /// and per cent of smoothness.
    Curve,
}

impl Kind {
    /// The value to store, or what is wrong with it.
    pub fn check(&self, v: &Value) -> Result<Value, String> {
        match (self, v) {
            (Self::Switch, Value::Bool(_)) | (Self::Text { .. }, Value::String(_)) => Ok(v.clone()),
            (Self::Number { min, max, step, .. }, Value::Number(n)) => {
                let n = n.as_f64().unwrap_or(*min);
                if n < *min - 1e-9 || n > *max + 1e-9 {
                    return Err(format!("must be from {min} to {max}"));
                }
                // Whole steps give whole numbers: some places accept nothing else.
                let n = (n / step).round() * step;
                Ok(if step.fract() == 0.0 { json!(n.round() as i64) } else { json!((n * 1e4).round() / 1e4) })
            }
            (Self::Choice { of }, v) if of.iter().any(|(o, _)| o == v) => Ok(v.clone()),
            (Self::Choice { of }, _) => Err(format!("must be one of: {}", of.iter().map(|(o, _)| o.to_string()).collect::<Vec<_>>().join(", "))),
            (Self::Color, Value::String(s)) if crate::theme::is_color(s) => Ok(s.to_uppercase().into()),
            (Self::Places, Value::Array(_)) => Ok(v.clone()),
            (Self::Places, Value::String(s)) => {
                let one = |p: &str| {
                    let (place, note) = p.trim().strip_suffix(')').and_then(|p| p.split_once('(')).unwrap_or((p, ""));
                    let place = place.trim();
                    json!({ "name": place.split(',').next().unwrap_or_default().trim(), "query": place, "note": note.trim() })
                };
                Ok(s.split(';').filter(|p| !p.trim().is_empty()).map(one).collect())
            }
            (Self::Parts { of }, v) => {
                let all: Vec<String> = match v {
                    Value::String(s) => s.replace('|', ",|,").split(',').map(|p| p.trim().to_lowercase()).filter(|p| !p.is_empty()).collect(),
                    Value::Array(a) => a.iter().map(|p| p.as_str().map(str::to_owned).ok_or("must be names")).collect::<Result<_, _>>()?,
                    _ => return Err("must be names with , between them and | between start, middle and end".into()),
                };
                if all.iter().filter(|p| *p == "|").count() != 2 {
                    return Err("needs two | : start | middle | end".into());
                }
                for (i, p) in all.iter().enumerate().filter(|(_, p)| *p != "|") {
                    let many = p.trim_end_matches(|c: char| c.is_ascii_digit());
                    if !of.iter().any(|(n, _)| n == p || (n == many && ["space", "line"].contains(&many))) {
                        return Err(format!("there is no part '{p}'; there are: {}", of.iter().map(|o| o.0.as_str()).collect::<Vec<_>>().join(", ")));
                    }
                    if all[..i].contains(p) {
                        return Err(format!("'{p}' is there twice"));
                    }
                }
                Ok(json!(all))
            }
            (Self::Places, _) => Err("must be places with ; between them".into()),
            (Self::Switch, _) => Err("must be true or false".into()),
            (Self::Number { .. }, _) => Err("must be a number".into()),
            (Self::Curve, v) => crate::tuner::from_json(v).map(|c| crate::tuner::to_json(&c)),
            (Self::Color, _) => Err("must be a colour like \"#00E0F0\"".into()),
            (Self::Text { .. }, _) => Err("must be text".into()),
        }
    }
}

/// The places as one line, the way they are typed.
pub fn places(v: &Value) -> String {
    let one = |p: &Value| {
        let note = p["note"].as_str().filter(|n| !n.is_empty()).map_or(String::new(), |n| format!(" ({n})"));
        format!("{}{note}", p["query"].as_str().unwrap_or_default())
    };
    v.as_array().into_iter().flatten().map(one).collect::<Vec<_>>().join("; ")
}

/// The parts of a bar as one line, the way they are typed.
pub fn parts(v: &Value) -> String {
    let all: Vec<&str> = v.as_array().into_iter().flatten().filter_map(Value::as_str).collect();
    all.split(|p| *p == "|").map(|z| z.join(", ")).collect::<Vec<_>>().join(" | ")
}

#[derive(Clone, PartialEq, Debug, Serialize)]
pub struct Setting {
    /// Where it lives and what it is called there: `hypr:general:border_size`,
    /// `shell:bar.bottom` or `desktop:clock24`.
    pub id: String,
    pub page: &'static str,
    pub section: &'static str,
    pub title: String,
    pub help: String,
    #[serde(flatten)]
    pub kind: Kind,
    /// Shown under "More".
    pub deep: bool,
    /// Other words people search for.
    #[serde(skip)]
    pub words: &'static str,
}

pub const PAGES: [(&str, &str); 22] = [
    ("performance", "Performance"),
    ("hologram", "Hologram"),
    ("wallpapers", "Wallpapers"), ("themes", "Themes"), ("lock", "Login and lock"), ("backups", "Backups"),
    ("windows", "Windows"), ("animations", "Animations"), ("bar", "Bar"), ("dock", "Dock"), ("island", "Island"), ("launcher", "Launcher"), ("sidebars", "Sidebars"), ("widgets", "Desktop"),
    ("alerts", "Alerts"), ("input", "Input"), ("gaming", "Gaming"), ("lights", "Lights"), ("sounds", "Sounds"),
    ("shots", "Screenshots"), ("general", "General"), ("fyzen", "Fyzen Explorer"),
];

struct List {
    out: Vec<Setting>,
    page: &'static str,
    section: &'static str,
}

impl List {
    fn at(&mut self, page: &'static str, section: &'static str) {
        (self.page, self.section) = (page, section);
    }

    fn add(&mut self, id: &str, title: &str, help: &str, kind: Kind) -> &mut Setting {
        self.out.push(Setting { id: id.into(), page: self.page, section: self.section, title: title.into(), help: help.into(), kind, deep: false, words: "" });
        self.out.last_mut().expect("just added")
    }

    fn switch(&mut self, id: &str, title: &str, help: &str) -> &mut Setting {
        self.add(id, title, help, Kind::Switch)
    }

    fn num(&mut self, id: &str, title: &str, help: &str, (min, max, step): (f64, f64, f64), unit: &str) -> &mut Setting {
        self.add(id, title, help, Kind::Number { min, max, step, unit: unit.into() })
    }

    fn choice(&mut self, id: &str, title: &str, help: &str, of: &[(Value, &str)]) -> &mut Setting {
        self.add(id, title, help, Kind::Choice { of: of.iter().map(|(v, n)| (v.clone(), (*n).into())).collect() })
    }

    fn color(&mut self, id: &str, title: &str, help: &str) -> &mut Setting {
        self.add(id, title, help, Kind::Color)
    }

    fn text(&mut self, id: &str, title: &str, help: &str, hint: &str) -> &mut Setting {
        self.add(id, title, help, Kind::Text { hint: hint.into() })
    }
}

impl Setting {
    fn deep(&mut self) -> &mut Self {
        self.deep = true;
        self
    }

    fn words(&mut self, words: &'static str) -> &mut Self {
        self.words = words;
        self
    }
}

const PART: (f64, f64, f64) = (0.0, 1.0, 0.01);

pub fn catalog() -> Vec<Setting> {
    let mut l = List { out: vec![], page: "", section: "" };
    windows(&mut l);
    effects(&mut l);
    shell(&mut l);
    performance(&mut l);
    input(&mut l);
    fyzen(&mut l);
    l.out
}

fn fyzen(l: &mut List) {
    l.at("fyzen", "Appearance");
    l.choice("desktop:fyzenTheme", "Theme", "Follow the desktop or choose a palette just for Fyzen", &[
        (json!("desktop"), "Desktop"), (json!("mirai"), "Mirai"), (json!("furarchy-vortex"), "Furarchy"),
        (json!("furarchy-aurora"), "Aurora"), (json!("furarchy-ember"), "Ember"), (json!("furarchy-midnight"), "Midnight"),
        (json!("furarchy-navy"), "Navy"), (json!("furarchy-synth"), "Synth"), (json!("furarchy-twilight"), "Twilight"),
    ]).words("explorer file manager colours colors mirai furarchy vortex aurora ember midnight navy synth twilight");
    l.choice("desktop:fyzenMotion", "Animations", "How much motion to show while browsing", &[
        (json!("full"), "Full"), (json!("subtle"), "Subtle"), (json!("off"), "Off"),
    ]).words("explorer file manager reduce motion effects");
    l.num("desktop:fyzenSpeed", "Animation speed", "1× is the usual speed", (0.5, 2.0, 0.05), "x").words("explorer file manager motion");
    l.num("desktop:fyzenTerminalFont", "Terminal font size", "Text in the built-in terminal", (9.0, 22.0, 1.0), "px").words("explorer file manager console shell");

    l.at("fyzen", "Files and folders");
    l.choice("desktop:fyzenView", "Starting view", "How to display files when you open Fyzen", &[
        (json!("last"), "Last used"), (json!("stacks"), "Stacks"), (json!("list"), "List"), (json!("grid"), "Grid"),
        (json!("racks"), "Racks"),
    ]).words("explorer file manager default layout stacks grid list racks servers skyline icons");
    l.switch("desktop:fyzenPlaces", "Places sidebar", "Show favourite folders and drives").words("explorer file manager bookmarks devices panel");
    l.switch("desktop:fyzenDetails", "Details panel", "Show information about the selection").words("explorer file manager preview properties sidebar");
    l.num("desktop:fyzenScrollSpeed", "Scroll speed", "Mouse wheel and touchpad distance", (0.5, 3.0, 0.25), "x").words("explorer file manager scrolling wheel speed");
    l.at("fyzen", "Icons and previews");
    for (key, label) in [("desktop:fyzenFileStyle", "File icons"), ("desktop:fyzenFolderStyle", "Folder icons")] {
        l.choice(key, label, "Choose your icon theme in Fyzen settings", &[
            (json!("holo"), "Hologram"), (json!("native"), "Original colors"),
        ]).words("explorer file manager theme papirus native icons");
    }
    l.choice("desktop:fyzenThumbnails", "Thumbnails", "How images, videos and PDFs appear in Fyzen", &[
        (json!("color"), "Original"), (json!("holo"), "Hologram"), (json!("icons"), "Icons only"),
    ]).words("explorer file manager previews icons");
}

fn windows(l: &mut List) {
    l.at("windows", "Shape");
    l.num("hypr:decoration:rounding", "Corner radius", "How round window corners are", (0.0, 40.0, 1.0), "px").words("rounded corners radius");
    l.num("hypr:general:border_size", "Border", "Thickness of the line around windows", (0.0, 10.0, 1.0), "px").words("outline frame thickness");
    l.num("hypr:general:gaps_in", "Gap between windows", "Space between neighbours", (0.0, 60.0, 1.0), "px").words("spacing margin gaps");
    l.num("hypr:general:gaps_out", "Gap at the edges", "Space between windows and the screen's edge", (0.0, 100.0, 1.0), "px").words("spacing margin gaps outer");
    l.color("hypr:general:col.active_border", "Active border", "Colour around the focused window. Reset it to follow the theme.").words("colour color outline");
    l.color("hypr:general:col.inactive_border", "Other borders", "Colour around the other windows. Reset it to follow the theme.").words("colour color outline");
    l.num("hypr:decoration:rounding_power", "Corner softness", "2 is a plain circle; higher is squarer, like a squircle", (1.0, 10.0, 0.5), "").deep().words("squircle superellipse");
    l.switch("hypr:decoration:border_part_of_window", "Border belongs to the window", "Off: the border is drawn outside").deep();

    l.at("windows", "Glass and blur");
    l.switch("hypr:decoration:blur:enabled", "Blur behind windows", "Frosted glass behind see-through windows. Costs some graphics power.").words("glass frosted transparency");
    l.choice("hypr:decoration:blur:variant", "Kind of glass", "", &[
        (json!("kawase"), "Classic"), (json!("frost"), "Frost"), (json!("glass"), "Glass"), (json!("acrylic"), "Acrylic"), (json!("prism"), "Prism"), (json!("haze"), "Haze"),
        (json!("water"), "Water"), (json!("ripple"), "Ripple"), (json!("drops"), "Drops"), (json!("aurora"), "Aurora"), (json!("heat_shimmer"), "Heat shimmer"), (json!("fluid_jar"), "Fluid jar"),
    ]).words("liquid glass water aurora rain effect variant");
    l.num("hypr:decoration:blur:size", "Blur strength", "", (1.0, 20.0, 1.0), "");
    l.num("hypr:decoration:blur:passes", "Smoothness", "More passes look smoother and cost more", (1.0, 6.0, 1.0), "passes");
    l.num("hypr:decoration:active_opacity", "Focused window", "1 is solid", (0.2, 1.0, 0.01), "").words("opacity transparency see-through");
    l.num("hypr:decoration:inactive_opacity", "Other windows", "1 is solid", (0.2, 1.0, 0.01), "").words("opacity transparency see-through");
    l.num("hypr:decoration:blur:vibrancy", "Vibrancy", "Stronger colours in the blur", PART, "").deep().words("saturation");
    l.num("hypr:decoration:blur:noise", "Grain", "", (0.0, 0.2, 0.002), "").deep().words("noise");
    l.num("hypr:decoration:blur:contrast", "Contrast", "", (0.0, 2.0, 0.01), "").deep();
    l.num("hypr:decoration:blur:brightness", "Brightness", "", (0.0, 2.0, 0.01), "").deep();
    l.switch("hypr:decoration:blur:xray", "See through to the wallpaper", "Floating windows show the wallpaper, not what is behind them. Cheaper.").deep().words("xray");
    l.switch("hypr:decoration:blur:popups", "Blur menus and pop-ups", "").deep();
    l.num("hypr:decoration:fullscreen_opacity", "Fullscreen window", "1 is solid", (0.2, 1.0, 0.01), "").deep().words("opacity transparency");

    l.at("windows", "Shadow and glow");
    l.switch("hypr:decoration:shadow:enabled", "Shadows", "").words("drop shadow depth");
    l.num("hypr:decoration:shadow:range", "Shadow size", "", (0.0, 80.0, 1.0), "px");
    l.color("hypr:decoration:shadow:color", "Shadow colour", "").words("color");
    l.switch("hypr:decoration:glow:enabled", "Glow around the focused window", "").words("neon light halo");
    l.num("hypr:decoration:glow:range", "Glow size", "", (0.0, 80.0, 1.0), "px");
    l.color("hypr:decoration:glow:color", "Glow colour", "Reset it to follow the theme").words("color neon");
    l.num("hypr:decoration:shadow:render_power", "Shadow falloff", "", (1.0, 4.0, 1.0), "").deep();
    l.switch("hypr:decoration:shadow:sharp", "Hard shadow edges", "").deep();
    l.num("hypr:decoration:glow:render_power", "Glow falloff", "", (1.0, 4.0, 1.0), "").deep();

    l.at("windows", "Focus");
    l.switch("hypr:decoration:dim_inactive", "Dim other windows", "Puts the focused window in the light");
    l.num("hypr:decoration:dim_strength", "How dark", "", PART, "").words("dim");
    l.choice("hypr:input:follow_mouse", "Focus follows the mouse", "", &[(json!(1), "Always"), (json!(2), "Only to scroll"), (json!(0), "Click to focus")]).words("hover sloppy");
    l.switch("hypr:misc:focus_on_activate", "Let apps take the focus", "When a program asks for attention").deep();
    l.choice("hypr:input:focus_on_close", "After closing a window", "", &[(json!(0), "Next window"), (json!(1), "Under the mouse"), (json!(2), "Last used")]).deep();

    l.at("windows", "Tiling");
    l.choice("hypr:general:layout", "Layout", "How windows share the screen", &[(json!("dwindle"), "Spiral"), (json!("master"), "Main and stack"), (json!("scrolling"), "Scrolling"), (json!("monocle"), "One at a time")]).words("dwindle master scrolling tiling");
    l.switch("hypr:general:resize_on_border", "Resize by dragging edges", "");
    l.switch("hypr:general:snap:enabled", "Snap floating windows", "To each other and to the edges");
    l.choice("hypr:dwindle:force_split", "New windows open", "In the spiral layout", &[(json!(0), "By the mouse"), (json!(1), "Left or top"), (json!(2), "Right or bottom")]).deep();
    l.switch("hypr:dwindle:preserve_split", "Keep the split direction", "Needed for the split shortcut").deep();
    l.num("hypr:master:mfact", "Main window's share", "In the main and stack layout", (0.1, 0.9, 0.01), "").deep();
    l.num("hypr:scrolling:column_width", "Column width", "In the scrolling layout", (0.1, 1.0, 0.01), "").deep();
    l.num("hypr:general:snap:window_gap", "Snap distance", "", (0.0, 60.0, 1.0), "px").deep();
    l.switch("hypr:misc:enable_swallow", "Hide the terminal that started an app", "It returns when the app closes").deep().words("swallow");
    l.choice("hypr:misc:vrr", "Adaptive sync", "", &[(json!(0), "Off"), (json!(1), "On"), (json!(2), "Fullscreen"), (json!(3), "Fullscreen games")]).deep().words("vrr freesync gsync");
    l.switch("hypr:general:allow_tearing", "Allow tearing in games", "Less delay; also needs an app rule").deep();
}

fn effects(l: &mut List) {
    l.at("animations", "Everywhere");
    l.switch("hypr:animations:enabled", "Animations", "Off: everything happens at once").words("motion movement");
    l.at("animations", "Effects");
    l.switch("hypr:decoration:wobble:enabled", "Wobbly windows", "They bend like jelly when you move them").words("jelly compiz wobble");
    l.num("hypr:decoration:wobble:intensity", "How wobbly", "", (0.0, 2.0, 0.05), "").words("wobble");
    l.switch("hypr:decoration:motion_blur:enabled", "Motion blur", "Moving windows smear, as in a film. Costs graphics power.").words("smear trail");
    l.num("hypr:decoration:motion_blur:samples", "Blur quality", "", (2.0, 24.0, 1.0), "steps").deep();
    l.num("hypr:decoration:wobble:stiffness", "Jelly stiffness", "", (20.0, 600.0, 5.0), "").deep().words("wobble");
    l.num("hypr:decoration:wobble:damping", "Jelly damping", "Lower wobbles longer", (1.0, 60.0, 1.0), "").deep().words("wobble");
    l.switch("hypr:misc:animate_manual_resizes", "Smooth resizing", "Animate while you drag an edge").deep();
    l.switch("hypr:misc:animate_mouse_windowdragging", "Smooth dragging", "Windows glide after the mouse").deep();
    l.at("animations", "Vortex");
    let effects = [
        (7, "Hologram"), (8, "Particles"), (9, "Scan and decode"), (10, "Iris"), (11, "Fold"), (12, "Circuit"), (13, "Veil"),
        (0, "Vortex"), (1, "Burn"), (2, "Dust"), (3, "Glitch"), (4, "Old TV"), (5, "Tiles"), (6, "Surprise me"),
    ].map(|(i, n)| (json!(i), n));
    let keywords = "effect vortex hologram particles scan decode iris fold circuit veil burn fire dust dissolve glitch tv tiles surprise";
    l.choice("hypr:plugin:vortex:open_style", "Windows open with", "Iris expands from the centre. Fold opens like an accordion.", &effects).words(keywords);
    l.choice("hypr:plugin:vortex:close_style", "Windows close with", "Circuit follows glowing traces. Veil fades diagonally.", &effects).words(keywords);
    l.num("hypr:plugin:vortex:open_ms", "Opening takes", "", (100.0, 2000.0, 10.0), "ms").words("vortex");
    l.num("hypr:plugin:vortex:close_ms", "Closing takes", "", (100.0, 2000.0, 10.0), "ms").words("vortex");
    l.num("hypr:plugin:vortex:twist", "Twist", "Only for the vortex", (0.0, 12.0, 0.1), "").words("vortex swirl");
    l.num("hypr:plugin:vortex:glow", "Glow", "", (0.0, 3.0, 0.05), "").words("vortex");
    l.num("hypr:plugin:vortex:budget_us", "GPU time per draw", "Drop fine detail above this time. Set to zero to always use lighter effects.", (0.0, 100000.0, 1.0), "µs").deep().words("vortex performance budget");
}

fn shell(l: &mut List) {
    l.at("shots", "Choosing an area");
    l.switch("shell:regionSelector.targetRegions.windows", "Suggest windows", "").words("region select screenshot snip");
    l.switch("shell:regionSelector.targetRegions.content", "Suggest pictures and texts", "").words("region select screenshot snip");
    l.switch("shell:regionSelector.targetRegions.layers", "Suggest panels", "").deep();
    l.switch("shell:regionSelector.rect.showAimLines", "Lines through the mouse", "").words("aim region");
    l.switch("shell:search.imageSearch.useCircleSelection", "Draw around it to search", "Instead of a box").words("lens circle to search");
    l.num("shell:regionSelector.circle.strokeWidth", "Width of that line", "", (1.0, 20.0, 1.0), "px").deep();
    l.num("shell:regionSelector.circle.padding", "Room around it", "", (0.0, 100.0, 5.0), "px").deep();
    l.at("shots", "Where they go");
    l.text("shell:screenSnip.savePath", "Cut-outs", "Empty: only the clipboard", "~/Pictures/Screenshots").words("folder save snip");
    l.text("shell:screenRecord.savePath", "Recordings", "", "~/Videos").words("folder save video");
    l.at("general", "Language");
    let of = ["auto=The system's", "en_US=English", "de_DE=Deutsch", "es_MX=Español", "fr_FR=Français", "it_IT=Italiano", "pt_BR=Português", "id_ID=Indonesia", "tr_TR=Türkçe", "vi_VN=Tiếng Việt", "uk_UA=Українська", "ru_RU=Русский", "he_HE=עברית", "ja_JP=日本語", "zh_CN=简体中文"];
    let of = of.iter().filter_map(|l| l.split_once('=')).map(|(v, n)| (json!(v), n)).collect::<Vec<_>>();
    l.choice("shell:language.ui", "Language", "Of the sidebars, menus and notices", &of).words("translation");
    l.at("general", "Updates");
    l.switch("shell:updates.enableCheck", "Look for updates", "").words("pacman");
    l.num("shell:updates.checkInterval", "Every", "", (30.0, 1440.0, 30.0), "min").words("updates");
    l.at("general", "Which song is this");
    l.num("shell:musicRecognition.timeout", "Listen for at most", "", (10.0, 100.0, 1.0), "s").words("shazam music recognition");
    l.num("shell:musicRecognition.interval", "Try every", "", (2.0, 10.0, 1.0), "s").words("shazam music recognition");
    l.at("general", "Network");
    l.text("shell:networking.userAgent", "Calls itself", "What sites see when the shell loads pictures", "Mozilla/5.0").deep().words("user agent");
    l.at("bar", "Place");
    l.switch("shell:bar.bottom", "At the bottom", "");
    l.switch("shell:bar.vertical", "Vertical", "On the left side; on the right together with \"At the bottom\"").words("side");
    l.choice("shell:bar.cornerStyle", "Shape", "", &[(json!(0), "Hug the corners"), (json!(1), "Floating"), (json!(2), "Plain")]).words("float rounded island");
    l.switch("shell:bar.showBackground", "Background", "Off: only the groups float over the wallpaper").words("transparent");
    l.switch("shell:bar.borderless", "Without groups", "One line instead of pills");
    l.switch("shell:bar.autoHide.enable", "Hide until needed", "It comes when the mouse touches the edge").words("autohide auto-hide");
    l.switch("shell:bar.autoHide.onlyWindows", "Hide only from windows", "With \"Hide until needed\": it stays while no window would be under it").words("dodge windows");
    l.switch("shell:bar.reserve", "Windows keep clear of it", "Off: it lies over them").words("exclusive zone below cover");
    l.num("shell:bar.length", "Length", "Of the edge it is at", (40.0, 100.0, 1.0), "%").words("width panel fit");
    l.choice("shell:bar.align", "Where, when it is shorter", "", &[(json!("start"), "Start"), (json!("center"), "Middle"), (json!("end"), "End")]).words("alignment left right");
    l.num("shell:bar.opacity", "Background strength", "", (0.0, 100.0, 5.0), "%").words("opacity transparent translucent");
    l.num("shell:bar.thickness", "Thickness", "", (32.0, 72.0, 2.0), "px").words("height size panel");
    l.switch("shell:bar.swapSides", "Swap the sidebars", "Each with its button, to the other end").words("left right switch");
    let of = [("codex", "Codex"), ("claude", "Claude"), ("zcode", "ZCode"), ("title", "Name of the window"), ("buttons", "Buttons"), ("resources", "Processor and memory"), ("media", "The song"), ("workspaces", "Workspaces"), ("clock", "Clock"), ("battery", "Battery"), ("weather", "Weather"), ("addons", "Add-ons"), ("tray", "Tray icons"), ("space", "Takes the room that is left"), ("line", "A line")];
    l.add("shell:bar.layout", "Order", "Start | middle | end. Or right-click the bar and drag. Switches below say what is shown", Kind::Parts { of: of.map(|(a, b)| (a.into(), b.into())).into() }).words("arrange customise customize panel widgets position move edit bar");
    l.switch("shell:bar.autoHide.pushWindows", "Push windows away when shown", "").deep();

    l.at("bar", "Workspaces");
    l.num("shell:bar.workspaces.shown", "How many", "", (1.0, 20.0, 1.0), "");
    l.switch("shell:bar.workspaces.showAppIcons", "App icons", "");
    l.switch("shell:bar.workspaces.monochromeIcons", "In one colour", "");
    l.switch("shell:bar.workspaces.alwaysShowNumbers", "Always show numbers", "");
    let han = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"];
    let roman = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX"];
    l.num("shell:bar.workspaces.showNumberDelay", "Numbers while Super is held, after", "0 is never", (0.0, 1000.0, 50.0), "ms").words("super delay workspace");
    l.choice("shell:bar.workspaces.numberMap", "Numbers", "", &[(json!([]), "1 2 3"), (json!(roman), "I II III"), (json!(han), "一 二 三")]).words("roman han numerals");

    l.at("bar", "What it shows");
    l.switch("shell:bar.verbose", "Full details", "Date, media title and buttons");
    l.num("shell:bar.gap", "Room between the groups", "", (0.0, 60.0, 2.0), "px").words("spacing breathing gap");
    l.switch("shell:bar.showWorkspaces", "Workspaces", "");
    l.switch("shell:bar.showClock", "Clock", "").words("time date");
    l.switch("shell:bar.showButtons", "Buttons", "Which ones, further down");
    l.switch("shell:bar.showAddons", "Add-ons", "");
    l.switch("shell:bar.showTitle", "Name of the window", "");
    l.switch("shell:bar.showResources", "Processor and memory", "").words("resources");
    l.switch("shell:bar.showMedia", "The song", "Only while the island does not show it").words("media music");
    l.switch("shell:bar.showBattery", "Battery", "");
    l.switch("shell:bar.showTray", "Tray icons", "").words("system tray");
    l.switch("shell:bar.weather.enable", "Weather", "");
    l.switch("shell:bar.utilButtons.showScreenSnip", "Screenshot button", "");
    l.switch("shell:bar.utilButtons.showColorPicker", "Colour picker button", "").words("color");
    l.switch("shell:bar.utilButtons.showMicToggle", "Microphone button", "");
    l.switch("shell:bar.utilButtons.showScreenRecord", "Recording button", "");
    l.switch("shell:bar.utilButtons.showPerformanceProfileToggle", "Power mode button", "").deep();
    l.switch("shell:bar.utilButtons.showKeyboardToggle", "On-screen keyboard button", "").deep();
    l.switch("shell:bar.resources.alwaysShowCpu", "Always show the processor", "").deep();
    l.switch("shell:bar.resources.alwaysShowSwap", "Always show swap", "").deep();
    l.switch("shell:bar.indicators.notifications.showUnreadCount", "Count unread notifications", "").deep();
    l.switch("shell:bar.utilButtons.showDarkModeToggle", "Dark and light button", "").deep();
    l.switch("shell:tray.invertPinnedItems", "Tray icons out in the open", "Off: those you did not pin are folded away").deep().words("system tray pin");
    l.num("shell:resources.updateInterval", "Look at the load every", "", (1000.0, 10000.0, 500.0), "ms").deep().words("cpu memory interval");
    l.switch("shell:tray.monochromeIcons", "Tray icons in one colour", "").deep();
    l.switch("shell:bar.tooltips.clickToShow", "Open details by clicking", "Instead of hovering").words("popup hover tooltip");

    for (name, key) in [("Codex", "codex"), ("Claude", "claude"), ("ZCode", "zcode")] {
        l.at("bar", name);
        l.switch(&format!("shell:bar.show{name}"), &format!("{name} allowance"), &format!("Hover for resets or click to open {name} usage")).words("usage tokens meter gauge");
        l.choice(&format!("shell:bar.{key}Meter"), &format!("{name} display"), "The vertical bar keeps a compact gauge", &[
            (json!("gauge"), "Gauge"), (json!("segments"), "Segments"), (json!("percent"), "Percent"),
            (json!("model"), "Model"), (json!("cards"), "Readings"),
        ]).words("AI usage tokens meter ring");
        l.num(&format!("shell:bar.{key}Seconds"), "Change reading every", "Pauses under the pointer", (2.0, 60.0, 1.0), "s").deep();
        l.num(&format!("shell:bar.{key}Budget"), "Daily token goal", "In millions. Zero tracks the account allowance. This only changes the gauge.", (0.0, 1000.0, 0.5), "M").words("budget local usage").deep();
    }

    l.at("bar", "Weather and time");
    l.switch("shell:bar.weather.useUSCS", "Fahrenheit and miles", "").words("celsius units");
    l.num("shell:bar.weather.fetchInterval", "Look again every", "", (10.0, 120.0, 5.0), "min").deep();
    l.add("shell:bar.weather.places", "Your places", "With ; between them. In brackets: a note of your own", Kind::Places).words("weather city town");
    l.switch("shell:time.secondPrecision", "Seconds", "").words("clock");
    l.text("shell:time.format", "Time format", "hh:mm is 24 hours, h:mm ap is 12 hours", "hh:mm").words("clock 12 24 am pm");
    l.text("shell:time.dateFormat", "Date format", "", "ddd dd MMM").deep();

    l.at("dock", "Dock");
    l.switch("shell:dock.enable", "Show the dock", "").words("taskbar panel");
    l.choice("shell:dock.design", "Design", "Orbit arranges apps around the theme logo as you approach", &[(json!("floating"), "Floating"), (json!("panel"), "Panel"), (json!("minimal"), "Only icons"), (json!("orbit"), "Orbit")]).words("dock style orbit fox floating");
    l.choice("shell:dock.side", "Side", "", &[(json!("left"), "Left"), (json!("bottom"), "Bottom"), (json!("right"), "Right")]).words("dock position");
    l.choice("shell:dock.hide", "Hides", "It returns when the mouse touches the edge", &[(json!("never"), "Never"), (json!("windows"), "With windows open"), (json!("always"), "Always")]).words("dock autohide auto-hide");
    l.choice("shell:dock.screens", "Screens", "", &[(json!("all"), "All"), (json!("main"), "The first")]).words("dock monitor");
    l.at("dock", "Icons");
    l.num("shell:dock.size", "Icon size", "", (24.0, 96.0, 2.0), "px").words("dock");
    l.num("shell:dock.magnify", "Grow under the mouse", "", (0.0, 1.2, 0.05), "").words("dock magnify zoom");
    l.choice("shell:dock.indicator", "Open windows", "Wheel over an app to switch between its windows", &[(json!("bar"), "Underline"), (json!("dots"), "Dots")]).words("dock taskbar running lights");
    l.switch("shell:dock.unfold", "Animate the frame on reveal", "Use the reveal style from Hologram each time the dock returns").words("dock hologram unfold animation");
    l.switch("shell:dock.spotlight", "Light follows the pointer", "Uses the accent from your theme").words("dock hologram glow hover");
    l.switch("shell:dock.badges", "Count notifications", "").words("dock badge unread");
    l.switch("shell:dock.monochromeIcons", "In the theme's colour", "").words("dock monochrome");
    l.choice("shell:dock.previews", "Window previews", "Drag to reorder pins. Right click for window and pin actions.", &[(json!("hover"), "When hovering"), (json!("menu"), "On right click")]).words("dock thumbnails");

    l.at("dock", "Sections");
    l.switch("shell:dock.launcher", "Fox button", "Right click for Dock settings").words("dock launcher start");
    l.switch("shell:dock.startMenu", "Start menu", "Search and pin apps from the theme logo. Turn off to open the usual launcher.").words("dock start windows launcher menu");
    l.choice("shell:dock.separators", "Separators", "Between Start, pinned apps, other windows and resources", &[(json!("slice"), "Slashes"), (json!("line"), "Line"), (json!("space"), "Space"), (json!("none"), "None")]).words("dock dividers spacers splitters sections");
    l.switch("shell:dock.spread", "Spread across the panel", "In Panel mode, keep apps at the start and resources at the far end").words("dock taskbar windows alignment");
    l.at("dock", "Resources on the strip");
    l.switch("shell:dock.meterCpu", "Processor", "Hover for details or click to open Den. Orbit keeps just the apps.").words("dock resources cpu usage");
    l.switch("shell:dock.meterRam", "Memory", "").words("dock resources ram");
    l.switch("shell:dock.meterGpu", "Graphics", "Needs a GPU that reports usage").words("dock resources gpu");
    l.switch("shell:dock.meterTemp", "Temperature", "").words("dock resources heat cpu");
    l.switch("shell:dock.meterFan", "Fans", "Fastest reported speed in RPM").words("dock resources cooling");
    l.switch("shell:dock.meterDisk", "Disk", "").words("dock resources storage");
    l.switch("shell:dock.meterBattery", "Battery", "").words("dock resources charge power");

    l.at("island", "Island");
    l.switch("shell:island.enable", "Show the island", "A pill that is what you need at the moment. Click it to open it.").words("dynamic island notch");
    l.switch("shell:island.replaceBarMiddle", "In the middle of the bar", "Off: it hangs below the bar and only appears when something happens").words("island place");
    l.switch("shell:island.tuck", "Fold up over windows", "To a thin line, once you have seen it. Point at it to unfold it.").words("island hide tuck");
    l.num("shell:island.tuckAfter", "Folds up after", "", (1.0, 60.0, 1.0), "s").deep().words("island");
    l.choice("shell:island.screens", "Screens", "", &[(json!("all"), "All"), (json!("main"), "The first")]).words("island monitor");
    l.at("island", "What it shows");
    l.switch("shell:island.media", "Music", "Title, cover and buttons").words("island media song player");
    l.switch("shell:island.visualizer", "Sound waves", "").words("island cava visualizer audio");
    l.switch("shell:island.notifications", "Notifications", "Instead of the cards on the right").words("island alerts");
    l.switch("shell:island.activities", "What is going on", "Recordings, focus timer, stopwatch and charging").words("island live activities");
    l.switch("shell:island.workspaces", "Workspaces", "When it is in the bar").words("island");
    l.num("shell:island.noteWidth", "Width of notifications", "", (300.0, 680.0, 10.0), "px").deep();

    l.at("launcher", "App launcher");
    l.switch("desktop:launcherGrid", "Open as a grid", "Tab switches while it is open");
    l.text("desktop:terminal", "Terminal", "Opens programs that need one", "kitty");
    l.at("launcher", "Overview and search");
    l.num("shell:overview.rows", "Rows of workspaces", "", (1.0, 5.0, 1.0), "");
    l.num("shell:overview.columns", "Columns of workspaces", "", (1.0, 10.0, 1.0), "");
    l.num("shell:overview.scale", "Size", "", (0.08, 0.3, 0.01), "");
    l.switch("shell:overview.enable", "Overview of all workspaces", "");
    l.switch("shell:overview.centerIcons", "Icons in the middle", "").deep();
    l.switch("shell:overview.orderRightLeft", "From right to left", "").deep();
    l.switch("shell:overview.orderBottomUp", "From the bottom up", "").deep();
    l.switch("shell:search.sloppy", "Forgive typing mistakes", "").words("fuzzy levenshtein");
    l.switch("shell:workSafety.enable.clipboard", "Hide doubtful clipboard entries", "While you are on a network of work or school").deep().words("nsfw safety work");
    l.at("launcher", "First letters in the search");
    for (key, title, hint) in [("action", "Actions", "/"), ("clipboard", "Clipboard", ";"), ("emojis", "Emoji", ":"), ("math", "Sums", "="), ("shellCommand", "Commands", "$"), ("webSearch", "The web", "?")] {
        l.text(&format!("shell:search.prefix.{key}"), title, "", hint).words("prefix search");
    }
    l.at("launcher", "Shortcut sheet");
    l.switch("shell:cheatsheet.splitButtons", "A key for each letter", "").words("cheatsheet keys");
    l.switch("shell:cheatsheet.useMacSymbol", "Mac symbols", "⌃ ⌥ ⇧").deep();
    l.switch("shell:cheatsheet.useFnSymbol", "Symbols for F keys", "").deep();
    l.switch("shell:cheatsheet.useMouseSymbol", "Symbols for the mouse", "").deep();
    l.text("shell:cheatsheet.superKey", "Super key looks like", "Any letter or icon", "").deep();
    l.num("shell:cheatsheet.fontSize.key", "Size of the keys", "", (8.0, 30.0, 1.0), "px").deep();
    l.num("shell:cheatsheet.fontSize.comment", "Size of the words", "", (8.0, 30.0, 1.0), "px").deep();
    l.text("shell:search.engineBaseUrl", "Web search address", "Your words go at the end", "https://duckduckgo.com/?q=").words("google duckduckgo engine");

    l.at("sidebars", "Right sidebar");
    l.choice("shell:sidebar.quickToggles.style", "Quick switches", "", &[(json!("android"), "Tiles"), (json!("classic"), "Small buttons")]);
    l.num("shell:sidebar.quickToggles.android.columns", "Tile columns", "", (3.0, 8.0, 1.0), "").deep();
    l.switch("shell:sidebar.quickSliders.enable", "Sliders", "");
    l.switch("shell:sidebar.quickSliders.showVolume", "Volume slider", "");
    l.switch("shell:sidebar.quickSliders.showBrightness", "Brightness slider", "");
    l.switch("shell:sidebar.quickSliders.showMic", "Microphone slider", "");
    l.switch("shell:sidebar.keepRightSidebarLoaded", "Keep it ready", "Opens faster, uses more memory").deep();
    l.at("sidebars", "Left sidebar");
    l.choice("shell:policies.ai", "AI chat", "", &[(json!(1), "On"), (json!(2), "Local models only"), (json!(0), "Off")]).words("assistant llm");
    l.choice("shell:policies.weeb", "Image browser", "", &[(json!(1), "On"), (json!(2), "Hidden"), (json!(0), "Off")]).words("anime booru e621");
    l.text("shell:ai.systemPrompt", "What the AI is told first", "", "Be brief").deep().words("assistant llm prompt system");
    l.switch("shell:sidebar.translator.enable", "Translator", "");
    l.num("shell:sidebar.booru.limit", "Images per page", "", (5.0, 100.0, 5.0), "").deep().words("booru anime e621");
    l.at("sidebars", "Opening");
    l.switch("shell:sidebar.cornerOpen.enable", "Open from the top corners", "").words("hot corners");
    l.switch("shell:sidebar.cornerOpen.clickless", "Without clicking", "").deep();
    l.switch("shell:sidebar.cornerOpen.bottom", "The lower corners instead", "").deep();
    l.switch("shell:sidebar.cornerOpen.valueScroll", "Scroll for volume and brightness", "In the corners").deep();
    l.switch("shell:sidebar.cornerOpen.clicklessCornerEnd", "Only the very corner without clicking", "").deep();
    l.num("shell:sidebar.cornerOpen.clicklessCornerVerticalOffset", "Its distance from the edge", "", (0.0, 20.0, 1.0), "px").deep();
    l.num("shell:sidebar.cornerOpen.cornerRegionWidth", "Corner width", "", (1.0, 600.0, 5.0), "px").deep();
    l.num("shell:sidebar.cornerOpen.cornerRegionHeight", "Corner height", "", (1.0, 100.0, 1.0), "px").deep();
    l.switch("shell:sidebar.cornerOpen.visualize", "Show where the corners are", "").deep();

    l.at("wallpapers", "Wallpapers");
    l.switch("desktop:colorsFromWallpaper", "Colours from the wallpaper", "Every new wallpaper brings a theme of its own").words("material you matugen dynamic theme");
    l.num("desktop:rotate", "Change by itself every", "From your folder; 0 is never", (0.0, 240.0, 5.0), "min").words("rotate slideshow random timer");
    l.text("desktop:wallpaperFolder", "Your folder", "New ones are kept here, too", "~/Pictures/Wallpapers").deep();
    l.at("themes", "Programs that follow");
    l.switch("desktop:dressKde", "KDE programs", "Dolphin, Kate, Gwenview. Off brings back the scheme from before.").words("qt dolphin colours scheme");
    l.switch("desktop:dressGtk", "GTK programs", "Those started from then on").words("gnome gtk libadwaita");
    l.switch("desktop:dressTerminals", "Terminals", "Kitty, Ghostty, Alacritty and Foot").words("kitty terminal colours");
    l.switch("desktop:termDark", "Terminals always dark", "Also in a light theme").deep().words("force dark mode terminal");
    l.num("desktop:termHarmony", "Terminal colours lean to the accent", "", (0.0, 1.0, 0.05), "").deep().words("harmony harmonize");
    l.num("desktop:termHarmonyMost", "By no more than", "", (0.0, 180.0, 5.0), "°").deep().words("harmonize threshold");
    l.num("desktop:termBoost", "Clearer letters in terminals", "", (0.0, 1.0, 0.05), "").deep().words("foreground boost contrast");
    l.switch("desktop:dressDiscord", "Discord", "Writes the theme Den; choose it once in Vesktop or Vencord").words("vesktop vencord");
    l.at("themes", "Letters");
    for (key, title) in [("main", "Everything"), ("title", "Titles"), ("numbers", "Numbers"), ("reading", "Long texts"), ("monospace", "Code"), ("expressive", "Decoration"), ("iconNerd", "Icons")] {
        let s = l.text(&format!("shell:appearance.fonts.{key}"), title, "The name of a font", "JetBrainsMono Nerd Font").words("font typeface");
        if key != "main" { s.deep(); }
    }
    l.at("lock", "Lock screen");
    l.num("desktop:idleLock", "Lock after", "Without mouse or keyboard; 0 is never. A playing video keeps it open.", (0.0, 120.0, 1.0), "min").words("idle timeout away");
    l.num("desktop:idleScreen", "Screens off after", "0 is never", (0.0, 180.0, 1.0), "min").words("dpms idle display power");
    l.num("desktop:idleSleep", "Sleep after", "It locks first; 0 is never", (0.0, 360.0, 5.0), "min").words("suspend idle");
    l.switch("desktop:lockSleep", "Lock when it goes to sleep", "Also when you close the lid").words("suspend lid");
    l.switch("desktop:lockColors", "In the theme's colours", "Off: the design's own").words("lock screen colour");
    l.at("backups", "Backups");
    l.switch("desktop:dailyBackup", "One backup every day", "Of everything Den, Hyprland and the shell know; the last 20 are kept").words("save restore snapshot");
    l.at("gaming", "Game mode");
    l.switch("desktop:gameMode", "Automatic game mode", "Apply these settings while a recognized game has focus. Fullscreen only by default.").words("fps performance steam fullscreen");
    l.choice("desktop:gameProfile", "Power profile", "System keeps your current plan. Quiet requests Power Saver. Fan speeds depend on firmware or CoolerControl.",
        &[(json!("system"), "System"), (json!("performance"), "Performance"), (json!("balanced"), "Balanced"), (json!("quiet"), "Quiet")]).words("gaming cpu power fan rpm cooling coolercontrol");
    l.choice("desktop:gameBattery", "On battery", "While the laptop is discharging", &[(json!("same"), "Same"), (json!("balanced"), "Balanced"), (json!("quiet"), "Quiet")]).words("gaming power saver battery laptop");
    l.switch("desktop:gameEffects", "Reduce desktop effects", "Temporarily disable animations, blur, shadows, rounding, gaps and borders.").words("gaming hyprland performance");
    l.switch("desktop:gameHide", "Hide notification banners", "Keep alerts in history and let critical banners through.").words("gaming do not disturb quiet");
    l.switch("desktop:gameWindowed", "Include windowed games", "Also activate for recognized games in a window, including Wine apps.").words("gaming borderless fullscreen");
    l.text("desktop:gameApps", "Other game classes", "Comma-separated matches in the app class. Steam games, Gamescope, Wine and Minecraft are recognized automatically.", "osu, celeste").words("steam game list");
    l.text("desktop:gameIgnore", "Excluded classes", "Takes priority over every match, including .exe windows.", "launcher.exe, editor.exe").words("gaming ignore exceptions");
    l.at("gaming", "Frame pacing");
    l.choice("desktop:gameHud", "In-game counter", "MangoHud measures rendered frames. Details adds frame time, load, temperatures and memory.", &[(json!("off"), "Off"), (json!("fps"), "FPS"), (json!("detail"), "Details")]).words("gaming mangohud fps counter frametime telemetry");
    l.choice("desktop:gameCap", "Frame limit", "Use the display rate, half of it, three frames below it or a fixed target. This leaves VRR unchanged.",
        &[(json!("off"), "Off"), (json!("refresh"), "Match Hz"), (json!("half"), "Half Hz"), (json!("vrr"), "Hz − 3"), (json!("custom"), "Custom")]).words("gaming fps cap vrr refresh hertz");
    l.num("desktop:gameFps", "Custom limit", "Used when Frame limit is set to Custom", (10.0, 1000.0, 1.0), "fps").words("gaming fps cap");
    l.text("desktop:gameMonitor", "Reference display", "Leave blank to follow focus. Sets the refresh reference and Gamescope size.", "DP-1").words("gaming monitor hertz hz refresh");
    l.switch("desktop:gameThermal", "Temperature-based FPS limit", "Lower the MangoHud limit as the CPU heats up in a recognized game. Requires a frame limit and Gamescope off.").words("cooling gaming thermal quiet fan");
    l.add("desktop:gameCurve", "FPS by temperature", "Percentage of the game limit at each CPU temperature", Kind::Curve).words("gaming thermal temperature");
    l.at("gaming", "Launch tools");
    l.switch("desktop:gameFeral", "Feral GameMode", "Run gamemoderun for process optimizations. Its power policy may conflict with Quiet.").words("gaming steam cpu");
    l.switch("desktop:gamePrime", "NVIDIA PRIME", "Use prime-run for this game on a hybrid laptop. The desktop stays on its current GPU.").words("gaming offload discrete nvidia");
    l.switch("desktop:gameScope", "Gamescope", "Fullscreen nested compositor. Uses MangoApp for the counter and the nested refresh rate for VSync limits.").words("gaming steam resolution mangoapp");
    l.at("gaming", "Game bar");
    l.switch("shell:overlay.compact", "Compact", "One panel: scroll through your widgets, or use the arrow keys or a controller's LB and RB. Off: all spread over the screen").words("overlay super g xbox game bar strip");
    l.switch("shell:overlay.darkenScreen", "Darken what is behind", "Super G opens it. Any widget can go in, also your own: the + in it, or right-click").words("overlay super g game bar");
    l.switch("shell:overlay.openingZoomAnimation", "Zoom in when it opens", "").deep();
    l.num("shell:overlay.clickthroughOpacity", "How visible what clicks go through is", "", (0.1, 1.0, 0.05), "").deep();
    l.text("shell:crosshair.code", "Crosshair", "A Valorant crosshair code", "0;P;d;1;0l;10;0o;2;1b;0").words("aim crosshair");
    l.text("shell:overlay.floatingImage.imageSource", "Floating picture", "An address or a file", "").words("gif image");
    l.at("lights", "Lights");
    l.switch("desktop:lights", "Follow the theme", "Keyboard, mouse and case glow in the theme's colour").words("rgb openrgb led keyboard glow");
    l.at("hologram", "The look");
    l.switch("desktop:hologram", "Hologram", "Cut frames of light that unfold; off is round and soft").words("jarvis hud style corners");
    l.num("desktop:holoGlow", "Glow", "", (0.0, 2.0, 0.1), "").words("shine light");
    l.switch("desktop:holoDots", "Fine grid inside", "").words("dots");
    l.choice("desktop:holoFrame", "Frames", "", &[(json!("fine"), "Fine lines"), (json!("heavy"), "Strong corners")]).words("border outline thin thick");
    l.num("desktop:holoLine", "Brightness of the lines", "", (0.2, 2.0, 0.1), "").words("border outline");
    l.at("hologram", "Panel transitions");
    l.choice("desktop:holoReveal", "Reveal", "Contents follow the moving edge of the frame", &[
        (json!("unfold"), "Centre out"), (json!("scan"), "Top down"), (json!("sweep"), "Left to right"), (json!("fade"), "Fade"),
    ]).words("materialize materialise digitize unfold scan sweep fade");
    l.num("desktop:holoDuration", "Opening time", "Closing takes half as long", (120.0, 1200.0, 20.0), "ms").words("panel duration speed");
    l.at("hologram", "Movement");
    l.switch("desktop:motion", "Move at all", "Panels, widgets, everything").words("animations reduce");
    l.num("desktop:motionSpeed", "Speed", "", (0.25, 3.0, 0.05), "×");
    l.choice("desktop:motionBehind", "Behind windows", "Widgets nobody can see", &[(json!("still"), "Rest"), (json!("slow"), "Slow"), (json!("full"), "Go on")]);
    l.choice("desktop:motionBattery", "On battery", "", &[(json!("same"), "The same"), (json!("slow"), "Half as smooth"), (json!("still"), "Rest")]);
    l.switch("desktop:motionGames", "Rest in games", "While a game fills the screen").words("fullscreen");
    l.at("hologram", "Live data");
    l.num("desktop:readingsEvery", "Read the computer every", "", (0.5, 10.0, 0.5), "s").words("sensors processor memory interval");
    l.at("hologram", "Startup");
    l.choice("desktop:startup", "Power up at login", "", &[(json!("full"), "In full"), (json!("short"), "Short"), (json!("none"), "Not at all")]).words("boot intro animation");
    l.switch("desktop:startupParts", "Show the parts", "Each says when it is really there");
    l.at("hologram", "Voice");
    l.choice("desktop:voice", "A voice greets you", "Spoken on this computer, nothing is sent", &[(json!("auto"), "Any there is"), (json!("espeak"), "eSpeak"), (json!("piper"), "Piper"), (json!("off"), "None")]).words("speak talk jarvis say");
    l.text("desktop:voiceWords", "What it says", "{part}, {time}, {date}, {weather}, {battery}, {theme}, {parts}. A sentence about something unknown is left out", "Good {part}.");
    l.num("desktop:voiceSpeed", "How fast", "", (0.5, 2.0, 0.05), "×");
    l.text("desktop:voiceName", "Which voice", "A voice of eSpeak like en-gb, or a Piper .onnx file", "en-gb");
    l.at("sounds", "Desktop");
    l.switch("desktop:sounds", "Sounds", "All of these").words("mute audio effects");
    let packs = crate::ambience::packs();
    let sets: Vec<(Value, &str)> = [(json!("drone"), "Drone"), (json!("servo"), "Servo")].into_iter().chain(packs.iter().map(|(id, title)| (json!(id), title.as_str()))).collect();
    let fx = [sets.clone(), vec![(json!("pulse"), "Pulse"), (json!("sweep"), "Sweep")]].concat();
    l.choice("desktop:soundSet", "Kind", "Your own .wav files in ~/.config/furarchy/sounds come first", &fx).words("pack opera gx underwave drone servo digital pulse sweep");
    l.num("desktop:soundVolume", "How loud", "", (0.0, 1.0, 0.05), "").words("volume");
    l.switch("desktop:soundsWindows", "Windows", "Opening, closing, and workspaces");
    l.switch("desktop:soundsPanels", "Panels", "Sidebars, launcher and themes");
    l.switch("desktop:soundsMenus", "Menus", "");
    l.switch("desktop:soundsButtons", "Buttons", "");
    l.switch("desktop:soundsHover", "Under the pointer", "A soft touch for each thing").words("hover");
    l.switch("desktop:soundsLogin", "Startup and lock", "");
    l.switch("desktop:soundsAlerts", "Alerts", "Notifications, the charger, battery and alarms").words("notification");
    l.switch("desktop:soundsGames", "Quiet in games", "While a game fills the screen");
    l.at("sounds", "Group volume");
    for (id, title) in [
        ("Windows", "Windows"), ("Panels", "Panels"), ("Menus", "Menus"), ("Buttons", "Buttons"),
        ("Hover", "Pointer"), ("Login", "Startup and lock"), ("Alerts", "Alerts"),
    ] {
        l.num(&format!("desktop:soundVolume{id}"), title, "Relative to the master sound volume", (0.0, 1.0, 0.05), "").words("sound level volume").deep();
    }
    l.at("sounds", "Ambience");
    l.switch("desktop:ambience", "A drone in the background", "Far motors and deep water, very soft").words("ambient music background hum atmosphere opera gx");
    let from: Vec<(Value, &str)> = std::iter::once((json!(""), "As the sounds")).chain(sets.iter().cloned()).collect();
    l.choice("desktop:ambienceSet", "Which", "", &from).words("underwave drone servo");
    l.num("desktop:ambienceVolume", "How loud it is", "", (0.0, 1.0, 0.05), "").words("ambient volume");
    l.num("desktop:ambienceLow", "Layer 1", "", (0.0, 1.0, 0.05), "").deep();
    l.num("desktop:ambienceMid", "Layer 2", "", (0.0, 1.0, 0.05), "").deep();
    l.num("desktop:ambienceHigh", "Layer 3", "", (0.0, 1.0, 0.05), "").deep();
    l.switch("desktop:ambienceLive", "It lives with the computer", "One layer comes with work, one with what you do. Off: the whole piece, from beginning to end").words("layers adaptive processor");
    l.choice("desktop:ambienceOthers", "While music, a film or a call is on", "", &[(json!("softer"), "Softer"), (json!("silent"), "Silent"), (json!("same"), "The same")]).words("pause duck discord");
    l.switch("desktop:ambienceGames", "Silent in games", "");
    l.at("sounds", "Key sounds");
    let kinds = ["Soft", "Clicky", "Typewriter", "Drops"].iter().enumerate().map(|(i, n)| (json!(i), *n)).collect::<Vec<_>>();
    l.choice("hypr:plugin:keysounds:sound", "Sound", "", &kinds).words("keyboard typing click typewriter");
    l.num("hypr:plugin:keysounds:volume", "How loud", "0 is silent", (0.0, 100.0, 1.0), "%").words("keyboard typing volume");
    l.at("widgets", "Wallpaper");
    l.switch("desktop:ambient", "Living wallpaper", "The theme's glow and moving effect").words("animation particles effect");
    l.switch("desktop:ambientBehindWindows", "Keep moving behind windows", "Uses more power");
    l.switch("desktop:parallax", "Let it slide", "").words("parallax");
    l.switch("shell:background.parallax.enableWorkspace", "Slide with the workspace", "").deep().words("parallax");
    l.switch("shell:background.parallax.enableSidebar", "Slide with the sidebars", "").deep().words("parallax");
    l.switch("shell:background.parallax.vertical", "Up and down instead", "").deep().words("parallax vertical");
    l.num("shell:background.parallax.workspaceZoom", "How far", "It is made this much larger", (1.0, 1.5, 0.01), "×").deep().words("parallax zoom");
    l.switch("shell:workSafety.enable.wallpaper", "Hide doubtful wallpapers", "The theme's own instead, on a network of work or school").deep().words("nsfw safety work");

    l.at("alerts", "Notifications");
    l.switch("shell:notifications.forceMonitor.enable", "Always on the same screen", "").deep().words("monitor");
    l.text("shell:notifications.forceMonitor.name", "That screen", "", "eDP-1").deep().words("monitor");
    l.num("shell:notifications.timeout", "Stay for", "If the program does not say", (1000.0, 30000.0, 500.0), "ms").words("popup duration");
    l.num("shell:osd.timeout", "Volume and brightness stay for", "", (100.0, 5000.0, 100.0), "ms").words("osd on screen display");
    l.at("alerts", "Battery");
    l.num("shell:battery.low", "Low at", "", (5.0, 50.0, 1.0), "%");
    l.num("shell:battery.critical", "Critical at", "", (1.0, 30.0, 1.0), "%");
    l.switch("shell:battery.automaticSuspend", "Sleep before it is empty", "").words("suspend");
    l.num("shell:battery.suspend", "Sleep at", "", (1.0, 20.0, 1.0), "%").deep();
    l.num("shell:battery.full", "Full at", "", (50.0, 101.0, 1.0), "%").deep();
    l.switch("shell:sounds.battery", "Sound for the battery", "");
    l.at("alerts", "Focus timer");
    l.switch("shell:sounds.pomodoro", "Sound when time is up", "").words("pomodoro");
    l.at("alerts", "Volume guard");
    l.switch("shell:audio.protection.enable", "Stop sudden jumps", "").words("volume loud protect ears");
    l.num("shell:audio.protection.maxAllowedIncrease", "Largest jump", "", (0.0, 100.0, 1.0), "%").deep();
    l.num("shell:audio.protection.maxAllowed", "Never louder than", "", (0.0, 154.0, 1.0), "%").deep();
    l.at("alerts", "Night light");
    l.switch("shell:light.night.automatic", "By itself in the evening", "").words("blue light warm redshift");
    l.num("shell:light.night.colorTemperature", "Warmth", "Lower is warmer", (2500.0, 6500.0, 100.0), "K").words("blue light temperature");
    l.text("shell:light.night.from", "From", "", "19:00");
    l.text("shell:light.night.to", "Until", "", "06:30");
}

fn performance(l: &mut List) {
    l.at("performance", "Frames per second");
    let all = "fps frame rate smoothness animation hertz";
    l.num("desktop:fpsLimit", "Global FPS cap", "Applies before each curve. Type a value and press Enter, or drag a slider.", (5.0, 240.0, 1.0), "fps").words("fps frame rate cap limit maximum");
    l.num("desktop:motionFps", "Widgets", "Includes rings, waves and spinners", (5.0, 144.0, 1.0), "fps").words(all);
    l.num("desktop:panelFps", "Panels", "Hologram transitions and the startup sequence", (10.0, 240.0, 1.0), "fps").words(all);
    l.num("desktop:ambientFps", "Wallpaper", "Animated wallpaper effects. Videos keep their original timing.", (5.0, 144.0, 1.0), "fps").words(all);
    l.num("hypr:plugin:vortex:fps", "Window effects", "Vortex opening and closing. Set to 0 to follow the screen refresh rate.", (0.0, 240.0, 1.0), "fps").words(all);
    l.num("desktop:barsFps", "Sound bars", "", (5.0, 60.0, 1.0), "fps").words("fps frame rate cava visualizer music");
    l.num("desktop:appFps", "Den and Lupus Guard", "Includes the live previews in Animations", (10.0, 240.0, 1.0), "fps").words(all);

    l.at("performance", "Tuner");
    let words = "tuner automatic dynamic cpu load fan curve performance";
    l.switch("desktop:tuner", "Automatic tuning", "Adjust frame rates with the response curve").words(words);
    l.choice("desktop:tunerWatch", "Sensor", "Choose the input for all curves", &[(json!("cpu"), "Whole processor"), (json!("core"), "Busiest core"), (json!("heat"), "Temperature")]).words(words);
    l.num("desktop:tunerRise", "Response time", "A longer response smooths out brief spikes", (0.0, 30.0, 0.5), "s").words(words);
    l.num("desktop:tunerFall", "Recovery time", "How quickly the frame rate rises again as the load falls", (0.0, 120.0, 0.5), "s").words(words);
    l.num("desktop:tunerDetail", "Simplify effects below", "Reduce glow, grids and particles below this percentage of each effect’s frame rate", (0.0, 100.0, 5.0), "%").words(words);
    l.num("desktop:tunerFloor", "Minimum FPS", "Applies while moving, up to each category’s cap", (1.0, 60.0, 1.0), "fps").words(words);
    l.switch("desktop:tunerSteps", "Stepped curve", "Keep each rate until the next point").deep().words(words);
    l.num("desktop:tunerBand", "Hysteresis", "How far the load must fall before the frame rate recovers", (0.0, 30.0, 1.0), "%").deep().words("hysteresis band tuner fan");
    l.num("desktop:tunerStill", "Pause below", "Pause effects below this rate. A curve point at 0% always pauses them.", (0.0, 60.0, 5.0), "%").deep().words(words);
    l.num("desktop:tunerEvery", "Sample interval", "Time between load readings", (0.5, 10.0, 0.5), "s").deep().words("tuner interval poll");

    // Den draws these as one editor.
    l.at("performance", "Curves");
    l.add("desktop:tunerCurve", "Curve for everything", "", Kind::Curve).words(words);
    for (key, name, _) in crate::tuner::PARTS {
        l.choice(&format!("desktop:tuner{key}"), &format!("{name} follow"), "", &[(json!("shared"), "The curve for everything"), (json!("own"), "A curve of their own"), (json!("never"), "Nothing: always full speed")]).words(words);
        l.add(&format!("desktop:tunerCurve{key}"), &format!("{name}: own curve"), "", Kind::Curve).words(words);
    }
}

fn input(l: &mut List) {
    l.at("input", "Mouse");
    l.num("hypr:input:sensitivity", "Pointer speed", "0 is normal", (-1.0, 1.0, 0.01), "").words("sensitivity mouse");
    l.choice("hypr:input:accel_profile", "Acceleration", "", &[(json!(""), "Automatic"), (json!("flat"), "None"), (json!("adaptive"), "Adaptive")]).words("raw flat gaming");
    l.num("hypr:input:scroll_factor", "Scroll speed", "", (0.1, 5.0, 0.1), "x");
    l.switch("hypr:input:natural_scroll", "Natural scrolling", "The page follows your finger");
    l.switch("hypr:input:left_handed", "Left-handed buttons", "");
    l.num("hypr:cursor:inactive_timeout", "Hide the pointer after", "0 is never", (0.0, 60.0, 1.0), "s");
    l.switch("hypr:cursor:hide_on_key_press", "Hide while typing", "");
    l.switch("hypr:misc:middle_click_paste", "Middle click pastes", "").deep();
    l.switch("hypr:cursor:no_warps", "Never move the pointer for me", "").deep();

    l.at("input", "Touchpad");
    l.switch("hypr:input:touchpad:natural_scroll", "Natural scrolling", "");
    l.switch("hypr:input:touchpad:tap-to-click", "Tap to click", "");
    l.switch("hypr:input:touchpad:disable_while_typing", "Ignore while typing", "").words("palm");
    l.num("hypr:input:touchpad:scroll_factor", "Scroll speed", "", (0.1, 5.0, 0.1), "x");
    l.switch("hypr:input:touchpad:clickfinger_behavior", "Two fingers for a right click", "").deep();
    l.switch("hypr:input:touchpad:tap-and-drag", "Tap and drag", "").deep();

    l.at("input", "Keyboard");
    l.text("hypr:input:kb_layout", "Layout", "Several with commas", "us").words("language qwerty azerty");
    l.text("hypr:input:kb_options", "Options", "Such as caps:escape or ctrl:nocaps", "caps:escape").words("caps lock swap xkb").deep();
    l.num("hypr:input:repeat_delay", "Repeat after", "Holding a key", (100.0, 1200.0, 10.0), "ms");
    l.num("hypr:input:repeat_rate", "Repeat speed", "", (5.0, 100.0, 1.0), "per second");
    l.switch("hypr:input:numlock_by_default", "Num Lock on at start", "");
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashSet;

    #[test]
    fn the_catalogue_is_sound() {
        let all = catalog();
        assert!(all.len() > 110, "{}", all.len());
        let ids: HashSet<_> = all.iter().map(|s| &s.id).collect();
        assert_eq!(ids.len(), all.len(), "an id appears twice");
        for s in &all {
            assert!(PAGES.iter().any(|(p, _)| *p == s.page), "{}", s.id);
            assert!(!s.title.is_empty() && !s.section.is_empty(), "{}", s.id);
            if let Kind::Number { min, max, step, .. } = s.kind {
                assert!(min < max && step > 0.0 && step <= max - min, "{}", s.id);
            }
        }
        for (page, _) in PAGES {
            assert!(all.iter().any(|s| s.page == page), "{page} is empty");
        }
    }

    #[test]
    fn places_there_and_back() {
        let v = Kind::Places.check(&json!("Dallas, Texas (TX); Oslo, Norway;")).unwrap();
        assert_eq!(v, json!([{ "name": "Dallas", "query": "Dallas, Texas", "note": "TX" }, { "name": "Oslo", "query": "Oslo, Norway", "note": "" }]));
        assert_eq!(places(&v), "Dallas, Texas (TX); Oslo, Norway");
        assert_eq!(Kind::Places.check(&v), Ok(v));
    }

    #[test]
    fn parts_of_the_bar() {
        let kind = catalog().into_iter().find(|s| s.id == "shell:bar.layout").unwrap().kind;
        let v = kind.check(&json!("Clock | workspaces, space2 | tray")).unwrap();
        assert_eq!(v, json!(["clock", "|", "workspaces", "space2", "|", "tray"]));
        assert_eq!(parts(&v), "clock | workspaces, space2 | tray");
        assert_eq!(kind.check(&v), Ok(v));
        assert_eq!(kind.check(&json!("| clock |")), Ok(json!(["|", "clock", "|"])));
        for bad in [json!("clock"), json!("clock, clock | |"), json!("fox | |"), json!("clock2 | |"), json!([1, "|", "|"]), json!(3)] {
            assert!(kind.check(&bad).is_err(), "{bad}");
        }
    }

    #[test]
    fn checks_values() {
        let px = Kind::Number { min: 0.0, max: 10.0, step: 1.0, unit: String::new() };
        assert_eq!(px.check(&json!(3.4)), Ok(json!(3)));
        assert!(px.check(&json!(11)).is_err() && px.check(&json!("3")).is_err());
        let part = Kind::Number { min: 0.0, max: 1.0, step: 0.01, unit: String::new() };
        assert_eq!(part.check(&json!(0.12345)), Ok(json!(0.12)));
        assert_eq!(Kind::Color.check(&json!("#00e0f0")), Ok(json!("#00E0F0")));
        assert!(Kind::Color.check(&json!("red")).is_err());
        let one = Kind::Choice { of: vec![(json!(1), "One".into())] };
        assert!(one.check(&json!(1)).is_ok() && one.check(&json!(2)).unwrap_err().contains("one of: 1"));
    }
}
