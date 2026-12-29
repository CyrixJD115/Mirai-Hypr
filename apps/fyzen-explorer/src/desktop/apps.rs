//! XDG applications, KDE templates and service menus. Desktop entry IDs are
//! resolved through the XDG search path. File paths are passed as arguments.
use super::*;
use ini::{Ini, ParseOption, Properties};
use std::{
    collections::{BTreeMap, HashMap, HashSet},
    os::unix::process::CommandExt,
    process::{Command, Stdio},
    sync::{LazyLock, Mutex},
    thread,
};
use url::Url;
use walkdir::WalkDir;

fn ini(path: &Path) -> Option<Ini> {
    if !path.is_file() {
        return None;
    }
    Ini::load_from_file_opt(
        path,
        ParseOption {
            enabled_quote: false,
            enabled_escape: false,
        },
    )
    .ok()
}
fn localized<'a>(section: &'a Properties, key: &str) -> Option<&'a str> {
    section
        .get(format!("{key}[en_US]"))
        .or_else(|| section.get(format!("{key}[en]")))
        .or_else(|| section.get(key))
}
fn list(s: &str) -> impl Iterator<Item = &str> {
    s.split([';', ',']).map(str::trim).filter(|v| !v.is_empty())
}
fn desktop_files(folder: &Path) -> Vec<PathBuf> {
    let mut files: Vec<_> = fs::read_dir(folder)
        .into_iter()
        .flatten()
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.extension().is_some_and(|ext| ext == "desktop"))
        .collect();
    files.sort();
    files
}
fn template(path: &Path, section: Option<&Properties>) -> Option<Value> {
    if !path.is_file() {
        return None;
    }
    let file = path.to_str()?;
    let mut title = path.file_stem()?.to_str()?.to_owned();
    if let Some(entry) = section {
        title = localized(entry, "Name")
            .unwrap_or(&title)
            .replace("...", "")
            .replace('…', "")
            .trim()
            .to_owned();
    }
    let ext = path
        .extension()
        .map(|e| format!(".{}", e.to_string_lossy()))
        .unwrap_or_default();
    let icon = section
        .and_then(|e| e.get("Icon"))
        .map(str::to_owned)
        .unwrap_or_else(|| crate::mime(file).2);
    Some(json!({"id":file,"nome":title,"icone":icon,"extensao":ext,"origem":file}))
}
pub fn templates() -> Vec<Value> {
    let mut result = Vec::new();
    let mut seen = HashSet::new();
    let folder = dirs::template_dir().unwrap_or_else(|| home().join("Templates"));
    if folder.is_dir() && folder.canonicalize().ok() != home().canonicalize().ok() {
        let mut files: Vec<_> = fs::read_dir(folder)
            .into_iter()
            .flatten()
            .flatten()
            .map(|e| e.path())
            .collect();
        files.sort();
        for file in files {
            let Some(name) = file.file_name() else {
                continue;
            };
            if !name.to_string_lossy().starts_with('.')
                && let Some(entry) = template(&file, None)
            {
                seen.insert(name.to_owned());
                result.push(entry);
            }
        }
    }
    for base in data_dirs() {
        let folder = base.join("templates");
        for file in desktop_files(&folder) {
            if !seen.insert(file.file_name().unwrap_or_default().to_owned()) {
                continue;
            }
            let Some(doc) = ini(&file) else { continue };
            let Some(entry) = doc.section(Some("Desktop Entry")) else {
                continue;
            };
            if entry.get("Type") != Some("Link") {
                continue;
            }
            let Some(url) = entry.get("URL") else {
                continue;
            };
            let Ok(src) = folder.join(url).canonicalize() else {
                continue;
            };
            if let Some(entry) = template(&src, Some(entry)) {
                result.push(entry);
            }
        }
    }
    result
}

fn app_dirs() -> Vec<PathBuf> {
    data_dirs()
        .into_iter()
        .map(|p| p.join("applications"))
        .collect()
}
fn app_index() -> BTreeMap<String, PathBuf> {
    let mut index = BTreeMap::new();
    for dir in app_dirs() {
        for entry in WalkDir::new(&dir).into_iter().flatten() {
            let file = entry.path();
            if file.extension().is_some_and(|s| s == "desktop")
                && let Ok(rel) = file.strip_prefix(&dir)
                && let Some(id) = rel.to_str()
            {
                index
                    .entry(id.replace('/', "-"))
                    .or_insert_with(|| file.to_owned());
            }
        }
    }
    index
}
struct App {
    file: PathBuf,
    icon: String,
    title: String,
    no_display: bool,
    handles_files: bool,
}
fn app(index: &BTreeMap<String, PathBuf>, id: &str) -> Option<App> {
    let file = index.get(id)?;
    let doc = ini(file)?;
    let e = doc.section(Some("Desktop Entry"))?;
    if e.get("Hidden") == Some("true") || e.get("Type").is_some_and(|s| s != "Application") {
        return None;
    }
    let exec = e.get("Exec").unwrap_or_default();
    Some(App {
        file: file.clone(),
        icon: e.get("Icon").unwrap_or("application-x-executable").into(),
        title: localized(e, "Name").unwrap_or(id).into(),
        no_display: e.get("NoDisplay") == Some("true"),
        handles_files: ["%f", "%F", "%u", "%U"].iter().any(|s| exec.contains(s)),
    })
}
pub(super) fn all() -> Vec<Value> {
    let index = app_index();
    let mut result = Vec::new();
    for id in index.keys() {
        if let Some(info) = app(&index, id)
            && !info.no_display
            && info.handles_files
        {
            result.push(json!({"id":id,"nome":info.title,"icone":info.icon}));
        }
    }
    result.sort_by_cached_key(|info| string(&info["nome"]).to_lowercase());
    result
}

fn mimeapps() -> Vec<PathBuf> {
    let conf = dirs::config_dir().unwrap_or_else(|| home().join(".config"));
    let desktops = env::var("XDG_CURRENT_DESKTOP")
        .unwrap_or_default()
        .to_lowercase();
    let mut result = Vec::new();
    for dir in search_paths(conf, "XDG_CONFIG_DIRS", "/etc/xdg")
        .into_iter()
        .chain(app_dirs())
    {
        for desktop in desktops
            .split(':')
            .filter(|s| !s.is_empty() && !s.contains('/'))
        {
            result.push(dir.join(format!("{desktop}-mimeapps.list")));
        }
        result.push(dir.join("mimeapps.list"));
    }
    result
}

// shared-mime-info supplies the local MIME inheritance graph. Treat unknown
// text subtypes as text/plain, and all regular files as octet streams.
fn mimes(path: &str) -> Vec<String> {
    static PARENTS: LazyLock<HashMap<String, Vec<String>>> = LazyLock::new(|| {
        let mut map: HashMap<String, Vec<String>> = HashMap::new();
        for dir in data_dirs() {
            if let Ok(content) = fs::read_to_string(dir.join("mime/subclasses")) {
                for line in content.lines() {
                    if let Some((mime, parent)) = line.split_once(' ') {
                        map.entry(mime.to_string())
                            .or_default()
                            .push(parent.trim().into());
                    }
                }
            }
        }
        map
    });
    if Path::new(path).is_dir() {
        return vec!["inode/directory".into()];
    }
    // The view uses extension-only MIME for zero-byte files. QMimeDatabase's
    // normal lookup used for app associations also knows application/x-zerosize.
    let mut mime = crate::mime(path).0;
    if mime == "application/octet-stream"
        && fs::metadata(path).is_ok_and(|st| st.is_file() && st.len() == 0)
    {
        mime = "application/x-zerosize".into();
    }
    let mut types = vec![mime];
    let mut i = 0;
    while i < types.len() {
        if let Some(parents) = PARENTS.get(&types[i]) {
            for parent in parents {
                if !types.contains(parent) {
                    types.push(parent.clone());
                }
            }
        }
        i += 1;
    }
    if types.iter().any(|s| s.starts_with("text/")) && !types.iter().any(|s| s == "text/plain") {
        types.push("text/plain".into());
    }
    if !types
        .iter()
        .any(|s| s == "application/octet-stream" || s.starts_with("inode/"))
    {
        types.push("application/octet-stream".into());
    }
    types
}
pub(super) fn for_path(path: &str) -> Vec<Value> {
    let types = mimes(path);
    let mut preferred = Vec::new();
    let mut added = Vec::new();
    let mut removed = HashSet::new();
    for p in mimeapps() {
        let Some(data) = ini(&p) else { continue };
        for mime in &types {
            let ids = |section: &str| {
                list(data.get_from(Some(section), mime).unwrap_or_default()).map(str::to_owned)
            };
            preferred.extend(ids("Default Applications"));
            added.extend(ids("Added Associations"));
            removed.extend(ids("Removed Associations"));
        }
    }
    for dir in app_dirs() {
        if let Some(data) = ini(&dir.join("mimeinfo.cache")) {
            for mime in &types {
                added.extend(
                    list(data.get_from(Some("MIME Cache"), mime).unwrap_or_default())
                        .map(str::to_owned),
                );
            }
        }
    }
    let index = app_index();
    let mut matches = Vec::new();
    for id in preferred.into_iter().chain(added) {
        if removed.insert(id.clone())
            && let Some(info) = app(&index, &id)
        {
            matches.push(json!({"id":id,"nome":info.title,"icone":info.icon,"arquivo":info.file,"semExibir":info.no_display,"padrao":matches.is_empty()}));
        }
    }
    matches
}

fn detached(cmd: &mut Command) -> Reply {
    let mut child = cmd
        .process_group(0)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|e| e.to_string())?;
    thread::Builder::new()
        .name("fyzen-explorer-launch".into())
        .spawn(move || {
            let _ = child.wait();
        })
        .map_err(|e| e.to_string())?;
    Ok(Value::Null)
}
pub(super) fn open(path: &str, id: Option<&str>) -> Reply {
    if !Path::new(path).is_absolute() {
        return Err("Not a local path".into());
    }
    if let Some(id) = id {
        let info = app(&app_index(), id).ok_or("Unknown application")?;
        if exists("gio") {
            detached(Command::new("gio").arg("launch").arg(info.file).arg(path))
        } else {
            detached(
                Command::new("kioclient")
                    .args(["exec", path])
                    .arg(info.file),
            )
        }
    } else if exists("kioclient") {
        detached(Command::new("kioclient").args(["exec", path]))
    } else {
        detached(Command::new("xdg-open").arg(path))
    }
}
// Den's choice comes first, then $TERMINAL, then whatever is installed.
pub(super) fn terminal() -> Option<Vec<String>> {
    let words = |line: String| line.split_whitespace().map(str::to_owned).collect();
    [
        crate::settings::desktop_terminal(),
        env::var("TERMINAL").unwrap_or_default(),
    ]
    .into_iter()
    .map(words)
    .chain(
        [
            "xdg-terminal-exec",
            "konsole",
            "x-terminal-emulator",
            "kitty",
            "ghostty",
            "alacritty",
            "foot",
            "wezterm",
            "gnome-terminal",
            "xterm",
        ]
        .map(|name| vec![name.to_owned()]),
    )
    .find(|cmd: &Vec<String>| cmd.first().is_some_and(|name| exists(name)))
}
pub(super) fn open_terminal(folder: &str) -> Reply {
    let term = terminal().ok_or("No terminal")?;
    let dir = if Path::new(folder).is_absolute() {
        PathBuf::from(folder)
    } else {
        home()
    };
    let mut cmd = Command::new(&term[0]);
    cmd.args(&term[1..]);
    // These may hand the window to a running process with a folder of its own.
    match term[0].rsplit('/').next() {
        Some("konsole") => {
            cmd.arg("--workdir").arg(&dir);
        }
        Some("ghostty" | "gnome-terminal") => {
            let mut option = std::ffi::OsString::from("--working-directory=");
            option.push(&dir);
            cmd.arg(option);
        }
        _ => {}
    }
    detached(cmd.current_dir(dir))
}
pub(super) fn set_default(mime: &str, id: &str) -> bool {
    !mime.starts_with('-')
        && !id.starts_with('-')
        && mime.contains('/')
        && !mime.chars().any(char::is_whitespace)
        && app(&app_index(), id).is_some()
        && bounded_command("xdg-mime")
            .args(["default", id, mime])
            .output()
            .is_ok_and(|out| out.status.success())
}
pub(super) fn email(paths: &[&str]) -> Reply {
    let mut cmd = Command::new("xdg-email");
    for path in paths
        .iter()
        .filter(|p| Path::new(p).is_absolute() && Path::new(p).is_file())
    {
        cmd.args(["--attach", path]);
    }
    if cmd.get_args().len() == 0 {
        return Err("Missing attachment".into());
    }
    detached(&mut cmd)
}

#[derive(Clone)]
struct Service {
    id: String,
    title: String,
    icon: String,
    submenu: String,
    types: Vec<String>,
    min: usize,
    max: usize,
    required: Vec<usize>,
    exec: String,
    file: PathBuf,
}
impl Service {
    fn accepts(&self, inputs: &[Vec<String>]) -> bool {
        let n = inputs.len();
        if n == 0
            || n < self.min
            || self.max > 0 && n > self.max
            || !self.required.is_empty() && !self.required.contains(&n)
        {
            return false;
        }
        inputs.iter().all(|types| {
            self.types.iter().any(|pattern| match pattern.as_str() {
                "all/all" | "*" | "*/*" => true,
                "all/allfiles" => types.first().is_some_and(|s| s != "inode/directory"),
                _ if pattern.ends_with("/*") => types
                    .iter()
                    .any(|t| t.starts_with(&pattern[..pattern.len() - 1])),
                _ => types.contains(pattern),
            })
        })
    }
    fn args(&self, paths: &[&str]) -> Option<Vec<String>> {
        let first = paths.first().copied()?;
        let absolute_url = |p: &str| Url::from_file_path(p).ok().map(|url| url.to_string());
        let parent = |p: &str| {
            Path::new(p)
                .parent()
                .unwrap_or(Path::new("/"))
                .to_string_lossy()
                .into_owned()
        };
        let mut result = Vec::new();
        let tokens = shlex::split(&self.exec)?;
        // A user-controlled filename can safely be a positional argument to a
        // shell script, never part of the string being evaluated as code.
        for (i, token) in tokens.iter().enumerate() {
            if i > 0
                && matches!(
                    tokens[i - 1].as_str(),
                    "-c" | "-lc" | "-ec" | "-ic" | "--command"
                )
                && ["%f", "%F", "%u", "%U", "%d", "%D", "%n", "%N"]
                    .iter()
                    .any(|k| token.contains(k))
            {
                return None;
            }
            match token.as_str() {
                "%F" | "%N" => result.extend(paths.iter().map(|s| s.to_string())),
                "%U" => {
                    for p in paths {
                        result.push(absolute_url(p)?)
                    }
                }
                "%D" => result.extend(paths.iter().map(|p| parent(p))),
                "%i" => {}
                _ => {
                    let mut expanded = String::new();
                    let mut chars = token.chars();
                    while let Some(c) = chars.next() {
                        if c != '%' {
                            expanded.push(c);
                            continue;
                        }
                        match chars.next() {
                            Some('f' | 'n') => expanded.push_str(first),
                            Some('u') => expanded.push_str(&absolute_url(first)?),
                            Some('d') => expanded.push_str(&parent(first)),
                            Some('c') => expanded.push_str(&self.title),
                            Some('k') => expanded.push_str(self.file.to_str()?),
                            Some('%') | None => expanded.push('%'),
                            Some(other) => {
                                expanded.push('%');
                                expanded.push(other);
                            }
                        }
                    }
                    if !expanded.is_empty() {
                        result.push(expanded);
                    }
                }
            }
        }
        Some(result)
    }
}

fn load_services(file: &Path, user: bool) -> Vec<Service> {
    let mut result = Vec::new();
    if user && !exists(&file.to_string_lossy()) {
        return result;
    }
    let Some(doc) = ini(file) else { return result };
    let Some(e) = doc.section(Some("Desktop Entry")) else {
        return result;
    };
    let get = |k| e.get(k).unwrap_or_default();
    let types = format!("{};{}", get("X-KDE-ServiceTypes"), get("ServiceTypes"));
    if e.get("Type").is_some_and(|s| s != "Service")
        || get("Hidden") == "true"
        || get("NoDisplay") == "true"
        || (!types.trim_matches(';').is_empty() && !types.contains("KonqPopupMenu/Plugin"))
    {
        return result;
    }
    let protocols: Vec<_> = list(get("X-KDE-Protocols")).collect();
    if !protocols.is_empty() && !protocols.contains(&"file") && !protocols.contains(&"KIO::Local") {
        return result;
    }
    for action in list(get("Actions")) {
        let Some(a) = doc.section(Some(format!("Desktop Action {action}"))) else {
            continue;
        };
        let Some(exec) = a.get("Exec").filter(|s| !s.is_empty()) else {
            continue;
        };
        if a.get("NoDisplay") == Some("true")
            || a.get("Hidden") == Some("true")
            || a.get("TryExec")
                .or_else(|| e.get("TryExec"))
                .is_some_and(|p| !p.is_empty() && !exists(p))
        {
            continue;
        }
        result.push(Service {
            id: format!(
                "{}#{action}",
                file.file_name().unwrap_or_default().to_string_lossy()
            ),
            title: localized(a, "Name").unwrap_or(action).into(),
            icon: a.get("Icon").unwrap_or(get("Icon")).into(),
            submenu: localized(e, "X-KDE-Submenu").unwrap_or_default().into(),
            types: list(e.get("MimeType").unwrap_or("all/all"))
                .map(str::to_owned)
                .collect(),
            min: get("X-KDE-MinNumberOfUrls").parse().unwrap_or_default(),
            max: get("X-KDE-MaxNumberOfUrls").parse().unwrap_or_default(),
            required: get("X-KDE-RequiredNumberOfUrls")
                .split([',', ' ', ';'])
                .filter_map(|s| s.parse().ok())
                .collect(),
            exec: exec.into(),
            file: file.to_owned(),
        });
    }
    result
}
fn scan() -> Vec<Service> {
    let mut result = Vec::new();
    let mut seen = HashSet::new();
    for (i, base) in data_dirs().into_iter().enumerate() {
        for sub in ["kio/servicemenus", "kservices5/ServiceMenus"] {
            for file in desktop_files(&base.join(sub)) {
                if seen.insert(file.file_name().unwrap_or_default().to_owned()) {
                    result.extend(load_services(&file, i == 0 || file.starts_with(home())));
                }
            }
        }
    }
    result.sort_by_cached_key(|a| (a.submenu.to_lowercase(), a.title.to_lowercase()));
    result
}
static SERVICES: Mutex<Option<Vec<Service>>> = Mutex::new(None);
pub(super) fn reload() {
    *SERVICES.lock().unwrap_or_else(|p| p.into_inner()) = None;
}
pub(super) fn services(paths: &[&str]) -> Vec<Value> {
    if paths.is_empty() {
        return vec![];
    }
    let inputs: Vec<_> = paths.iter().map(|p| mimes(p)).collect();
    let mut cache = SERVICES.lock().unwrap_or_else(|p| p.into_inner());
    cache
        .get_or_insert_with(scan)
        .iter()
        .filter(|s| s.accepts(&inputs))
        .map(|s| {
            json!({
                "id":s.id,"nome":s.title,"icone":s.icon,"submenu":s.submenu
            })
        })
        .collect()
}
pub(super) fn run_service(id: &str, paths: &[&str]) -> Reply {
    if paths.is_empty() || paths.iter().any(|p| !Path::new(p).is_absolute()) {
        return Err("No local files".into());
    }
    // Recheck the action, executable bit, MIME and count constraints at dispatch.
    let inputs: Vec<_> = paths.iter().map(|p| mimes(p)).collect();
    let service = scan()
        .into_iter()
        .find(|s| s.id == id && s.accepts(&inputs))
        .ok_or("Invalid action")?;
    let has = |fields: &[&str]| fields.iter().any(|field| service.exec.contains(field));
    let single = has(&["%f", "%u", "%n", "%d"]) && !has(&["%F", "%U", "%N", "%D"]);
    for batch in paths.chunks(if single { 1 } else { paths.len() }) {
        let args = service.args(batch).ok_or("Invalid command")?;
        let (program, argv) = args.split_first().ok_or("Empty command")?;
        let cwd = Path::new(batch[0]).parent().unwrap_or(Path::new("/"));
        detached(Command::new(program).args(argv).current_dir(cwd))?;
    }
    Ok(Value::Null)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    #[test]
    fn service_constraints_and_argument_boundaries() {
        let dir = tempfile::tempdir().unwrap();
        let service = dir.path().join("action.desktop");
        fs::write(
            &service,
            r#"[Desktop Entry]
Type=Service
X-KDE-ServiceTypes=KonqPopupMenu/Plugin
X-KDE-Protocols=file,smb
X-KDE-MinNumberOfUrls=2
X-KDE-MaxNumberOfUrls=4
X-KDE-RequiredNumberOfUrls=2,4
X-KDE-Submenu=Inspection
Actions=inspect;hidden;unavailable;
MimeType=text/*;application/pdf;
[Desktop Action inspect]
Name=Inspect
Icon=view
Exec=inspect "one token" --path=%f %F %u %D %c %i %% %k
[Desktop Action hidden]
Exec=hidden
NoDisplay=true
[Desktop Action unavailable]
Exec=missing
TryExec=/nonexistent/fyzen-explorer-missing-app
"#,
        )
        .unwrap();
        assert!(load_services(&service, true).is_empty());
        fs::set_permissions(&service, fs::Permissions::from_mode(0o700)).unwrap();
        let mut entries = load_services(&service, true);
        assert_eq!(entries.len(), 1);
        let mut s = entries.pop().unwrap();
        assert_eq!(s.id, "action.desktop#inspect");
        assert_eq!(s.submenu, "Inspection");
        let text = vec!["text/x-rust".to_owned(), "text/plain".to_owned()];
        let doc = vec!["application/pdf".to_owned()];
        assert!(s.accepts(&[text.clone(), doc.clone()]));
        assert!(!s.accepts(std::slice::from_ref(&text)));
        assert!(!s.accepts(&[text.clone(), doc.clone(), doc]));
        assert!(!s.accepts(&[text, vec!["inode/directory".to_owned()]]));
        let paths = ["/dir/a b.txt", "/tmp/quoted ' ; %c #é"];
        assert_eq!(
            s.args(&paths).unwrap(),
            [
                "inspect",
                "one token",
                "--path=/dir/a b.txt",
                paths[0],
                paths[1],
                "file:///dir/a%20b.txt",
                "/dir",
                "/tmp",
                "Inspect",
                "%",
                service.to_str().unwrap()
            ]
        );
        s.exec = "sh -c 'process %f'".into();
        assert!(s.args(&paths).is_none());
        s.exec = "unterminated '".into();
        assert!(s.args(&paths).is_none());
    }
}
