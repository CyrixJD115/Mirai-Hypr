//! Hyprland plugins: small libraries that Hyprland loads into itself. Each
//! only works with the Hyprland it was built for, so a note beside it says
//! which one that was. They come with FurArchy, from the user's own folder,
//! or from the net, as `hyprpm` knows them.

use crate::settings::desk::plugin_dir;
use crate::settings::widgets::Opt;
use crate::settings::Kind;
use crate::job::{self, Ear, Nobody};
use crate::settings::Store;
use crate::{desktop, hypr};
use serde::Serialize;
use serde_json::{Value, json};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Duration, Instant, SystemTime};

#[derive(Clone, Copy, PartialEq, Debug, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum From {
    FurArchy,
    You,
    Net,
}

#[derive(Clone, PartialEq, Debug, Serialize)]
pub struct Plugin {
    pub name: String,
    pub title: String,
    pub help: String,
    pub from: From,
    /// Where it can be built from.
    pub source: PathBuf,
    /// The Hyprland it was built for, if it was.
    pub built_for: Option<String>,
    /// Built for the Hyprland that runs.
    pub fits: bool,
    /// The source changed since.
    pub stale: bool,
    /// Hyprland ended soon after loading it, so it is left out.
    pub held: bool,
    /// How to make it, and what comes out; `None` is our own way with cmake.
    #[serde(skip)]
    make: Option<(Vec<String>, PathBuf)>,
}

pub struct Offer {
    pub url: &'static str,
    pub name: &'static str,
    pub title: &'static str,
    pub help: &'static str,
}

/// Known to be looked after, and to say which of their versions fits.
pub const OFFERS: [Offer; 6] = [
    Offer { url: "https://github.com/virtcode/hypr-dynamic-cursors", name: "dynamic-cursors", title: "Living cursor", help: "The cursor tilts, turns or stretches as it moves; shake it and it grows" },
    Offer { url: "https://github.com/hyprwm/hyprland-plugins", name: "hyprfocus", title: "Focus flash", help: "A window flashes, shrinks or slides when it gets the focus" },
    Offer { url: "https://github.com/hyprwm/hyprland-plugins", name: "hyprbars", title: "Title bars", help: "A bar with a title on every window" },
    Offer { url: "https://github.com/hyprwm/hyprland-plugins", name: "borders-plus-plus", title: "More borders", help: "Extra borders round windows" },
    Offer { url: "https://github.com/micha4w/Hypr-DarkWindow", name: "Hypr-DarkWindow", title: "Window shaders", help: "Invert, tint or key out the colours of chosen windows" },
    Offer { url: "https://github.com/outfoxxed/hy3", name: "hy3", title: "hy3", help: "Tiling by hand, as in i3 and Sway" },
];

fn built_in() -> PathBuf {
    let shipped = crate::shell_dir().with_file_name("plugins");
    if shipped.is_dir() {
        return shipped;
    }
    let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../plugins");
    dir.canonicalize().unwrap_or(dir)
}

pub fn own_dir() -> PathBuf {
    crate::config_dir().join("furarchy/hypr-plugins")
}

fn net_dir() -> PathBuf {
    plugin_dir().join("src")
}

pub fn is_name(n: &str) -> bool {
    !n.is_empty() && n.len() <= 60 && !n.starts_with(['-', '.']) && n.bytes().all(|b| b.is_ascii_alphanumeric() || b"-_".contains(&b))
}

fn running() -> Result<(String, String), String> {
    let v = hypr::json("version")?;
    let text = |k: &str| v[k].as_str().unwrap_or_default().to_owned();
    Ok((text("version"), text("commit")))
}

/// When the Hyprland that runs was made. A package can come again under the
/// same version, so what was made before it is for another Hyprland.
fn hyprland_built() -> Option<SystemTime> {
    let exe = folders(Path::new("/proc")).into_iter().find_map(|p| std::fs::read_link(p.join("exe")).ok().filter(|e| e.file_name().is_some_and(|f| f.to_string_lossy().starts_with("Hyprland"))))?;
    let at = PathBuf::from(exe.to_string_lossy().trim_end_matches(" (deleted)"));
    std::fs::metadata(at).ok()?.modified().ok()
}

/// Where a build leaves the library, before it is copied beside the others.
fn library_in(p: &Plugin) -> Option<PathBuf> {
    if let Some((_, output)) = &p.make {
        return Some(p.source.join(output)).filter(|f| f.is_file());
    }
    let work = p.source.join("build");
    [format!("furarchy-{}.so", p.name), format!("lib{}.so", p.name), format!("{}.so", p.name)].iter().map(|f| work.join(f)).find(|f| f.is_file())
}

/// When it was last made, where it was made. The copy beside the others is
/// made again with every try, and says nothing about what is in it.
fn made(p: &Plugin) -> Option<SystemTime> {
    std::fs::metadata(library_in(p)?).ok()?.modified().ok()
}

/// Make every C++ source newer than `before`, so that whatever reads the dates
/// makes every object again. Only those older than that; the rest keep their turn.
fn touch_sources(at: &Path, before: SystemTime) {
    let now = SystemTime::now();
    let mut stack = vec![at.to_path_buf()];
    while let Some(dir) = stack.pop() {
        for e in std::fs::read_dir(&dir).into_iter().flatten().flatten() {
            let p = e.path();
            let Ok(kind) = e.file_type() else { continue };
            if kind.is_dir() {
                if p.file_name().is_some_and(|n| n != ".git") {
                    stack.push(p);
                }
            } else if kind.is_file() && matches!(p.extension().and_then(|x| x.to_str()), Some("c" | "cc" | "cpp" | "cxx")) {
                if std::fs::metadata(&p).and_then(|m| m.modified()).is_ok_and(|t| t < before) {
                    if let Ok(f) = std::fs::File::options().write(true).open(&p) {
                        let _ = f.set_modified(now);
                    }
                }
            }
        }
    }
}

fn folders(at: &Path) -> Vec<PathBuf> {
    let mut all: Vec<PathBuf> = std::fs::read_dir(at).into_iter().flatten().flatten().map(|e| e.path()).filter(|p| p.is_dir()).collect();
    all.sort();
    all
}

/// The plugins that a downloaded folder has, by its `hyprpm.toml`.
fn offered(repo: &Path) -> Vec<Plugin> {
    let Some(t) = std::fs::read_to_string(repo.join("hyprpm.toml")).ok().and_then(|t| t.parse::<toml::Table>().ok()) else { return vec![] };
    t.iter()
        .filter(|(name, v)| *name != "repository" && is_name(name) && v.is_table())
        .filter_map(|(name, v)| {
            let output = PathBuf::from(v.get("output")?.as_str()?);
            if output.is_absolute() || output.components().any(|c| c.as_os_str() == "..") {
                return None;
            }
            let steps = v.get("build")?.as_array()?.iter().filter_map(|s| s.as_str().map(str::to_owned)).collect();
            let known = OFFERS.iter().find(|o| o.name == name);
            let help = known.map_or_else(|| v.get("description").and_then(toml::Value::as_str).unwrap_or_default().to_owned(), |o| o.help.into());
            Some(Plugin { name: name.clone(), title: known.map_or(name.as_str(), |o| o.title).into(), help, from: From::Net, source: repo.to_owned(), built_for: None, fits: false, stale: false, held: false, make: Some((steps, output)) })
        })
        .collect()
}

pub fn list() -> Vec<Plugin> {
    let now = running().ok().map(|v| v.0);
    let me = std::env::var("HYPRLAND_INSTANCE_SIGNATURE").unwrap_or_default();
    let ours = |dir: PathBuf, from: From| {
        folders(&dir).into_iter().filter(|p| p.join("CMakeLists.txt").is_file()).filter_map(move |source| {
            let name = source.file_name()?.to_str().filter(|n| is_name(n))?.to_owned();
            let about = std::fs::read(source.join("plugin.json")).ok().and_then(|t| serde_json::from_slice::<Value>(&t).ok()).unwrap_or_default();
            let text = |k: &str, or: &str| about[k].as_str().unwrap_or(or).to_owned();
            Some(Plugin { title: text("title", &name), help: text("help", ""), name, from, source, built_for: None, fits: false, stale: false, held: false, make: None })
        })
    };
    let mut all: Vec<Plugin> = ours(built_in(), From::FurArchy).chain(ours(own_dir(), From::You)).collect();
    // From the net only what was built once: a folder can hold many.
    all.extend(folders(&net_dir()).iter().flat_map(|r| offered(r)).filter(|p| plugin_dir().join(format!("{}.so", p.name)).is_file()));
    let mut seen = vec![];
    all.retain(|p| !seen.contains(&p.name) && { seen.push(p.name.clone()); true });
    let hyprland = hyprland_built();
    for p in &mut all {
        let beside = |end: &str| std::fs::read_to_string(plugin_dir().join(format!("{}.{end}", p.name))).ok().map(|t| t.trim().to_owned());
        p.built_for = beside("for");
        // Also for another Hyprland when it is older than the one that runs: a package can come again under the same version.
        p.fits = p.built_for.is_some() && p.built_for == now && hyprland.is_none_or(|h| made(p).is_some_and(|m| m >= h));
        // Ours grow with FurArchy: a build older than its source is made again.
        let when = |f: PathBuf| f.metadata().and_then(|m| m.modified()).ok();
        let newest = std::fs::read_dir(&p.source).into_iter().flatten().flatten().map(|e| e.path()).filter(|f| f.is_file()).filter_map(when).max();
        p.stale = p.fits && p.from == From::FurArchy && newest > when(library(&p.name));
        p.held = beside("trying").is_some_and(|who| who != me);
    }
    all
}

pub fn find(name: &str) -> Result<Plugin, String> {
    list().into_iter().find(|p| p.name == name).ok_or_else(|| format!("there is no plugin '{name}'"))
}

/// The line of a compiler's output that says most.
fn trouble(text: &str) -> String {
    let line = text.lines().find(|l| l.contains("error")).or(text.lines().rfind(|l| !l.trim().is_empty())).unwrap_or("no reason given");
    line.trim().chars().take(300).collect()
}

/// Build it for the Hyprland that runs now, and let it prove itself if it is not ours. Takes a while.
pub fn build(name: &str) -> Result<(), String> {
    build_heard(name, &Nobody)
}

pub fn build_heard(name: &str, ear: &dyn Ear) -> Result<(), String> {
    let p = find(name)?;
    make(&p, ear)?;
    if p.from == From::FurArchy { Ok(()) } else { attempt_heard(name, ear) }
}

/// The same, and it proves itself also when it is ours.
pub fn build_and_try(name: &str) -> Result<(), String> {
    make(&find(name)?, &Nobody)?;
    attempt(name)
}

/// The slow half of [`switch`]: build it if it must be.
pub fn ready(name: &str, on: bool) -> Result<(), String> {
    ready_heard(name, on, &Nobody)
}

pub fn ready_heard(name: &str, on: bool, ear: &dyn Ear) -> Result<(), String> {
    let p = find(name)?;
    if on && (!p.fits || p.held || p.stale) { build_heard(name, ear) } else { Ok(()) }
}

pub fn switch(s: &mut Store, name: &str, on: bool) -> Result<(), String> {
    ready(name, on)?;
    s.learn_plugins();
    s.set_plugin(name, on)
}

fn make(p: &Plugin, ear: &dyn Ear) -> Result<(), String> {
    ear.now("Building it for your Hyprland");
    let name = &p.name;
    let (version, _) = running()?;
    let hyprland = hyprland_built();
    let go = |c: &mut Command| job::run(c, ear).and_then(|(good, said)| if good { Ok(()) } else { Err(format!("{name} does not build with this Hyprland: {}", trouble(&said))) });
    if let Some((steps, _)) = &p.make {
        // Their make rarely looks at the headers, so after an upgrade it would keep every object made for the Hyprland before.
        if let Some(h) = hyprland {
            touch_sources(&p.source, h);
        }
        for step in steps {
            // Somebody else's commands: without the net and without the home.
            let at = p.source.to_string_lossy().into_owned();
            let home = std::env::var("HOME").unwrap_or_else(|_| "/root".into());
            let mut c = Command::new("bwrap");
            c.args(["--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--tmpfs", "/tmp", "--tmpfs", &home, "--tmpfs", "/run", "--bind", &at, &at, "--unshare-net", "--unshare-pid", "--die-with-parent", "--chdir", &at, "bash", "-c", step]);
            go(&mut c)?;
        }
    } else {
        let work = p.source.join("build");
        let (from, to) = (p.source.to_string_lossy().into_owned(), work.to_string_lossy().into_owned());
        for args in [&["-S", &from, "-B", &to, "-DCMAKE_BUILD_TYPE=Release"][..], &["--build", &to, "-j", "4"][..]] {
            go(Command::new("cmake").args(args))?;
        }
    }
    let library = library_in(p).ok_or("the build made no library")?;
    // One that kept a library from before the Hyprland that runs made nothing for it, whatever it said.
    if let (Some(h), Some(m)) = (hyprland, made(p)) {
        if m < h {
            return Err(format!("{name} was not made again: {} is from before the Hyprland that runs", library.display()));
        }
    }
    // A new file each time: Hyprland may still be using the old one, and
    // writing into that would crash it.
    let keep = |end: &str, data: &[u8]| desktop::write(&plugin_dir().join(format!("{name}.{end}")), data).map_err(|e| format!("{name}: {e}"));
    let new = std::fs::read(library).map_err(|e| e.to_string())?;
    let stamp = format!("-{}", std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |t| t.as_secs()));
    desktop::write(&plugin_dir().join(format!("{name}{stamp}.so")), &new).map_err(|e| format!("{name}: {e}"))?;
    keep("so", &new)?;
    keep("now", stamp.as_bytes())?;
    keep("for", version.as_bytes())?;
    keep("options", &serde_json::to_vec_pretty(&options(&p.source, name)).expect("plain data"))?;
    // Until it has proved itself it counts as one that took a Hyprland along: den.lua leaves it out, and the
    // switch builds and tries it again.
    if p.from == From::FurArchy { let _ = std::fs::remove_file(trying(name)); } else { keep("trying", UNTRIED.as_bytes())?; }
    Ok(())
}

/// Stands where den.lua notes which Hyprland is trying a plugin.
const UNTRIED: &str = "untried";

fn trying(name: &str) -> PathBuf {
    plugin_dir().join(format!("{name}.trying"))
}

/// How it stands with the window effects, for people, and whether they need a build.
pub fn effects(vortex: Option<&Plugin>, on: bool, busy: bool) -> (&'static str, bool) {
    let build = vortex.is_some_and(|p| p.stale || !p.fits || p.held);
    let says = if busy {
        "Building Vortex for your version of Hyprland\u{2026}"
    } else if vortex.is_some_and(|p| p.held) {
        "Vortex was paused after Hyprland exited. Rebuild it before using effects."
    } else if build && on {
        "Build the current version of Vortex to use all the available effects."
    } else if on {
        "Choose separate opening and closing effects. Use Hologram for shell panels."
    } else {
        "Enable Vortex to choose opening and closing effects for your windows."
    };
    (says, build)
}

/// The file that was built last.
pub fn library(name: &str) -> PathBuf {
    let now = std::fs::read_to_string(plugin_dir().join(format!("{name}.now"))).unwrap_or_default();
    plugin_dir().join(format!("{name}{}.so", now.trim()))
}

/// Every file of a plugin that Hyprland may have loaded.
fn builds(name: &str) -> Vec<PathBuf> {
    let ours = |f: &str| f.strip_prefix(name).and_then(|f| f.strip_suffix(".so")).is_some_and(|m| m.is_empty() || m.strip_prefix('-').is_some_and(|n| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit())));
    std::fs::read_dir(plugin_dir()).into_iter().flatten().flatten().map(|e| e.path()).filter(|p| p.file_name().and_then(|f| f.to_str()).is_some_and(ours)).collect()
}

/// Take it out of Hyprland, whichever build it is. Says whether it was in.
pub fn unload(name: &str) -> bool {
    builds(name).iter().filter(|p| hypr::request(&format!("plugin unload {}", p.display())).is_ok_and(|a| a.trim() == "ok")).count() > 0
}

/// If Hyprland has it loaded, load what was built last instead; and read the
/// config again either way, as a build has a name of its own that den.lua gives.
pub fn renew(name: &str) {
    if unload(name) {
        // Hyprland does not load by itself what it was told to unload.
        let _ = hypr::request(&format!("plugin load {}", library(name).display()));
    }
    // One that never loaded is only tried as Hyprland reads den.lua again.
    let _ = hypr::request("reload");
    let (now, plain) = (library(name), plugin_dir().join(format!("{name}.so")));
    builds(name).into_iter().filter(|p| *p != now && *p != plain).for_each(|p| { let _ = std::fs::remove_file(p); });
}

fn git(at: &Path, args: &[&str], ear: &dyn Ear) -> Result<(), String> {
    let mut c = Command::new("git");
    c.args(["-c", "core.hooksPath=/dev/null", "-c", "protocol.allow=never", "-c", "protocol.https.allow=always"]);
    let (good, said) = job::run(c.arg("-C").arg(at).args(args).env("GIT_TERMINAL_PROMPT", "0"), ear)?;
    if good { Ok(()) } else { Err(format!("git: {}", trouble(&said))) }
}

/// `https://host/who/what`, and `who-what` for a folder.
pub fn address(url: &str) -> Result<(String, String), String> {
    let url = url.trim().trim_end_matches('/').trim_end_matches(".git");
    let rest = url.strip_prefix("https://").ok_or("the address must begin with https://")?;
    let parts: Vec<&str> = rest.split('/').collect();
    let sound = |p: &&str| !p.is_empty() && !p.starts_with(['.', '-']) && p.bytes().all(|b| b.is_ascii_alphanumeric() || b"-_.".contains(&b));
    if parts.len() < 3 || !parts.iter().all(sound) {
        return Err("that is not the address of a project; it looks like https://github.com/who/what".into());
    }
    Ok((url.to_owned(), parts[1..].join("-").to_lowercase()))
}

/// Download a project into a folder of its own.
pub fn fetch(url: &str, to: &Path, ear: &dyn Ear) -> Result<(), String> {
    ear.now("Downloading it");
    std::fs::create_dir_all(to).map_err(|e| format!("{}: {e}", to.display()))?;
    if !to.join(".git").exists() {
        git(to, &["init", "-q"], ear)?;
        git(to, &["remote", "add", "origin", url], ear)?;
    }
    git(to, &["fetch", "--progress", "--tags", "origin", "HEAD"], ear)?;
    git(to, &["checkout", "-q", "--force", "FETCH_HEAD"], ear)
}

/// What the project says fits this Hyprland.
fn pinned(repo: &Path, commit: &str) -> Option<String> {
    let t = std::fs::read_to_string(repo.join("hyprpm.toml")).ok()?.parse::<toml::Table>().ok()?;
    let pins = t.get("repository")?.get("commit_pins")?.as_array()?.clone();
    pins.iter().find(|p| p.get(0).and_then(toml::Value::as_str) == Some(commit))?.get(1)?.as_str().filter(|c| c.len() >= 7 && c.bytes().all(|b| b.is_ascii_hexdigit())).map(str::to_owned)
}

/// Download, build and try out a plugin. Does not switch it on.
pub fn install(url: &str, name: &str) -> Result<String, String> {
    install_heard(url, name, &Nobody)
}

pub fn install_heard(url: &str, name: &str, ear: &dyn Ear) -> Result<String, String> {
    let (url, folder) = address(url)?;
    let repo = net_dir().join(folder);
    fetch(&url, &repo, ear)?;
    let (_, commit) = running()?;
    if let Some(fits) = pinned(&repo, &commit) {
        git(&repo, &["checkout", "-q", "--force", &fits], ear)?;
    }
    git(&repo, &["submodule", "update", "--progress", "--init", "--recursive"], ear)?;
    let all = offered(&repo);
    let names: Vec<&str> = all.iter().map(|p| p.name.as_str()).collect();
    let p = match (name, &all[..]) {
        ("", [one]) => one,
        ("", []) => return Err("there is no Hyprland plugin in it".into()),
        ("", _) => return Err(format!("it has several; say which: {}", names.join(", "))),
        _ => all.iter().find(|p| p.name == name).ok_or_else(|| format!("it has no '{name}'; there are: {}", names.join(", ")))?,
    };
    if list().iter().any(|o| o.name == p.name && o.source != p.source) {
        return Err(format!("there is already another plugin called {}", p.name));
    }
    make(p, ear)?;
    if let Err(e) = attempt_heard(&p.name, ear) {
        forget(&p.name);
        return Err(e);
    }
    Ok(p.name.clone())
}

fn forget(name: &str) {
    builds(name).into_iter().for_each(|p| { let _ = std::fs::remove_file(p); });
    for end in ["for", "options", "trying", "now"] {
        let _ = std::fs::remove_file(plugin_dir().join(format!("{name}.{end}")));
    }
}

/// Take away one that came from the net.
pub fn remove(name: &str) -> Result<(), String> {
    let p = find(name)?;
    if p.from != From::Net {
        return Err(format!("{name} is not from the net; its source is in {}", p.source.display()));
    }
    unload(name);
    forget(name);
    if !list().iter().any(|o| o.source == p.source) && p.source.starts_with(net_dir()) {
        std::fs::remove_dir_all(&p.source).map_err(|e| format!("{}: {e}", p.source.display()))?;
    }
    Ok(())
}

/// Load it into a second Hyprland, in a window, and see whether that lives.
pub fn attempt(name: &str) -> Result<(), String> {
    attempt_heard(name, &Nobody)
}

pub fn attempt_heard(name: &str, ear: &dyn Ear) -> Result<(), String> {
    ear.now("Trying it in a second Hyprland, in a window");
    let so = library(name);
    let lua = format!("hl.monitor({{ output = \"\", mode = \"1000x620@60\", position = \"0x0\", scale = 1 }})\nhl.config({{ misc = {{ disable_hyprland_logo = true }} }})\nhl.plugin.load({})\n", hypr::quote(&so.to_string_lossy()));
    let config = std::env::temp_dir().join(format!("den-try-{}.lua", std::process::id()));
    std::fs::write(&config, lua).map_err(|e| e.to_string())?;
    let quiet = std::process::Stdio::null;
    let child = Command::new("Hyprland").arg("--config").arg(&config).env_remove("HYPRLAND_INSTANCE_SIGNATURE").env_remove("DISPLAY").stdin(quiet()).stdout(quiet()).stderr(quiet()).spawn();
    let result = child.map_err(|e| format!("Hyprland: {e}")).and_then(|mut child| {
        let answer = watch(&mut child, name, ear);
        let _ = child.kill();
        let _ = child.wait();
        answer
    });
    let _ = std::fs::remove_file(&config);
    if result.is_ok() && std::fs::read_to_string(trying(name)).is_ok_and(|t| t.trim() == UNTRIED) {
        let _ = std::fs::remove_file(trying(name));
    }
    result
}

fn watch(child: &mut std::process::Child, name: &str, ear: &dyn Ear) -> Result<(), String> {
    let since = Instant::now();
    let base = PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR").ok_or("there is no XDG_RUNTIME_DIR")?).join("hypr");
    let mut there: Option<String> = None;
    let (mut opened, mut closed) = (false, false);
    while since.elapsed() < Duration::from_secs(12) {
        std::thread::sleep(Duration::from_millis(100));
        if ear.off() {
            return Err(job::STOPPED.into());
        }
        if child.try_wait().map_err(|e| e.to_string())?.is_some() {
            return Err(format!("{name} makes Hyprland crash, so it stays off"));
        }
        let Some(who) = &there else {
            let mine = |p: &PathBuf| std::fs::read_to_string(p.join("hyprland.lock")).is_ok_and(|t| t.lines().next() == Some(&child.id().to_string()));
            there = folders(&base).into_iter().find(mine).and_then(|p| p.file_name()?.to_str().map(str::to_owned)).filter(|w| hypr::request_to(w, "version").is_ok());
            continue;
        };
        let ask = |t: &str| hypr::request_to(who, t).unwrap_or_default();
        if !opened {
            let errors = ask("configerrors");
            if ask("plugin list").contains("no plugins") {
                return Err(format!("{name} does not load: {}", errors.trim()));
            }
            ask("eval hl.dispatch(hl.dsp.exec_cmd(\"kitty -o confirm_os_window_close=0 sh -c 'sleep 1.5'\"))");
            opened = true;
        } else if !closed {
            closed = ask("j/clients").contains("address");
        } else if !ask("j/clients").contains("address") {
            // One window has come and gone. A moment for what happens after.
            std::thread::sleep(Duration::from_millis(900));
            return if child.try_wait().map_err(|e| e.to_string())?.is_some() { Err(format!("{name} makes Hyprland crash, so it stays off")) } else { Ok(()) };
        }
    }
    if opened { Ok(()) } else { Err("the test window did not start".into()) }
}

// What can be set ------------------------------------------------------------

/// The options of all plugins that were built, by plugin.
pub fn all_options() -> Vec<(String, Vec<Opt>)> {
    let mut all: Vec<(String, Vec<Opt>)> = std::fs::read_dir(plugin_dir())
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|e| {
            let p = e.path();
            let name = p.file_name()?.to_str()?.strip_suffix(".options")?.to_owned();
            Some((name, serde_json::from_slice(&std::fs::read(p).ok()?).ok()?))
        })
        .collect();
    all.sort_by(|a, b| a.0.cmp(&b.0));
    all
}

/// Read them from the plugin's source: plugins say nothing about them later.
fn options(source: &Path, name: &str) -> Vec<Opt> {
    let mut text = String::new();
    let mut todo = vec![Some(source.join(name)).filter(|d| d.is_dir()).unwrap_or_else(|| source.to_owned())];
    while let Some(dir) = todo.pop() {
        for e in std::fs::read_dir(dir).into_iter().flatten().flatten() {
            let p = e.path();
            let file = e.file_name().to_string_lossy().into_owned();
            if e.file_type().is_ok_and(|t| t.is_dir()) {
                if !file.starts_with('.') && file != "build" { todo.push(p) }
            } else if [".cpp", ".hpp", ".h", ".cc"].iter().any(|x| file.ends_with(x)) && text.len() < 4_000_000 {
                text += &std::fs::read_to_string(&p).unwrap_or_default();
                text.push('\n');
            }
        }
    }
    scan(&text)
}

/// The literal that begins here, and what comes after it.
fn literal(t: &str) -> Option<(String, &str)> {
    let mut chars = t.trim_start().strip_prefix('"')?.char_indices();
    let from = t.trim_start().strip_prefix('"')?;
    let mut out = String::new();
    while let Some((i, c)) = chars.next() {
        match c {
            '"' => return Some((out, &from[i + 1..])),
            '\\' => out.push(match chars.next()?.1 { 'n' => ' ', c => c }),
            c => out.push(c),
        }
    }
    None
}

fn scan(text: &str) -> Vec<Opt> {
    let mut all: Vec<Opt> = vec![];
    let mut add = |key: String, kind: &str, help: &str, default: &str, rest: &str| {
        if key.ends_with(':') || !key.starts_with("plugin:") || all.iter().any(|o| o.key == key) || !key.bytes().all(|b| b.is_ascii_alphanumeric() || b":_-.".contains(&b)) {
            return;
        }
        let bare = default.trim().trim_end_matches(['F', 'f']).to_owned();
        let edge = |what: &str| rest.find(what).and_then(|i| rest[i + what.len()..].trim_start_matches([' ', '=']).split([',', '}', ' ', ')']).next()?.trim_end_matches(['F', 'f']).parse::<f64>().ok());
        let number = |whole: bool| {
            let d: f64 = bare.parse().ok()?;
            let (min, max) = (edge(".min").unwrap_or(if d < 0.0 { d * 4.0 } else { 0.0 }), edge(".max").unwrap_or(if d == 0.0 { 100.0 } else { (d.abs() * 5.0).max(10.0) }));
            Some((Kind::Number { min, max, step: if whole { 1.0 } else if max - min > 20.0 { 0.5 } else { 0.05 }, unit: String::new() }, if whole { json!(d as i64) } else { json!(d) }))
        };
        let found = match kind {
            "Bool" => Some((Kind::Switch, json!(bare == "true"))),
            "Int" => number(true),
            "Float" => number(false),
            "Color" => bare.strip_prefix("0x").and_then(|h| u32::from_str_radix(h, 16).ok()).map(|c| (Kind::Color, json!(format!("#{:06X}{:02X}", c & 0x00FF_FFFF, c >> 24)))),
            "String" => literal(default).map(|(d, _)| {
                // "how it moves (tilt, rotate, none)"
                let of: Vec<&str> = help.split_once('(').and_then(|(_, r)| r.split_once(')')).map(|(l, _)| l.split(',').map(str::trim).collect()).unwrap_or_default();
                let choice = of.len() > 1 && of.contains(&d.as_str()) && of.iter().all(|o| !o.is_empty() && !o.contains(' '));
                (if choice { Kind::Choice { of: of.iter().map(|o| (json!(o), o.replace('_', " "))).collect() } } else { Kind::Text { hint: String::new() } }, json!(d))
            }),
            _ => None,
        };
        if let Some((kind, default)) = found {
            let help = help.split(" (").next().unwrap_or(help);
            let mut title = help.to_owned();
            if let Some(c) = title.get(..1) { title = c.to_uppercase() + &title[1..] }
            if title.is_empty() { title = key.rsplit(':').next().unwrap_or(&key).replace('_', " ") }
            all.push(Opt { key, title, kind, default, when: None });
        }
    };
    // CFloatValue>("plugin:name:key", "what it is", 1.F, SFloatValueOptions{.min = 0.F})
    for (at, _) in text.match_indices("Value>(") {
        let kind = text[..at].rsplit(['<', ':', ' ']).next().unwrap_or_default();
        let kind = kind.strip_prefix('C').unwrap_or(kind);
        let Some((key, rest)) = literal(&text[at + 7..]) else { continue };
        let Some((help, rest)) = rest.trim_start().strip_prefix(',').and_then(literal) else { continue };
        let Some(rest) = rest.trim_start().strip_prefix(',') else { continue };
        let line = &rest[..rest.find(';').unwrap_or(rest.len()).min(400)];
        let default = if kind == "String" { line } else { line.split([',', ')']).next().unwrap_or_default() };
        add(key, kind, &help, default, line);
    }
    // NS("key"), 6.0f, "what it is"
    let space = text.match_indices("\"plugin:").filter_map(|(i, _)| literal(&text[i..])).map(|l| l.0).find(|l| l.len() > 8 && l.ends_with(':'));
    if let Some(space) = space {
        for (at, _) in text.match_indices("NS(\"") {
            let Some((key, rest)) = literal(&text[at + 3..]) else { continue };
            let Some(rest) = rest.strip_prefix(')').and_then(|r| r.trim_start().strip_prefix(',')) else { continue };
            let first = rest.trim_start();
            let (default, rest) = if first.starts_with('"') { let Some((_, after)) = literal(first) else { continue }; (&first[..first.len() - after.len()], after) } else { first.split_once(',').map_or((first, ""), |(a, _)| (a, &first[a.len()..])) };
            let Some((help, _)) = rest.trim_start().strip_prefix(',').and_then(literal) else { continue };
            let kind = match default.trim() { "true" | "false" => "Bool", d if d.starts_with('"') => "String", d if d.contains('.') => "Float", _ => "Int" };
            add(format!("{space}{key}"), kind, &help, default, "");
        }
    }
    all
}

/// The ids of one plugin's settings, also when it calls them by another name.
pub fn setting_ids(name: &str) -> Vec<String> {
    all_options().into_iter().find(|(n, _)| n == name).map(|(_, all)| all.into_iter().map(|o| format!("hypr:{}", o.key)).collect()).unwrap_or_default()
}

// Your own ---------------------------------------------------------------------

/// Start a plugin of the user's own. Returns its folder.
pub fn create(name: &str) -> Result<PathBuf, String> {
    let id = crate::plain_name(name).ok_or("give it a name with letters or numbers")?;
    if list().iter().any(|p| p.name == id) {
        return Err(format!("there is already a plugin '{id}'"));
    }
    let dir = own_dir().join(&id);
    let write = |f: &str, t: String| desktop::write(&dir.join(f), t.as_bytes()).map_err(|e| format!("{}: {e}", dir.display()));
    write("CMakeLists.txt", include_str!("start/CMakeLists.txt").replace("NAME", &id))?;
    write("main.cpp", include_str!("start/main.cpp").replace("NAME", &id))?;
    write("plugin.json", serde_json::to_string_pretty(&json!({ "title": name.trim(), "help": "" })).expect("plain data"))?;
    Ok(dir)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_options_from_source() {
        let all = scan(
            r#"a = makeShared<Config::Values::CColorValue>("plugin:bars:col.text", "Change it", 0x88332211);
            makeShared<CFloatValue>("plugin:bars:fade", "fade (0 to 1)", 0.8F, Config::Values::SFloatValueOptions{.min = 0.F, .max = 1.F});
            makeShared<CIntValue>("plugin:bars:height", "Height", 15); makeShared<CStringValue>("plugin:bars:font", "Font", "Sans");
            #define NS(x) "plugin:cur-sors:" x
            c = prop(NS("mode"), "tilt", "behaviour (tilt, rotate, none)"); d = conf(NS("shake:limit"), 0.5f, "how far"); e = conf(NS("on"), true, "it");"#,
        );
        let get = |k: &str| all.iter().find(|o| o.key == k).unwrap_or_else(|| panic!("{k}"));
        assert_eq!(get("plugin:bars:col.text").default, json!("#33221188"));
        assert!(matches!(get("plugin:bars:fade").kind, Kind::Number { min: 0.0, max: 1.0, .. }));
        assert_eq!((get("plugin:bars:height").default.clone(), get("plugin:bars:font").default.clone()), (json!(15), json!("Sans")));
        assert!(matches!(&get("plugin:cur-sors:mode").kind, Kind::Choice { of } if of.len() == 3));
        assert_eq!((get("plugin:cur-sors:shake:limit").default.clone(), get("plugin:cur-sors:on").default.clone()), (json!(0.5), json!(true)));
        assert_eq!(all.len(), 7);
        for o in &all {
            assert!(o.kind.check(&o.default).is_ok(), "{}", o.key);
        }
        // Our own is written the same way.
        assert!(options(&built_in().join("vortex"), "vortex").len() >= 9);
    }

    #[test]
    fn vortex_choices_cover_the_plugin_range() {
        let plugin = options(&built_in().join("vortex"), "vortex");
        let settings = crate::settings::catalog::catalog();
        for key in ["plugin:vortex:open_style", "plugin:vortex:close_style"] {
            let option = plugin.iter().find(|o| o.key == key).unwrap();
            let setting = settings.iter().find(|s| s.id == format!("hypr:{key}")).unwrap();
            let Kind::Number { min, max, .. } = option.kind else { panic!("{key}") };
            let Kind::Choice { of } = &setting.kind else { panic!("{key}") };
            assert_eq!(of.len(), (max - min + 1.0) as usize);
            for i in min as i64..=max as i64 {
                assert_eq!(setting.kind.check(&json!(i)), Ok(json!(i)));
            }
            assert_eq!(option.default, json!(7));
            assert_eq!(of.iter().find(|(_, title)| title == "Surprise me").unwrap().0, json!(6));
        }
    }

    #[test]
    fn addresses() {
        assert_eq!(address("https://github.com/Who/what.git/").unwrap(), ("https://github.com/Who/what.git".trim_end_matches(".git").to_owned(), "who-what".to_owned()));
        for bad in ["http://a.b/c/d", "https://a.b/../x", "https://a.b", "ext::sh -c x", "https://a.b/-u/x", "https://a.b/c d/x"] {
            assert!(address(bad).is_err(), "{bad}");
        }
    }

    #[test]
    fn knows_what_a_project_offers() {
        let d = std::env::temp_dir().join(format!("den-offer-{}", std::process::id()));
        std::fs::create_dir_all(&d).unwrap();
        std::fs::write(d.join("hyprpm.toml"), "[repository]\nname='x'\ncommit_pins=[['aaaaaaaa','bbbbbbbb']]\n[one]\noutput='one/one.so'\nbuild=['make']\n[bad]\noutput='../../x.so'\nbuild=[]\n").unwrap();
        assert_eq!(offered(&d).iter().map(|p| p.name.as_str()).collect::<Vec<_>>(), ["one"]);
        assert_eq!((pinned(&d, "aaaaaaaa").as_deref(), pinned(&d, "cc")), (Some("bbbbbbbb"), None));
        std::fs::remove_dir_all(&d).unwrap();
    }

    #[test]
    fn touches_only_the_sources_older_than_hyprland() {
        let d = std::env::temp_dir().join(format!("den-touch-{}", std::process::id()));
        let files = ["src/a.cpp", "src/deep/b.cc", "c.txt", ".git/x.cpp"];
        for f in files {
            std::fs::create_dir_all(d.join(f).parent().unwrap()).unwrap();
            std::fs::write(d.join(f), "").unwrap();
        }
        let set = |f: &str, t: SystemTime| std::fs::File::options().write(true).open(d.join(f)).unwrap().set_modified(t).unwrap();
        let [old, fresh, hyprland] = [1_000_000, 2_000_000, 1_500_000].map(|s| SystemTime::UNIX_EPOCH + Duration::from_secs(s));
        for f in files {
            set(f, old);
        }
        set("src/deep/b.cc", fresh);
        touch_sources(&d, hyprland);
        let at = |f: &str| std::fs::metadata(d.join(f)).unwrap().modified().unwrap();
        assert!(at("src/a.cpp") > hyprland, "a source older than Hyprland is made new");
        assert_eq!(at("src/deep/b.cc"), fresh, "a newer one keeps its turn");
        assert_eq!(at("c.txt"), old, "not a source");
        assert_eq!(at(".git/x.cpp"), old, "not in .git");
        std::fs::remove_dir_all(&d).unwrap();
    }
}
