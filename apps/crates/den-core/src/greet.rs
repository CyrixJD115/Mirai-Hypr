//! The login screen, the picture while starting, and the boot menu. These
//! belong to the system: [`apply`] runs as root, after a password, and
//! trusts nothing it is told.

use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::process::Command;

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
        let new = if old.lines().any(|l| l.starts_with("Theme=")) { put(&old, "Theme", s) } else { format!("[Daemon]\nTheme={s}\n") };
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
