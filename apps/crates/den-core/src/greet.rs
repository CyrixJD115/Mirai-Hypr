//! The login screen, the picture while starting, and the boot menu. These
//! belong to the system: [`apply`] runs as root, after a password, and
//! trusts nothing it is told.

use crate::job::{Ear, STOPPED};
use crate::settings::Kind;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::Duration;

/// What the user wants to be different. What is left out stays.
#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Wish {
    pub login: Option<Login>,
    pub splash: Option<String>,
    pub menu: Option<Menu>,
}

#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Login {
    pub theme: String,
    /// The design's own options.
    pub options: BTreeMap<String, String>,
}

#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Menu {
    pub theme: String,
    pub seconds: u32,
}

const LOGINS: &str = "usr/share/sddm/themes";
const SPLASHES: &str = "usr/share/plymouth/themes";
const MENUS: &str = "boot/grub/themes";
const OURS: &str = "etc/sddm.conf.d/zz-den.conf";
const SPLASH_FILE: &str = "etc/plymouth/plymouthd.conf";
const MENU_FILE: &str = "etc/default/grub";

/// Colours a design may take from the desktop, and the pack's names for them.
pub const COLORS: [(&str, &str); 8] = [("accent", "accent"), ("accent2", "blue"), ("rose", "red"), ("bg", "background"), ("ink", "darker_background"), ("fg", "foreground"), ("steel", "muted"), ("dim", "dark_foreground")];

/// The options of a design that Den knows: key, title, help.
pub const OPTIONS: [(&str, &str, &str); 6] = [
    ("clock24", "24-hour clock", ""),
    ("ambient", "Living backdrop", "Glow and slow movement"),
    ("reducedMotion", "Less movement", "No start sequence"),
    ("showBattery", "Battery", ""),
    ("effects", "Effects", "Grid, rings and scan lines"),
    ("preferredSession", "Session chosen first", "Empty is the one used last"),
];

pub fn kind_of(key: &str) -> Kind {
    match key {
        "effects" => Kind::Choice { of: [("high", "All"), ("low", "Few"), ("off", "None")].map(|(v, n)| (json!(v), n.into())).into() },
        "preferredSession" => Kind::Text { hint: "hyprland".into() },
        _ => Kind::Switch,
    }
}

impl Login {
    /// Whether Den knows the options of this design.
    pub fn is_known(&self) -> bool {
        self.options.contains_key("effects")
    }

    pub fn value(&self, key: &str) -> Value {
        let v = self.options.get(key).map_or("", String::as_str);
        if kind_of(key) == Kind::Switch { json!(v == "true") } else { json!(v) }
    }

    pub fn set(&mut self, key: &str, v: &Value) -> Result<(), String> {
        if !OPTIONS.iter().any(|o| o.0 == key) {
            return Err(format!("a login screen has no '{key}' here"));
        }
        let v = kind_of(key).check(v)?;
        self.options.insert(key.into(), v.as_str().map_or_else(|| v.to_string(), |s| s.trim().to_owned()));
        Ok(())
    }

    /// Another design, with what was chosen for it before.
    pub fn of(root: &Path, theme: &str) -> Self {
        Self { theme: theme.into(), options: options(&login_dir(root, theme)) }
    }

    /// Take the colours of a pack or, without one, the design's own.
    pub fn dress(&mut self, root: &Path, pack: Option<&BTreeMap<String, String>>) {
        let dir = login_dir(root, &self.theme);
        let own = ini(&std::fs::read_to_string(dir.join("theme.conf")).unwrap_or_default());
        for (theirs, ours) in COLORS {
            if let Some(v) = pack.map_or_else(|| own.get(theirs), |p| p.get(ours)) {
                self.options.insert(theirs.into(), v.clone());
            }
        }
    }

    /// Only what Den knows is worth writing.
    pub fn known(&self) -> BTreeMap<String, String> {
        self.options.iter().filter(|(k, _)| COLORS.iter().any(|c| c.0 == *k) || OPTIONS.iter().any(|o| o.0 == *k)).map(|(k, v)| (k.clone(), v.clone())).collect()
    }
}

/// `furarchy-v4-vortex-greeter` for people.
pub fn nice(name: &str) -> String {
    name.trim_end_matches("-greeter").replace('-', " ")
}

/// Where the system's files are looked for. Only [`apply_as_root`] writes any, and always the real ones.
pub fn root() -> PathBuf {
    std::env::var_os("DEN_ROOT").filter(|r| !r.is_empty()).map_or_else(|| "/".into(), PathBuf::from)
}

/// A picture that a design brings of itself.
pub fn picture(dir: &Path) -> Option<PathBuf> {
    let about = ini(&std::fs::read_to_string(dir.join("metadata.desktop")).unwrap_or_default());
    let named = about.get("Screenshot").filter(|s| !s.is_empty() && !s.split('/').any(|p| p == "..")).map(|s| dir.join(s.trim_start_matches('/')));
    named.into_iter().chain(["preview.png", "preview-unlock.png", "background.png", "bg.png"].map(|f| dir.join(f))).find(|p| p.is_file())
}

pub fn splash_dir(root: &Path, name: &str) -> PathBuf {
    root.join(SPLASHES).join(name)
}

pub fn menu_dir(root: &Path, name: &str) -> PathBuf {
    root.join(MENUS).join(name)
}

/// What is in force, and what there is to choose from.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Seen {
    pub login: Login,
    pub splash: String,
    pub menu: Menu,
    pub logins: Vec<String>,
    pub splashes: Vec<String>,
    pub menus: Vec<String>,
}

pub fn look(root: &Path) -> Seen {
    let (login, splash, menu) = now(root);
    Seen { login, splash, menu, logins: logins(root), splashes: splashes(root), menus: menus(root) }
}

/// Ask for the password, then let `den` do it as root.
pub fn ask_root(den: &Path, w: &Wish) -> Result<(), String> {
    let mut child = Command::new("pkexec").arg(den).arg("apply-as-root").stdin(Stdio::piped()).stdout(Stdio::null()).stderr(Stdio::piped()).spawn().map_err(|e| format!("pkexec: {e}"))?;
    let text = serde_json::to_vec(w).map_err(|e| e.to_string())?;
    // It may be gone before it has read all of it; how it ended says more.
    let _ = child.stdin.take().ok_or("no way in")?.write_all(&text);
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    match out.status.code() {
        Some(0) => Ok(()),
        Some(126 | 127) => Err("Nothing was changed: no password was given.".into()),
        _ => Err(String::from_utf8_lossy(&out.stderr).trim().trim_start_matches("den: ").to_owned()),
    }
}

/// The other end of [`ask_root`].
pub fn apply_as_root() -> Result<(), String> {
    use std::os::unix::fs::MetadataExt;
    if std::fs::metadata("/proc/self").map_err(|e| e.to_string())?.uid() != 0 {
        return Err("this part is for root; use the window".into());
    }
    let mut text = String::new();
    std::io::stdin().take(65536).read_to_string(&mut text).map_err(|e| e.to_string())?;
    apply(Path::new("/"), &serde_json::from_str(&text).map_err(|e| e.to_string())?)
}

fn copy(from: &Path, to: &Path) -> std::io::Result<()> {
    std::fs::create_dir_all(to)?;
    for e in std::fs::read_dir(from)?.flatten() {
        let (a, b) = (e.path(), to.join(e.file_name()));
        if a.is_dir() { copy(&a, &b)? } else { std::fs::copy(&a, &b).map(|_| ())? }
    }
    Ok(())
}

/// The login screen in a window, from a copy with the new options.
pub fn preview(root: &Path, l: &Login, ear: &dyn Ear) -> Result<(), String> {
    if !plain(&l.theme) {
        return Err("choose a design first".into());
    }
    let cache = std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".cache/den/login")).ok_or("there is no home")?;
    let to = cache.join(&l.theme);
    copy(&login_dir(root, &l.theme), &to).map_err(|e| format!("{}: {e}", l.theme))?;
    std::fs::write(to.join("theme.conf.user"), user_conf(&l.known())?).map_err(|e| e.to_string())?;
    let mut child = Command::new("sddm-greeter-qt6").args(["--test-mode", "--theme"]).arg(&to).env("QML_XHR_ALLOW_FILE_READ", "1").stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(|e| format!("sddm-greeter-qt6: {e}"))?;
    let end = loop {
        if let Some(end) = child.try_wait().map_err(|e| e.to_string())? {
            break end;
        }
        if ear.off() {
            let _ = child.kill();
            let _ = child.wait();
            return Err(STOPPED.into());
        }
        std::thread::sleep(Duration::from_millis(100));
    };
    if end.success() || end.code().is_none() { Ok(()) } else { Err("the preview ended with an error".into()) }
}

fn plain(name: &str) -> bool {
    !name.is_empty() && name.len() <= 80 && !name.starts_with(['.', '-']) && name.bytes().all(|b| b.is_ascii_alphanumeric() || b"-_.".contains(&b))
}

fn names(dir: &Path, has: impl Fn(&Path, &str) -> bool) -> Vec<String> {
    let mut all: Vec<String> = std::fs::read_dir(dir).into_iter().flatten().flatten().filter_map(|e| e.file_name().into_string().ok()).filter(|n| plain(n) && has(&dir.join(n), n)).collect();
    all.sort();
    all
}

pub fn logins(root: &Path) -> Vec<String> {
    names(&root.join(LOGINS), |d, _| d.join("Main.qml").is_file())
}

pub fn splashes(root: &Path) -> Vec<String> {
    names(&root.join(SPLASHES), |d, n| d.join(format!("{n}.plymouth")).is_file())
}

pub fn menus(root: &Path) -> Vec<String> {
    names(&root.join(MENUS), |d, _| d.join("theme.txt").is_file())
}

pub fn login_dir(root: &Path, theme: &str) -> PathBuf {
    root.join(LOGINS).join(theme)
}

fn ini(text: &str) -> BTreeMap<String, String> {
    text.lines().filter(|l| !l.trim_start().starts_with(['#', ';', '['])).filter_map(|l| l.split_once('=')).map(|(k, v)| (k.trim().to_owned(), v.trim().trim_matches(['"', '\'']).to_owned())).collect()
}

/// A design's options: its own, with the user's over them.
pub fn options(dir: &Path) -> BTreeMap<String, String> {
    let read = |f: &str| ini(&std::fs::read_to_string(dir.join(f)).unwrap_or_default());
    let mut all = read("theme.conf");
    all.extend(read("theme.conf.user"));
    all
}

/// What is in force now.
pub fn now(root: &Path) -> (Login, String, Menu) {
    let read = |f: &str| std::fs::read_to_string(root.join(f)).unwrap_or_default();
    let mut confs: Vec<PathBuf> = std::fs::read_dir(root.join("etc/sddm.conf.d")).into_iter().flatten().flatten().map(|e| e.path()).filter(|p| p.extension().is_some_and(|e| e == "conf")).collect();
    confs.sort();
    confs.push(root.join("etc/sddm.conf")); // the last word
    let theme = confs.iter().filter_map(|p| ini(&std::fs::read_to_string(p).ok()?).remove("Current")).last().unwrap_or_default();
    let grub = ini(&read(MENU_FILE));
    let menu = grub.get("GRUB_THEME").and_then(|t| Path::new(t).parent()?.file_name()?.to_str().map(str::to_owned)).unwrap_or_default();
    let options = if plain(&theme) { options(&login_dir(root, &theme)) } else { BTreeMap::new() };
    (Login { theme, options }, ini(&read(SPLASH_FILE)).remove("Theme").unwrap_or_default(), Menu { theme: menu, seconds: grub.get("GRUB_TIMEOUT").and_then(|t| t.parse().ok()).unwrap_or(5) })
}

fn fits(key: &str, v: &str) -> bool {
    match key {
        "clock24" | "reducedMotion" | "ambient" | "showBattery" => v == "true" || v == "false",
        "effects" => ["high", "low", "off"].contains(&v),
        "preferredSession" => v.is_empty() || plain(v),
        k => COLORS.iter().any(|c| c.0 == k) && crate::theme::is_color(v),
    }
}

/// The text of `theme.conf.user`.
pub fn user_conf(options: &BTreeMap<String, String>) -> Result<String, String> {
    let mut out = String::from("# Written by Den.\n[General]\n");
    for (k, v) in options {
        if !fits(k, v) {
            return Err(format!("{k} can't be '{v}'"));
        }
        out += &format!("{k}={v}\n");
    }
    Ok(out)
}

/// Put `key=value` in place of the line that has it, or at the end.
fn put(text: &str, key: &str, value: &str) -> String {
    let line = format!("{key}={value}");
    let mut found = false;
    let mut out: Vec<String> = text.lines().map(|l| if l.split_once('=').is_some_and(|(k, _)| k.trim() == key) { found = true; line.clone() } else { l.to_owned() }).collect();
    if !found {
        out.push(line);
    }
    out.join("\n") + "\n"
}

/// Plymouth's file with another theme, and everything else that stands there.
fn with_splash(old: &str, theme: &str) -> String {
    if old.lines().any(|l| l.split_once('=').is_some_and(|(k, _)| k.trim() == "Theme")) {
        return put(old, "Theme", theme);
    }
    let mut out: Vec<String> = old.lines().map(str::to_owned).collect();
    let at = out.iter().position(|l| l.trim() == "[Daemon]").unwrap_or_else(|| {
        out.push("[Daemon]".into());
        out.len() - 1
    });
    out.insert(at + 1, format!("Theme={theme}"));
    out.join("\n") + "\n"
}

fn run(program: &str, args: &[&str]) -> Result<(), String> {
    let out = Command::new(program).args(args).env("PATH", "/usr/bin").output().map_err(|e| format!("{program}: {e}"))?;
    if out.status.success() {
        return Ok(());
    }
    let text = String::from_utf8_lossy(&out.stderr).into_owned() + &String::from_utf8_lossy(&out.stdout);
    Err(format!("{program}: {}", text.lines().rfind(|l| !l.trim().is_empty()).unwrap_or("it failed")))
}

/// Do it. `root` is `/` except in tests, where nothing is run.
pub fn apply(root: &Path, w: &Wish) -> Result<(), String> {
    let real = root == Path::new("/");
    let stamp = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_secs());
    let safe = root.join(format!("var/backups/den/{stamp}"));
    // Keep what was there. A copy that fails stops everything.
    let write = |file: PathBuf, text: &str| -> Result<(), String> {
        let fail = |e: std::io::Error| format!("{}: {e}", file.display());
        if file.exists() {
            let to = safe.join(file.strip_prefix(root).unwrap_or(&file));
            std::fs::create_dir_all(to.parent().unwrap_or(&safe)).map_err(fail)?;
            std::fs::copy(&file, to).map_err(fail)?;
        }
        std::fs::create_dir_all(file.parent().unwrap_or(root)).map_err(fail)?;
        crate::desktop::write(&file, text.as_bytes()).map_err(fail)?;
        // The login screen runs as somebody else, and must be able to read it.
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(&file, std::fs::Permissions::from_mode(0o644)).map_err(fail)
    };
    // Look at all of it before anything is touched.
    if let Some(l) = &w.login {
        if !logins(root).contains(&l.theme) {
            return Err(format!("there is no login design '{}'", l.theme));
        }
        user_conf(&l.options)?;
    }
    if let Some(s) = w.splash.as_ref().filter(|s| !splashes(root).contains(s)) {
        return Err(format!("there is no start picture '{s}'"));
    }
    if let Some(m) = &w.menu {
        if !m.theme.is_empty() && !menus(root).contains(&m.theme) {
            return Err(format!("there is no boot menu design '{}'", m.theme));
        }
        if !(1..=60).contains(&m.seconds) {
            return Err("the boot menu waits from 1 to 60 seconds".into());
        }
    }
    if let Some(l) = &w.login {
        if !l.options.is_empty() {
            write(login_dir(root, &l.theme).join("theme.conf.user"), &user_conf(&l.options)?)?;
        }
        write(root.join(OURS), &format!("# Written by Den. Without this file the design from before is back.\n[Theme]\nCurrent={}\n", l.theme))?;
    }
    if let Some(m) = &w.menu {
        let file = root.join(MENU_FILE);
        let old = std::fs::read_to_string(&file).map_err(|e| format!("{}: {e}", file.display()))?;
        let mut new = put(&old, "GRUB_TIMEOUT", &m.seconds.to_string());
        if !m.theme.is_empty() {
            new = put(&new, "GRUB_THEME", &format!("/boot/grub/themes/{}/theme.txt", m.theme));
        }
        write(file.clone(), &new)?;
        if real {
            // Made beside the one in use and looked at first: a broken menu
            // would keep the computer from starting.
            let (cfg, fresh) = ("/boot/grub/grub.cfg", "/boot/grub/grub.cfg.den");
            let made = run("grub-mkconfig", &["-o", fresh]).and_then(|()| run("grub-script-check", &[fresh])).and_then(|()| {
                let entries = |f: &str| std::fs::read_to_string(f).map(|t| t.matches("menuentry ").count()).map_err(|e| format!("{f}: {e}"));
                if entries(fresh)? == 0 { return Err("the new boot menu would be empty".into()) }
                std::fs::create_dir_all(&safe).and_then(|()| std::fs::copy(cfg, safe.join("grub.cfg"))).and_then(|_| std::fs::rename(fresh, cfg)).map_err(|e| format!("{cfg}: {e}"))
            });
            if let Err(e) = made {
                let _ = std::fs::remove_file(fresh);
                write(file, &old)?;
                return Err(format!("the boot menu stays as it was: {e}"));
            }
        }
    }
    if let Some(s) = &w.splash {
        let file = root.join(SPLASH_FILE);
        let old = std::fs::read_to_string(&file).unwrap_or_default();
        let new = with_splash(&old, s);
        write(file.clone(), &new)?;
        if real && let Err(e) = run("mkinitcpio", &["-P"]) {
            write(file, &old)?;
            return Err(format!("the start picture stays as it was, but look at this before you restart: {e}"));
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_start_picture_leaves_the_rest_of_the_file() {
        assert_eq!(with_splash("", "fox"), "[Daemon]\nTheme=fox\n");
        assert_eq!(with_splash("[Daemon]\nShowDelay=0\n", "fox"), "[Daemon]\nTheme=fox\nShowDelay=0\n");
        assert_eq!(with_splash("# mine\n[Daemon]\nTheme = bgrt\nShowDelay=5\n", "fox"), "# mine\n[Daemon]\nTheme=fox\nShowDelay=5\n");
    }

    #[test]
    fn a_design_and_its_colours() {
        let root = std::env::temp_dir().join(format!("den-dress-{}", std::process::id()));
        let dir = login_dir(&root, "one");
        std::fs::create_dir_all(dir.join("preview")).unwrap();
        for (f, t) in [("Main.qml", ""), ("metadata.desktop", "[SddmGreeterTheme]\nName=One\nScreenshot=preview/one.png\n"), ("preview/one.png", "x"), ("theme.conf", "[General]\naccent=#112233\neffects=high\nfont=X\n"), ("theme.conf.user", "[General]\naccent=#445566\n")] {
            std::fs::write(dir.join(f), t).unwrap();
        }
        let mut l = Login::of(&root, "one");
        assert_eq!((l.is_known(), l.options["accent"].as_str(), picture(&dir)), (true, "#445566", Some(dir.join("preview/one.png"))));
        l.dress(&root, Some(&[("accent".to_owned(), "#ffffff".to_owned())].into()));
        assert_eq!(l.options["accent"], "#ffffff");
        l.dress(&root, None);
        assert_eq!(l.options["accent"], "#112233", "the design's own, not what was chosen before");
        l.set("clock24", &json!(true)).unwrap();
        assert!(l.set("effects", &json!("much")).is_err() && l.set("font", &json!("x")).is_err());
        assert_eq!((l.value("clock24"), l.value("effects")), (json!(true), json!("high")));
        assert_eq!(l.known().keys().collect::<Vec<_>>(), ["accent", "clock24", "effects"], "nothing that Den does not know");
        std::fs::write(dir.join("metadata.desktop"), "Screenshot=../../../secret\n").unwrap();
        assert_eq!(picture(&dir), None);
        std::fs::remove_dir_all(&root).unwrap();
    }

    #[test]
    fn changes_only_what_was_asked() {
        let root = std::env::temp_dir().join(format!("den-greet-{}", std::process::id()));
        let put_file = |f: &str, t: &str| {
            std::fs::create_dir_all(root.join(f).parent().unwrap()).unwrap();
            std::fs::write(root.join(f), t).unwrap();
        };
        put_file("etc/sddm.conf.d/10-a.conf", "[General]\nDisplayServer=wayland\n[Theme]\nCurrent=one\n");
        put_file("usr/share/sddm/themes/one/Main.qml", "");
        put_file("usr/share/sddm/themes/one/theme.conf", "[General]\naccent=#112233\n# clock24=no\nclock24=true\n");
        put_file("usr/share/sddm/themes/two/Main.qml", "");
        put_file("usr/share/plymouth/themes/fox/fox.plymouth", "");
        put_file("etc/plymouth/plymouthd.conf", "[Daemon]\nTheme=old\n# Theme=fade\n");
        put_file("boot/grub/themes/neon/theme.txt", "");
        put_file("etc/default/grub", "GRUB_TIMEOUT='5'\nGRUB_CMDLINE_LINUX=\"a=b c\"\nGRUB_THEME='/boot/grub/themes/old/theme.txt'\n");
        let (l, s, m) = now(&root);
        assert_eq!((l.theme.as_str(), l.options["accent"].as_str(), s.as_str(), m.theme.as_str(), m.seconds), ("one", "#112233", "old", "old", 5));

        let login = |theme: &str, k: &str, v: &str| Wish { login: Some(Login { theme: theme.into(), options: [(k.to_owned(), v.to_owned())].into() }), ..Default::default() };
        for bad in [login("../../etc", "clock24", "true"), login("one", "clock24", "true\n[X]"), login("one", "command", "x"), login("one", "accent", "red"), Wish { splash: Some("nope".into()), ..Default::default() }, Wish { menu: Some(Menu { theme: "neon".into(), seconds: 0 }), ..Default::default() }] {
            assert!(apply(&root, &bad).is_err(), "{bad:?}");
        }
        assert!(!root.join("var/backups").exists() && !root.join(OURS).exists(), "refused before anything was touched");

        let mut w = login("one", "clock24", "false");
        (w.splash, w.menu) = (Some("fox".into()), Some(Menu { theme: "neon".into(), seconds: 3 }));
        apply(&root, &w).unwrap();
        let (l, s, m) = now(&root);
        assert_eq!((l.options["clock24"].as_str(), l.options["accent"].as_str(), s.as_str(), m), ("false", "#112233", "fox", w.menu.clone().unwrap()));
        assert!(std::fs::read_to_string(root.join("etc/default/grub")).unwrap().contains("GRUB_CMDLINE_LINUX=\"a=b c\"\n"));
        apply(&root, &Wish { login: Some(Login { theme: "two".into(), options: BTreeMap::new() }), ..Default::default() }).unwrap();
        assert_eq!(now(&root).0.theme, "two");
        assert!(std::fs::read_dir(root.join("var/backups/den")).unwrap().count() >= 1);
        std::fs::remove_dir_all(&root).unwrap();
    }
}
