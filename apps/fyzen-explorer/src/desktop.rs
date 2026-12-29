//! Linux desktop integration. QML passes local paths, not shell command strings.
//! The Qt worker pool handles properties, device discovery and device actions.
mod apps;
mod content;
mod places;

use crate::{items, tr};
use serde_json::{Value, json};
use std::{
    env, fs,
    path::{Path, PathBuf},
};

pub use apps::templates;
pub use places::{recent, xdg_icon};

type Reply = Result<Value, String>;

fn strings(value: &Value) -> Vec<&str> {
    value
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
        .filter(|s| !s.is_empty())
        .collect()
}
fn string(value: &Value) -> &str {
    value.as_str().unwrap_or_default()
}
fn name(path: &str) -> &str {
    Path::new(path)
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or(path)
}
fn home() -> PathBuf {
    dirs::home_dir().unwrap_or_else(|| PathBuf::from("/"))
}
fn data() -> PathBuf {
    dirs::data_dir().unwrap_or_else(|| home().join(".local/share"))
}
fn search_paths(first: PathBuf, env_name: &str, fallback: &str) -> Vec<PathBuf> {
    let rest = env::var_os(env_name)
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| fallback.into());
    std::iter::once(first)
        .chain(env::split_paths(&rest).filter(|p| p.is_absolute()))
        .collect()
}
fn data_dirs() -> Vec<PathBuf> {
    search_paths(data(), "XDG_DATA_DIRS", "/usr/local/share:/usr/share")
}
fn exists(program: &str) -> bool {
    use nix::unistd::{AccessFlags, access};
    let executable = |p: &Path| p.is_file() && access(p, AccessFlags::X_OK).is_ok();
    if program.contains('/') {
        return Path::new(program).is_absolute() && executable(Path::new(program));
    }
    env::split_paths(&env::var_os("PATH").unwrap_or_default())
        .filter(|p| p.is_absolute())
        .any(|p| executable(&p.join(program)))
}

// Keep the same five-second deadline as the original lsblk and xdg-mime
// calls on systems with GNU coreutils. UDisks may require a polkit prompt.
fn bounded_command(program: &str) -> std::process::Command {
    if exists("timeout") {
        let mut cmd = std::process::Command::new("timeout");
        cmd.args(["-k", "1s", "5s", program]);
        cmd
    } else {
        std::process::Command::new(program)
    }
}

fn usage(path: &str) -> Option<(u64, u64, f64)> {
    let s = nix::sys::statvfs::statvfs(path).ok()?;
    let total = s.blocks().saturating_mul(s.fragment_size());
    let free = s.blocks_available().saturating_mul(s.fragment_size());
    let used = if total > 0 {
        ((1.0 - free as f64 / total as f64) * 1000.0).round() / 1000.0
    } else {
        0.0
    };
    Some((total, free, used))
}

pub fn call(method: &str, args: &Value) -> Option<Reply> {
    let a = string(&args[0]);
    let b = string(&args[1]);
    let t = |key| tr(key).to_owned();
    Some(match method {
        "detalhes" => Ok(content::details(a, &args[1])),
        "detalhesSelecao" => Ok(content::selection(&strings(&args[0]))),
        "propriedades" => content::properties(a),
        "propriedadesVarias" => content::multiple(&strings(&args[0])),
        "previa" => Ok(content::preview(a, &args[1])),
        "completarCaminho" => Ok(Value::Array(places::complete(a, b))),
        "prefixoComum" => Ok(json!(places::prefix(a, b))),
        "tagsConhecidas" => {
            let mut tags = strings(&args[0]);
            tags.sort_by_cached_key(|tag| items::natural(tag));
            Ok(json!(tags))
        }
        "locais" => Ok(places::sidebar(&strings(&args[0]))),
        "prepararDesmontar" | "prepararEjetar" => {
            Ok(places::confirm(a, method == "prepararEjetar"))
        }
        "montar" | "desmontar" | "ejetar" => places::operate(method, a),
        "modelos" => Ok(Value::Array(templates())),
        "terminal" => Ok(json!(apps::terminal().unwrap_or_default().join(" "))),
        "abrirTerminal" => apps::open_terminal(a).map_err(|_| t("erro.terminal")),
        "abrir" => apps::open(a, None).map_err(|_| t("erro.abrir")),
        "abrirCom" => apps::open(a, Some(b)).map_err(|_| t("erro.abrir")),
        "appsPara" => Ok(Value::Array(apps::for_path(a))),
        "todosApps" => Ok(Value::Array(apps::all())),
        "definirAppPadrao" => Ok(json!(if a == "inode/directory" {
            tr("erro.padraoPastas")
        } else if apps::set_default(a, b) {
            ""
        } else {
            tr("erro.abrir")
        })),
        "enviarEmail" => apps::email(&strings(&args[0])).map_err(|_| t("erro.email")),
        "servicosPara" => Ok(Value::Array(apps::services(&strings(&args[0])))),
        "executarServico" => {
            apps::run_service(a, &strings(&args[1])).map_err(|_| t("erro.servico"))
        }
        "recarregarServicos" => {
            apps::reload();
            Ok(Value::Null)
        }
        _ => return None,
    })
}

#[cfg(test)]
mod tests;
