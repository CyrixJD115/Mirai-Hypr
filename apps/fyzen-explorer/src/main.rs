//! Fyzen Explorer for Linux. Rust owns file operations, scans and desktop integration.
//! Qt hosts the embedded CyberKDE views and dispatches their commands here.
mod admin;
mod browser;
mod desktop;
mod items;
mod ops;
mod qt;
mod settings;

use qt::{cancelled, image_size, mime, partial};
use serde_json::{Value, json};
use settings::tr;
use std::{
    cell::RefCell,
    env, fs,
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
    process::{Command, ExitCode},
};

thread_local! {
    // Worker requests have separate stacks and can never borrow the GUI queue.
    static QUEUE: RefCell<ops::Ops> = RefCell::default();
}
fn call(method: &str, args: &Value) -> Result<Value, String> {
    admin::route(method, args).unwrap_or_else(|| local(method, args))
}
fn local(method: &str, args: &Value) -> Result<Value, String> {
    if let Some(reply) = browser::call(method, args) {
        return reply;
    }
    if let Some(reply) = desktop::call(method, args) {
        return reply;
    }
    match method {
        "poll" => Ok(QUEUE.with_borrow_mut(|ops| Value::Array(ops.poll()))),
        "posse" => {
            let paths = args[0].as_array().into_iter().flatten();
            let paths: Vec<_> = paths.filter_map(Value::as_str).map(PathBuf::from).collect();
            Ok(ops::describe(&paths))
        }
        "groups" => Ok(json!(ops::groups())),
        "compactadores" => Ok(ops::compactadores()),
        "catalog" => Ok(settings::catalog().clone()),
        "theme" => Ok(settings::theme(args[0] == true)),
        "assignIcon" => settings::assign_icon(
            args[0].as_str().unwrap_or_default(),
            args[1].as_str().unwrap_or_default(),
        )
        .map_err(|e| e.to_string()),
        "customize" => settings::customize(args[0].as_str().unwrap_or_default(), &args[1])
            .map_err(|e| e.to_string()),
        "preferences" => Ok(settings::preferences()),
        "save" => settings::save(&args[0])
            .map(|()| Value::Null)
            .map_err(|e| e.to_string()),
        "shortcuts" => {
            Ok(serde_json::from_str(include_str!("../shortcuts.json")).expect("bundled shortcuts"))
        }
        "show" => Ok(group_paths(&args[0], args[1] == true)),
        "sameDevice" => Ok(json!(
            fs::symlink_metadata(args[0].as_str().unwrap_or_default())
                .and_then(|a| fs::metadata(args[1].as_str().unwrap_or_default())
                    .map(|b| a.dev() == b.dev()))
                .unwrap_or(false)
        )),
        "novaJanela" => {
            let mut cmd = Command::new(env::current_exe().map_err(|e| e.to_string())?);
            cmd.arg("--no-dbus");
            if args[1] == true {
                cmd.arg("--cyberkde");
            }
            cmd.arg("--");
            if let Some(path) = args[0].as_str().filter(|p| !p.is_empty()) {
                cmd.arg(path);
            }
            let mut child = cmd.spawn().map_err(|e| e.to_string())?;
            std::thread::spawn(move || {
                let _ = child.wait();
            });
            Ok(Value::Null)
        }
        _ => QUEUE
            .with_borrow_mut(|ops| ops.call(method, args))
            .unwrap_or_else(|| Err(format!("Unknown Fyzen Explorer action {method}"))),
    }
}

fn virtual_folder(input: &str) -> Option<&'static str> {
    match input {
        "trash:" | "trash:/" => Some("trash:"),
        "recent:" | "recent:/" | "recentdocuments:/" => Some("recent:"),
        _ => None,
    }
}

fn local_path(input: &str) -> Option<PathBuf> {
    if input.contains("://") && !input.starts_with("file:") && !input.starts_with('/') {
        return None;
    }
    if input.starts_with("file:") {
        return url::Url::parse(input).ok()?.to_file_path().ok();
    }
    let path = if input == "~" || input.starts_with("~/") {
        dirs::home_dir()?.join(input[1..].trim_start_matches('/'))
    } else {
        PathBuf::from(input)
    };
    std::path::absolute(path).ok()
}

// Group files in one tab per parent. A symlink passed by a caller is itself
// selected, even if it points to a directory or to a missing target.
fn group_paths(paths: &Value, select_items: bool) -> Value {
    let mut groups = serde_json::Map::new();
    for raw in paths
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
    {
        if let Some(special) = virtual_folder(raw) {
            groups.insert(special.to_owned(), json!([]));
            continue;
        }
        let Some(path) = local_path(raw) else {
            continue;
        };
        let Ok(metadata) = path.symlink_metadata() else {
            continue;
        };
        let select = !metadata.is_dir() || (select_items && path.file_name().is_some());
        let dir = if !select {
            &path
        } else {
            path.parent().unwrap_or(Path::new("/"))
        };
        let entries = groups.entry(dir.to_string_lossy()).or_insert(json!([]));
        if select && let Some(list) = entries.as_array_mut() {
            list.push(json!(path));
        }
    }
    Value::Object(groups)
}

const HELP: &str = "Fyzen Explorer — Mirai file manager
Usage: fyzen-explorer [OPTIONS] [--] [PATH | file://URI ...]
  --view stacks|list|grid|racks
                             Set the initial view
  --settings                 Open Fyzen's appearance and layout settings
  --cyberkde                 Original CyberKDE colors and frames
  --no-dbus                  Open an independent window
  --service                  Offer org.freedesktop.FileManager1 on this session
  --hyprland-service         Handle file manager requests in the background
  --portal                   Serve native XDG file and folder dialogs
  --select                   Reveal items in their parent directories
  --properties               Reveal items and show the first item's properties
  --width N --height N       Initial size in logical pixels
  --capture FILE.png         Save a screenshot and exit (independent window)
  --wait MS                  Capture delay (default 2500)
  --script FILE              Run a trusted local QML test script after 1200 ms
  -V, --version              Print the application version
  -h, --help                 Print this help";

fn options(mut args: impl Iterator<Item = String>) -> Result<Option<Value>, String> {
    let mut paths = Vec::new();
    let mut opts = json!({"wait":2500,"largura":0,"altura":0,"visao":"","script":"","capture":"","standalone":false,"service":false,"classic":false});
    let mut positional = false;
    while let Some(arg) = args.next() {
        let mut value = || args.next().ok_or_else(|| format!("{arg} needs a value"));
        match if positional { "" } else { &arg[..] } {
            "--" => positional = true,
            "--version" | "-V" => {
                println!("Fyzen Explorer {}", env!("CARGO_PKG_VERSION"));
                return Ok(None);
            }
            "--help" | "-h" => {
                println!("{HELP}");
                return Ok(None);
            }
            "--no-dbus" => opts["standalone"] = json!(true),
            "--settings" => opts["settings"] = json!(true),
            "--service" => opts["service"] = json!(true),
            "--hyprland-service" => opts["hyprlandService"] = json!(true),
            "--portal" => opts["portal"] = json!(true),
            "--select" => opts["select"] = json!(true),
            "--properties" => {
                opts["select"] = json!(true);
                opts["properties"] = json!(true);
            }
            "--capture" => {
                opts["capture"] = json!(value()?);
                opts["standalone"] = json!(true);
            }
            "--script" => {
                opts["script"] = json!(fs::read_to_string(value()?).map_err(|e| e.to_string())?);
                opts["standalone"] = json!(true);
            }
            "--view" => {
                opts["visao"] = json!(match value()?.as_str() {
                    "stacks" => "pilhas",
                    "list" => "lista",
                    "grid" => "grade",
                    "racks" => "racks",
                    s => return Err(format!("Unknown view {s}")),
                })
            }
            "--cyberkde" => {
                opts["classic"] = json!(true);
                opts["standalone"] = json!(true);
            }
            "--width" | "--height" | "--wait" => {
                let key = match arg.as_str() {
                    "--width" => "largura",
                    "--height" => "altura",
                    _ => "wait",
                };
                let n = value()?
                    .parse::<i32>()
                    .ok()
                    .filter(|v| *v >= 0)
                    .ok_or_else(|| format!("Invalid value for {arg}"))?;
                opts[key] = json!(n);
            }
            opt if opt.starts_with('-') => return Err(format!("Unknown option {arg}")),
            _ if virtual_folder(&arg).is_some() => paths.push(arg),
            _ => paths.push(
                local_path(&arg)
                    .ok_or_else(|| format!("Invalid local path {arg}"))?
                    .to_string_lossy()
                    .into_owned(),
            ),
        }
    }
    opts["paths"] = json!(paths);
    if opts["portal"] == true
        && (!paths.is_empty()
            || opts["service"] == true
            || opts["hyprlandService"] == true
            || opts["standalone"] == true
            || opts["settings"] == true
            || opts["select"] == true)
    {
        return Err("Run --portal on its own".into());
    }
    opts["home"] = json!(dirs::home_dir().unwrap_or_else(|| "/".into()));
    opts["captura"] = json!(opts["capture"] != "");

    Ok(Some(opts))
}
fn main() -> ExitCode {
    let args = env::args_os()
        .skip(1)
        .map(|s| s.into_string())
        .collect::<Result<Vec<_>, _>>();
    if matches!(args.as_deref(), Ok([only]) if only == admin::FLAG) {
        return admin::helper();
    }
    let result = args
        .map_err(|_| "Non-UTF-8 arguments cannot be represented in QML".to_string())
        .and_then(|a| options(a.into_iter()));
    match result {
        Ok(None) => ExitCode::SUCCESS,
        Ok(Some(opts)) => ExitCode::from(qt::launch(&opts.to_string()) as u8),
        Err(err) => {
            eprintln!("fyzen-explorer: {err}\n{HELP}");
            ExitCode::from(2)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::symlink;
    use tempfile::tempdir;

    fn parse(args: &[&str]) -> Result<Value, String> {
        options(args.iter().map(|s| s.to_string())).map(Option::unwrap)
    }

    #[test]
    fn public_options_and_terminator() {
        assert_eq!(parse(&["--portal"]).unwrap()["portal"], true);
        assert!(parse(&["--portal", "--service"]).is_err());
        assert!(parse(&["--portal", "."]).is_err());
        assert!(parse(&["--", "--portal"]).unwrap()["portal"].is_null());
        assert_eq!(parse(&["--settings"]).unwrap()["settings"], true);
        let reveal = parse(&["--select", "--", "--properties"]).unwrap();
        assert_eq!(reveal["select"], true);
        assert!(reveal["properties"].is_null());
        assert_eq!(parse(&["--properties", "."]).unwrap()["select"], true);
        assert_eq!(
            parse(&["--hyprland-service"]).unwrap()["hyprlandService"],
            true
        );
        let parsed = parse(&["--view", "grid", "--", "--script", "name"]).unwrap();
        assert_eq!(parsed["visao"], "grade");
        assert_eq!(parsed["script"], "");
        assert_eq!(
            parsed["paths"][0],
            json!(std::path::absolute("--script").unwrap())
        );
        for bad in [
            "--view",
            "--capture",
            "--wait",
            "--unknown",
            "https://example.invalid",
        ] {
            assert!(parse(&[bad]).is_err());
        }
        assert!(parse(&["--wait", "-1"]).is_err());
        assert!(parse(&["--view", "list", "file://remote/home"]).is_err());
    }

    #[test]
    fn file_manager_selects_directories_and_preserves_special_names() {
        let tmp = tempdir().unwrap();
        let dir = tmp.path().join("data #1 ");
        let file = tmp.path().join("report %28 ;.txt");
        let dangling = tmp.path().join("broken");
        fs::create_dir(&dir).unwrap();
        fs::write(&file, "Hello").unwrap();
        symlink("missing", &dangling).unwrap();
        let file_url = url::Url::from_file_path(&file).unwrap().to_string();
        let request = json!([dir, file_url, dangling, "trash:/", "recentdocuments:/"]);
        let opened = group_paths(&request, false);
        assert_eq!(
            opened[tmp.path().to_str().unwrap()],
            json!([file, dangling])
        );
        assert_eq!(opened[dir.to_str().unwrap()], json!([]));
        assert_eq!(opened["trash:"], json!([]));
        assert_eq!(opened["recent:"], json!([]));
        let selected = group_paths(&request, true);
        assert_eq!(
            selected[tmp.path().to_str().unwrap()],
            json!([dir, file, dangling])
        );
    }
}
