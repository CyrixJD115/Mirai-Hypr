//! Lupus Guard: offline 2FA codes. With no command it opens the window; the
//! commands are for scripts and terminals.

mod app;
mod clipboard;
mod session;
mod view;

use session::{Session, State};
use std::path::PathBuf;
use std::process::ExitCode;

const HELP: &str = "\
lupus-guard: offline 2FA codes

  lupus-guard                  open the window
  lupus-guard list             list the accounts
  lupus-guard code NAME        print the current code (NAME: any part, case ignored)
  lupus-guard import-old PATH  import from the first LupusGuard: its folder or a backup_*.cyx
  lupus-guard path             print where the vault is

  The vault is ~/.local/share/furarchy/mfa/vault.fmfa, or FURARCHY_MFA_VAULT.
";

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let result = match args.first().map(String::as_str) {
        None => return run_app(),
        Some("-h" | "--help" | "help") => {
            print!("{HELP}");
            Ok(())
        }
        Some("path") => {
            println!("{}", Session::for_this_machine().path().display());
            Ok(())
        }
        Some("list") => open().map(|s| {
            let list: serde_json::Value = serde_json::from_str(&s.entries_json(lupus_core::now())).unwrap_or_default();
            for entry in list.as_array().into_iter().flatten() {
                println!("{}", entry["name"].as_str().unwrap_or_default());
            }
        }),
        Some("code") => match args.get(1) {
            Some(name) => open().and_then(|s| code(&s, name)),
            None => Err("usage: lupus-guard code NAME".into()),
        },
        Some("import-old") => match args.get(1) {
            Some(path) => import_lupusguard(PathBuf::from(path)),
            None => Err("usage: lupus-guard import-old PATH".into()),
        },
        Some(other) => Err(format!("unknown command {other:?}; see lupus-guard --help")),
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("lupus-guard: {error}");
            ExitCode::FAILURE
        }
    }
}

fn ask(prompt: &str) -> Result<zeroize::Zeroizing<String>, String> {
    rpassword::prompt_password(prompt).map(zeroize::Zeroizing::new).map_err(|e| e.to_string())
}

/// Unlock in the terminal; on another device, recover with the master key.
fn open() -> Result<Session, String> {
    let mut session = Session::for_this_machine();
    match session.state() {
        State::Setup => Err(format!(
            "no vault at {}; open the app to set one up",
            session.path().display()
        )),
        State::Broken(why) => Err(why),
        State::Locked => {
            session.unlock(&ask("Personal password: ")?)?;
            Ok(session)
        }
        State::Moved => {
            eprintln!("This vault was set up on another device. The master key moves it here.");
            let master = ask("Master key: ")?;
            let personal = ask("New personal password for this device: ")?;
            session.recover(&master, &personal)?;
            Ok(session)
        }
        State::Open => Ok(session),
    }
}

fn code(session: &Session, name: &str) -> Result<(), String> {
    let now = lupus_core::now();
    let list: serde_json::Value = serde_json::from_str(&session.entries_json(now)).unwrap_or_default();
    let needle = name.to_lowercase();
    let matches: Vec<(usize, &str)> = list
        .as_array()
        .into_iter()
        .flatten()
        .enumerate()
        .filter_map(|(i, e)| e["name"].as_str().map(|n| (i, n)))
        .filter(|(_, n)| n.to_lowercase().contains(&needle))
        .collect();
    let exact = matches.iter().find(|(_, n)| n.eq_ignore_ascii_case(name));
    match (exact, matches.as_slice()) {
        (Some((i, _)), _) | (None, [(i, _)]) => {
            println!("{}", session.code(*i, now).unwrap_or_default());
            Ok(())
        }
        (None, []) => Err(format!("no account matches {name:?}")),
        (None, many) => Err(format!(
            "{name:?} matches {}; be more specific",
            many.iter().map(|(_, n)| *n).collect::<Vec<_>>().join(", ")
        )),
    }
}

fn import_lupusguard(path: PathBuf) -> Result<(), String> {
    let mut session = open()?;
    let personal = ask("LupusGuard personal password: ")?;
    let master = ask("LupusGuard master key: ")?;
    println!("{}", session.import_lupusguard(&path, &personal, &master)?);
    Ok(())
}

fn run_app() -> ExitCode {
    match app::run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("lupus-guard: {e}");
            ExitCode::FAILURE
        }
    }
}
