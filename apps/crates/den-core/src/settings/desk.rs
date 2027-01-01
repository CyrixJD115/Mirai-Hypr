//! The parts of Hyprland that are more than single options: animations,
//! shortcuts, app rules and plugins. All of it ends up in one Lua file that
//! Hyprland reads after the user's own.

use crate::hypr::{config, quote};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::BTreeMap;
use std::path::PathBuf;

// ---- animations ----

#[derive(Clone, Copy, PartialEq, Debug, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Curve {
    /// Two handles, as in CSS.
    Bezier([f32; 4]),
    /// Stiffness and damping.
    Spring([f32; 2]),
}

impl Curve {
    fn lua(&self, name: &str) -> String {
        match self {
            Self::Bezier([a, b, c, d]) => format!("hl.curve({}, {{ type = \"bezier\", points = {{ {{ {a}, {b} }}, {{ {c}, {d} }} }} }})", quote(name)),
            Self::Spring([k, d]) => format!("hl.curve({}, {{ type = \"spring\", mass = 1, stiffness = {k}, damping = {d} }})", quote(name)),
        }
    }
}

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Anim {
    pub on: bool,
    /// Tenths of a second.
    pub time: f32,
    pub curve: Curve,
    #[serde(default)]
    pub style: String,
}

/// Name for Hyprland, name for people, and the styles it knows.
pub const ANIMS: [(&str, &str, &[(&str, &str)]); 9] = [
    ("windowsIn", "Windows open", &[("popin 87%", "Grow a little"), ("popin 40%", "Grow a lot"), ("slide", "Slide in"), ("gnomed", "Unfold")]),
    ("windowsOut", "Windows close", &[("popin 87%", "Shrink a little"), ("popin 40%", "Shrink a lot"), ("slide", "Slide out"), ("gnomed", "Fold")]),
    ("windowsMove", "Windows move and resize", &[]),
    ("workspaces", "Switch workspace", &[("slide", "Slide"), ("slidevert", "Slide up"), ("fade", "Fade"), ("slidefade 20%", "Slide and fade")]),
    ("specialWorkspace", "Scratchpad", &[("slidevert", "Slide down"), ("slide", "Slide"), ("fade", "Fade")]),
    ("layers", "Panels and menus", &[("slide", "Slide"), ("popin 87%", "Grow"), ("fade", "Fade")]),
    ("fade", "Fading", &[]),
    ("border", "Border colour", &[]),
    ("zoomFactor", "Zoom", &[]),
];

fn anim(on: bool, time: f32, curve: Curve, style: &str) -> Anim {
    Anim { on, time, curve, style: style.into() }
}

/// Whole sets of animations.
pub fn styles() -> Vec<(&'static str, &'static str, BTreeMap<String, Anim>)> {
    use Curve::{Bezier as B, Spring as S};
    let out = B([0.23, 1.0, 0.32, 1.0]);
    let set = |time: f32, main: Curve, soft: Curve, open: &str, spaces: &str, layers: &str| {
        BTreeMap::from([
            ("windowsIn".to_owned(), anim(true, time, main, open)),
            ("windowsOut".into(), anim(true, time * 0.55, soft, open)),
            ("windowsMove".into(), anim(true, time, main, "")),
            ("workspaces".into(), anim(true, time * 0.95, soft, spaces)),
            ("specialWorkspace".into(), anim(true, time * 0.9, soft, "slidevert")),
            ("layers".into(), anim(true, time * 0.7, soft, layers)),
            ("fade".into(), anim(true, time * 0.65, B([0.5, 0.5, 0.75, 1.0]), "")),
            ("border".into(), anim(true, 5.0, B([0.5, 0.5, 0.75, 1.0]), "")),
            ("zoomFactor".into(), anim(true, 4.0, out, "")),
        ])
    };
    let mut off = set(1.0, out, out, "popin 87%", "slide", "fade");
    off.values_mut().for_each(|a| a.on = false);
    vec![
        ("Smooth", "Calm springs", set(4.5, S([238.0, 24.0]), out, "popin 87%", "slide", "popin 87%")),
        ("Snappy", "Quick and clean", set(2.2, B([0.16, 1.0, 0.3, 1.0]), B([0.16, 1.0, 0.3, 1.0]), "popin 87%", "slide", "fade")),
        ("Bounce", "Overshoots and settles", set(6.0, S([220.0, 13.0]), B([0.34, 1.4, 0.64, 1.0]), "popin 40%", "slide", "popin 87%")),
        ("Mechanical", "Steady, like a machine", set(3.0, B([0.65, 0.0, 0.35, 1.0]), B([0.65, 0.0, 0.35, 1.0]), "slide", "slide", "slide")),
        ("Drift", "Slow and weightless", set(9.0, B([0.22, 1.0, 0.36, 1.0]), B([0.22, 1.0, 0.36, 1.0]), "popin 87%", "slidefade 20%", "fade")),
        ("Elastic", "Wild rubber", set(9.0, S([160.0, 7.0]), B([0.68, -0.4, 0.27, 1.5]), "popin 40%", "slidevert", "popin 87%")),
        ("Fold", "Windows unfold", set(4.5, out, out, "gnomed", "slidefade 20%", "slide")),
        ("Fade", "No movement", set(3.0, out, out, "popin 87%", "fade", "fade")),
        ("Off", "Everything at once", off),
    ]
}

pub fn anim_lua(leaf: &str, a: &Anim) -> String {
    let name = format!("den_{leaf}");
    let by = if matches!(a.curve, Curve::Spring(_)) { "spring" } else { "bezier" };
    let style = if a.style.is_empty() { String::new() } else { format!(", style = {}", quote(&a.style)) };
    let time = a.time.clamp(0.1, 50.0);
    format!("{}\nhl.animation({{ leaf = {}, enabled = {}, speed = {time}, {by} = {}{style} }})", a.curve.lua(&name), quote(leaf), a.on, quote(&name))
}

// ---- shortcuts ----

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
#[serde(tag = "do", rename_all = "snake_case")]
pub enum Act {
    Run { command: String },
    /// A part of the FurArchy shell, by its global shortcut.
    Panel { panel: String },
    Close,
    Float,
    Fullscreen,
    Pin,
    Center,
    /// Turn the split of the spiral layout.
    Split,
    Focus { to: String },
    Move { to: String },
    /// A number, `r+1`, `r-1`, `previous` or `empty`.
    Workspace { to: String },
    /// Take the window along.
    Take { to: String },
    Scratchpad,
    ToScratchpad,
    Resize { x: i32, y: i32 },
    LogOut,
    /// Hold and drag with the mouse.
    DragMove,
    DragResize,
}

impl Act {
    fn lua(&self) -> String {
        match self {
            Self::Run { command } => format!("hl.dsp.exec_cmd({})", quote(command)),
            Self::Panel { panel } => format!("hl.dsp.global({})", quote(panel)),
            Self::Close => "hl.dsp.window.close()".into(),
            Self::Float => "hl.dsp.window.float({ action = \"toggle\" })".into(),
            Self::Fullscreen => "hl.dsp.window.fullscreen()".into(),
            Self::Pin => "hl.dsp.window.pin()".into(),
            Self::Center => "hl.dsp.window.center()".into(),
            Self::Split => "hl.dsp.layout(\"togglesplit\")".into(),
            Self::Focus { to } => format!("hl.dsp.focus({{ direction = {} }})", quote(to)),
            Self::Move { to } => format!("hl.dsp.window.move({{ direction = {} }})", quote(to)),
            Self::Workspace { to } => format!("hl.dsp.focus({{ workspace = {} }})", quote(to)),
            Self::Take { to } => format!("hl.dsp.window.move({{ workspace = {} }})", quote(to)),
            Self::Scratchpad => "hl.dsp.workspace.toggle_special(\"special\")".into(),
            Self::ToScratchpad => "hl.dsp.window.move({ workspace = \"special\" })".into(),
            Self::Resize { x, y } => format!("hl.dsp.window.resize({{ x = {x}, y = {y}, relative = true }})"),
            Self::LogOut => "hl.dsp.exit()".into(),
            Self::DragMove => "hl.dsp.window.drag()".into(),
            Self::DragResize => "hl.dsp.window.resize()".into(),
        }
    }
}

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Bind {
    /// `SUPER + SHIFT + Q`
    pub keys: String,
    pub name: String,
    pub group: String,
    #[serde(flatten)]
    pub act: Act,
    /// Also works on the lock screen.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub locked: bool,
    /// Goes on while held.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub repeat: bool,
}

/// The same keys written the same way: `super+shift + q` and `SHIFT + SUPER + Q`.
pub fn normal(keys: &str) -> String {
    let mut parts: Vec<String> = keys.split('+').map(|p| p.trim().to_uppercase()).filter(|p| !p.is_empty()).collect();
    let Some(key) = parts.pop() else { return String::new() };
    for p in &mut parts {
        if p == "CONTROL" { *p = "CTRL".into() } else if p == "MOD4" || p == "WIN" { *p = "SUPER".into() } else if p == "MOD1" { *p = "ALT".into() }
    }
    parts.sort();
    parts.dedup();
    parts.push(key);
    parts.join(" + ")
}

/// Pairs of shortcuts on the same keys.
pub fn conflicts(binds: &[Bind]) -> Vec<(usize, usize)> {
    let keys: Vec<String> = binds.iter().map(|b| normal(&b.keys)).collect();
    let twice = |i: usize| (0..i).find(|&j| keys[j] == keys[i] && !keys[i].is_empty()).map(|j| (j, i));
    (0..binds.len()).filter_map(twice).collect()
}

pub fn bind_lua(b: &Bind) -> String {
    let mut opts = vec![format!("description = {}", quote(&format!("{}: {}", b.group, b.name)))];
    if b.locked {
        opts.push("locked = true".into());
    }
    if b.repeat {
        opts.push("repeating = true".into());
    }
    if matches!(b.act, Act::DragMove | Act::DragResize) {
        opts = vec!["mouse = true".into()];
    }
    format!("hl.bind({}, {}, {{ {} }})", quote(&b.keys), b.act.lua(), opts.join(", "))
}

/// The keys for sound and light, which also work on the lock screen.
pub fn media() -> impl Iterator<Item = Bind> {
    [
        ("XF86AudioRaiseVolume", "Louder", "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),
        ("XF86AudioLowerVolume", "Softer", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
        ("XF86AudioMute", "Mute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
        ("XF86MonBrightnessUp", "Brighter", "brightnessctl set 5%+"),
        ("XF86MonBrightnessDown", "Darker", "brightnessctl set 5%-"),
        ("XF86AudioPlay", "Play or pause", "playerctl play-pause"),
        ("XF86AudioNext", "Next track", "playerctl next"),
        ("XF86AudioPrev", "Previous track", "playerctl previous"),
    ].into_iter().map(|(keys, name, c)| Bind { keys: keys.into(), name: name.into(), group: "Media".into(), act: Act::Run { command: c.into() }, locked: true, repeat: c.contains('%') })
}

/// The shortcuts a fresh FurArchy desktop has.
pub fn default_binds() -> Vec<Bind> {
    use crate::paw::{RECORD, RESTART};
    let b = |keys: &str, group: &str, name: &str, act: Act| Bind { keys: keys.into(), name: name.into(), group: group.into(), act, locked: false, repeat: false };
    let run = |c: &str| Act::Run { command: c.into() };
    let panel = |p: &str| Act::Panel { panel: p.into() };
    let mut all = vec![
        b("SUPER + Return", "Apps", "Terminal", run("kitty")),
        b("SUPER + Space", "Apps", "Launcher", panel("furarchy:launcher")),
        // Use the same independent-window path as Ctrl+N. Keep ordinary
        // folder opens on D-Bus and support desktops without Fyzen installed.
        b("SUPER + E", "Apps", "Files", run(r#"PATH="$HOME/.local/bin:$PATH"; command -v fyzen-explorer >/dev/null || exec xdg-open "$HOME"; exec fyzen-explorer --no-dbus "$HOME""#)),
        b("SUPER + comma", "Apps", "Den", run("den")),
        b("SUPER + SHIFT + A", "Apps", "Lupus Guard", run("lupus-guard")),
        b("SUPER + SHIFT + Space", "Apps", "Spare launcher", run("fuzzel")),
        b("SUPER + C", "Panels", "Right sidebar", panel("furarchy:control")),
        b("SUPER + A", "Panels", "Left sidebar", panel("quickshell:sidebarLeftToggle")),
        b("SUPER + Tab", "Panels", "Workspace overview", panel("quickshell:overviewWorkspacesToggle")),
        b("SUPER + W", "Panels", "Themes and wallpapers", panel("furarchy:themes")),
        b("SUPER + M", "Panels", "Music player", panel("quickshell:mediaControlsToggle")),
        b("SUPER + G", "Panels", "Floating widgets", panel("quickshell:overlayToggle")),
        b("SUPER + SHIFT + W", "Panels", "Arrange widgets", panel("furarchy:widgets")),
        b("SUPER + slash", "Panels", "All shortcuts", panel("quickshell:cheatsheetToggle")),
        b("SUPER + SHIFT + V", "Tools", "Clipboard history", panel("quickshell:overviewClipboardToggle")),
        b("SUPER + period", "Panels", "Island", panel("furarchy:island")),
        b("SUPER + SHIFT + S", "Tools", "Choose an area, a window or a panel", run("pawprint")),
        b("SUPER + Print", "Tools", "Choose an area, a window or a panel", run("pawprint")),
        b("Print", "Tools", "Choose an area, a window or a panel", run("pawprint")),
        b(RECORD.keys, "Tools", RECORD.name, run(RECORD.command)),
        b("SUPER + Escape", "Session", "Power menu", panel("quickshell:sessionToggle")),
        b("SUPER + CTRL + L", "Session", "Lock", panel("quickshell:lock")),
        b(RESTART.keys, "Session", RESTART.name, run(RESTART.command)),
        b("SUPER + SHIFT + M", "Session", "Log out now", Act::LogOut),
        b("SUPER + Q", "Windows", "Close", Act::Close),
        b("SUPER + V", "Windows", "Float", Act::Float),
        b("SUPER + F", "Windows", "Fullscreen", Act::Fullscreen),
        b("SUPER + T", "Windows", "Turn the split", Act::Split),
        b("SUPER + mouse:272", "Windows", "Drag", Act::DragMove),
        b("SUPER + mouse:273", "Windows", "Drag to resize", Act::DragResize),
    ];
    for (keys, to) in [(["left", "H"], "left"), (["right", "L"], "right"), (["up", "K"], "up"), (["down", "J"], "down")] {
        for key in keys {
            all.push(b(&format!("SUPER + {key}"), "Focus", &format!("Window {to}"), Act::Focus { to: to.into() }));
            all.push(b(&format!("SUPER + SHIFT + {key}"), "Move", &format!("Window {to}"), Act::Move { to: to.into() }));
        }
    }
    for n in 1..=10 {
        all.push(b(&format!("SUPER + {}", n % 10), "Workspaces", &format!("Go to {n}"), Act::Workspace { to: n.to_string() }));
        all.push(b(&format!("SUPER + SHIFT + {}", n % 10), "Workspaces", &format!("Take the window to {n}"), Act::Take { to: n.to_string() }));
    }
    all.extend(media());
    all
}

// ---- app rules ----

#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Rule {
    /// The app's class, as Hyprland calls it.
    pub app: String,
    /// Only windows whose title contains this.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub title: String,
    /// Effects by name: `float`, `size`, `opacity`, `workspace`, …
    pub effects: BTreeMap<String, Value>,
}

/// Effects offered by name; all but the last four are switches.
pub const EFFECTS: [(&str, &str); 14] = [
    ("float", "Float"), ("center", "In the middle"), ("maximize", "Maximised"), ("fullscreen", "Fullscreen"), ("pin", "On every workspace"),
    ("stay_focused", "Keep the focus"), ("no_blur", "No blur"), ("no_shadow", "No shadow"), ("no_anim", "No animations"), ("no_dim", "Never dim"),
    ("workspace", "Workspace"), ("opacity", "Opacity"), ("rounding", "Corner radius"), ("size", "Size"),
];

/// Text that means itself in a pattern.
fn literal(s: &str) -> String {
    let mut out = String::new();
    for c in s.chars() {
        if r"\.+*?()|[]{}^$".contains(c) {
            out.push('\\');
        }
        out.push(c);
    }
    out
}

pub fn rule_lua(i: usize, r: &Rule) -> Option<String> {
    let mut on = vec![];
    if !r.app.is_empty() {
        on.push(format!("class = {}", quote(&format!("^({})$", literal(&r.app)))));
    }
    if !r.title.is_empty() {
        on.push(format!("title = {}", quote(&format!(".*{}.*", literal(&r.title)))));
    }
    let known = |k: &str| EFFECTS.iter().any(|(e, _)| *e == k);
    let effects: Vec<String> = r.effects.iter().filter(|(k, v)| known(k) && !matches!(v, Value::Null | Value::Bool(false))).map(|(k, v)| format!("{k} = {}", crate::hypr::lua(v))).collect();
    if on.is_empty() || effects.is_empty() {
        return None;
    }
    Some(format!("hl.window_rule({{ name = \"den-{i}\", match = {{ {} }}, {} }})", on.join(", "), effects.join(", ")))
}

// ---- all of it ----

#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Desk {
    pub options: BTreeMap<String, Value>,
    pub animations: BTreeMap<String, Anim>,
    /// `None` until Den has taken over the shortcuts.
    pub binds: Option<Vec<Bind>>,
    pub rules: Vec<Rule>,
    /// Plugins by name, and whether they load.
    pub plugins: BTreeMap<String, bool>,
    /// Empty: hyprland.lua says how the screens are.
    #[serde(default)]
    pub screens: Vec<crate::system::Screen>,
}

pub fn plugin_dir() -> PathBuf {
    let set = |k| std::env::var_os(k).filter(|v| !v.is_empty()).map(PathBuf::from);
    set("XDG_DATA_HOME").or_else(|| set("HOME").map(|h| h.join(".local/share"))).unwrap_or_default().join("furarchy/hypr-plugins")
}

/// Loads a plugin only with the Hyprland it was built for, only if it was made
/// after the Hyprland that runs, and not if the last Hyprland that loaded it
/// did not live for another 20 seconds.
const LOAD: &str = r#"-- When the Hyprland that runs was made: a package can come again under the same version.
local s = io.open("/proc/self/stat")
local line = s and s:read("l") or ""
if s then s:close() end
local pipe = io.popen("stat -L -c %Y /proc/" .. (line:match("%d+") or "0") .. "/exe 2>/dev/null")
local hyprland_made = pipe and tonumber(pipe:read("l")) or nil
if pipe then pipe:close() end
local function den_load(at)
    local f = io.open(at .. ".for")
    if not f then return false end
    local built = f:read("l"); f:close()
    if built ~= hl.version() then return false end
    -- Each build has a file of its own, named for when it was made: Hyprland never takes one name twice.
    f = io.open(at .. ".now")
    local now = f and f:read("l") or ""
    if f then f:close() end
    -- One made before the Hyprland that runs is for another one.
    local stamp = tonumber(now)
    if hyprland_made and stamp and math.abs(stamp) < hyprland_made then return false end
    local me, mark = os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "?", at .. ".trying"
    f = io.open(mark)
    if f then
        local who = f:read("l"); f:close()
        if who ~= me then return false end
    end
    f = io.open(mark, "w")
    if f then f:write(me); f:close() end
    hl.plugin.load(at .. now .. ".so")
    hl.timer(function() os.remove(mark) end, { timeout = 20000, type = "oneshot" })
    hl.on("hyprland.shutdown", function() os.remove(mark) end)
    return true
end
"#;

impl Desk {
    /// The file for Hyprland. `theme` gives the colours nobody chose.
    pub fn lua(&self, theme: &crate::theme::Palette) -> String {
        let mut out = String::from("-- Written by Den. Your changes here would be lost: use Den, or hyprland.lua.\n\n");
        let from_theme = [
            ("general:col.active_border", format!("{}EE", &theme.accent[..7])),
            ("general:col.inactive_border", format!("{}AA", &theme.line[..7])),
            ("decoration:glow:color", format!("{}99", &theme.accent[..7])),
        ];
        for (k, v) in from_theme {
            if !self.options.contains_key(k) {
                out += &format!("{}\n", config(k, &v.into()));
            }
        }
        for (k, v) in self.options.iter().filter(|(k, _)| !k.starts_with("plugin:")) {
            // Each alone: one bad value must not take the others along.
            out += &format!("pcall(function() {} end)\n", config(k, v));
        }
        for s in &self.screens {
            out += &format!("pcall(function() {} end)\n", s.lua());
        }
        for (leaf, a) in &self.animations {
            out += &format!("{}\n", anim_lua(leaf, a));
        }
        if self.binds.is_some() {
            // Without this, hyprland.lua sets a few of its own to fall back on.
            out += "DEN_HAS_BINDS = true\n";
        }
        for b in self.binds.iter().flatten().filter(|b| !b.keys.is_empty()) {
            out += &format!("{}\n", bind_lua(b));
        }
        for r in self.rules.iter().enumerate().filter_map(|(i, r)| rule_lua(i, r)) {
            out += &format!("{r}\n");
        }
        let dir = plugin_dir();
        let on: Vec<&String> = self.plugins.iter().filter(|(n, on)| **on && crate::plugins::is_name(n)).map(|p| p.0).collect();
        if !on.is_empty() {
            out += LOAD;
        }
        let known = crate::plugins::all_options();
        for name in &on {
            // Its options mean something only when it is there.
            out += &format!("if den_load({}) then\n", quote(&dir.join(name).to_string_lossy()));
            if *name == "vortex" && !self.options.contains_key("plugin:vortex:accent") {
                out += &format!("    pcall(function() {} end)\n", config("plugin:vortex:accent", &theme.accent.as_str().into()));
            }
            let begin = format!("plugin:{name}:");
            let own = |k: &str| k.starts_with(&begin) || known.iter().any(|(n, all)| n == *name && all.iter().any(|o| o.key == k));
            for (k, v) in self.options.iter().filter(|(k, _)| own(k)) {
                out += &format!("    pcall(function() {} end)\n", config(k, v));
            }
            out += "end\n";
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn shortcuts() {
        assert_eq!(normal("shift+super + q"), normal("SUPER + SHIFT + Q"));
        assert_eq!(normal("Control + Mod4+x"), "CTRL + SUPER + X");
        let all = default_binds();
        assert!(all.len() > 65);
        assert_eq!(conflicts(&all), []);
        let island = all.iter().find(|b| b.keys == "SUPER + period").unwrap();
        assert!(bind_lua(island).contains(r#"hl.dsp.global("furarchy:island")"#));
        assert!(!island.repeat && !island.locked);
        let mut two = all.clone();
        two[1].keys = "super+return".into();
        assert_eq!(conflicts(&two), [(0, 1)]);
        assert_eq!(bind_lua(&all[0]), r#"hl.bind("SUPER + Return", hl.dsp.exec_cmd("kitty"), { description = "Apps: Terminal" })"#);
        let files = all.iter().find(|b| b.keys == "SUPER + E").unwrap();
        assert!(bind_lua(files).contains(r#"exec fyzen-explorer --no-dbus \"$HOME\""#));
        assert!(!files.repeat && !files.locked);
        // They survive being saved.
        let text = serde_json::to_string(&all).unwrap();
        assert_eq!(serde_json::from_str::<Vec<Bind>>(&text).unwrap(), all);
    }

    #[test]
    fn rules_mean_what_they_say() {
        let r = Rule { app: "org.kde.dolphin".into(), title: "a+b".into(), effects: [("float".into(), json!(true)), ("size".into(), json!([800, 600])), ("pin".into(), json!(false)), ("evil".into(), json!(1))].into() };
        assert_eq!(rule_lua(2, &r).unwrap(), r#"hl.window_rule({ name = "den-2", match = { class = "^(org\\.kde\\.dolphin)$", title = ".*a\\+b.*" }, float = true, size = { 800, 600 } })"#);
        assert_eq!(rule_lua(0, &Rule { app: "x".into(), ..Default::default() }), None, "does nothing");
        assert_eq!(rule_lua(0, &Rule { effects: r.effects.clone(), ..Default::default() }), None, "would match everything");
    }

    #[test]
    fn the_file() {
        let mut d = Desk::default();
        d.options.insert("general:gaps_in".into(), json!(9));
        d.animations = styles()[0].2.clone();
        d.plugins = [("vortex".into(), true), ("bad\"name".into(), true), ("off".into(), false)].into();
        let t = d.lua(&Default::default());
        assert!(t.contains(r#"["gaps_in"] = 9"#) && t.contains("rgba(00e0f0ee)") && t.contains("hypr-plugins/vortex\")"));
        assert!(!t.contains("bad\"name") && !t.contains("off.so"));
        d.options.insert("general:col.active_border".into(), json!("#112233"));
        assert!(!d.lua(&Default::default()).contains("rgba(00e0f0ee)"), "the user's colour wins");
        for (name, _, set) in styles() {
            assert!(set.keys().all(|k| ANIMS.iter().any(|a| a.0 == k)) && set.len() == ANIMS.len(), "{name}");
        }
    }
}
