//! Recursive search and pattern-based selection. The traversal does not
//! descend through directory symlinks and checks cancellation between files.

use super::{items, text};
use crate::{cancelled, partial};
use glob::Pattern;
use regex::RegexBuilder;
use serde_json::{Value, json};
use std::{
    fs::{self, File},
    io::Read,
    os::unix::fs::OpenOptionsExt,
    path::Path,
    time::{Duration, Instant},
};

const RESULT_LIMIT: usize = 5000;
const MAX_BYTES: u64 = 4 * 1024 * 1024;
const SKIP: &[&str] = &[
    ".git",
    "node_modules",
    "__pycache__",
    ".cache",
    ".venv",
    "venv",
];

fn contains(path: &Path, needle: &str) -> bool {
    // O_NONBLOCK also protects against a file changing to a FIFO between
    // reading the directory entry and opening it.
    let Ok(f) = File::options()
        .read(true)
        .custom_flags(rustix::fs::OFlags::NONBLOCK.bits() as i32)
        .open(path)
    else {
        return false;
    };
    if !f
        .metadata()
        .is_ok_and(|m| m.is_file() && m.len() <= MAX_BYTES)
    {
        return false;
    }
    let mut data = Vec::new();
    if f.take(MAX_BYTES + 1).read_to_end(&mut data).is_err()
        || data.len() as u64 > MAX_BYTES
        || data[..data.len().min(2048)].contains(&0)
    {
        return false;
    }
    data.make_ascii_lowercase();
    data.windows(needle.len()).any(|s| s == needle.as_bytes())
}

fn number(v: &Value) -> Option<f64> {
    v.as_f64().or_else(|| text(v).parse().ok())
}

fn matches(row: &Value, opts: &Value) -> bool {
    let tag = text(&opts["tag"]);
    let group = text(&opts["grupo"]);
    if !tag.is_empty() && !super::list(&row["tags"]).iter().any(|t| t == tag) {
        return false;
    }
    if !group.is_empty() && row["grupo"] != group {
        return false;
    }
    if let Some(days) = number(&opts["desdeDias"])
        && number(&row["modificado"]).unwrap_or_default()
            < chrono::Local::now().timestamp_millis() as f64 - days * 86_400_000.
    {
        return false;
    }
    let size = number(&row["tamanho"]).unwrap_or_default();
    if number(&opts["tamanhoMin"]).is_some_and(|min| size < min || row["ehPasta"] == true)
        || number(&opts["tamanhoMax"]).is_some_and(|max| size > max || row["ehPasta"] == true)
    {
        return false;
    }
    number(&row["avaliacao"]).unwrap_or_default()
        >= number(&opts["avaliacaoMin"]).unwrap_or_default()
}

pub fn run(root: &str, query: &str, opts: &Value) -> Result<Value, String> {
    let needle = items::fold(query.trim());
    let content = query.trim().to_lowercase();
    let mut stack = vec![Path::new(root).to_owned()];
    let mut total = 0;
    let mut batch = Vec::new();
    let mut last = Instant::now();
    while let Some(dir) = stack.pop() {
        if cancelled() {
            break;
        }
        let Ok(entries) = fs::read_dir(dir) else {
            continue;
        };
        let mut entries: Vec<_> = entries.flatten().take_while(|_| !cancelled()).collect();
        entries.sort_by_cached_key(|e| e.file_name());
        for entry in entries {
            if cancelled() {
                break;
            }
            let Ok(name) = entry.file_name().into_string() else {
                continue;
            };
            if opts["ocultos"] != true && name.starts_with('.') {
                continue;
            }
            let path = entry.path();
            let Ok(kind) = entry.file_type() else {
                continue;
            };
            if kind.is_dir() && !SKIP.contains(&name.as_str()) {
                stack.push(path.clone())
            }
            let folded = items::fold(&name);
            let found = folded.contains(&needle)
                || (opts["conteudo"] == true
                    && !content.is_empty()
                    && (kind.is_file() || (kind.is_symlink() && path.is_file()))
                    && contains(&path, &content));
            if found
                && let Some(p) = path.to_str()
                && let Ok(mut item) = items::read(p)
                && matches(&item, opts)
            {
                item["_folded"] = Value::String(folded);
                batch.push(item);
                total += 1;
            }
            if !batch.is_empty()
                && (batch.len() >= 200 || last.elapsed() > Duration::from_millis(150))
            {
                partial(Value::Array(std::mem::take(&mut batch)));
                last = Instant::now();
            }
            if total == RESULT_LIMIT {
                return Ok(Value::Array(batch));
            }
        }
    }
    Ok(Value::Array(batch))
}

pub fn pattern(input: &str, names: &[Value]) -> Result<Value, String> {
    let input = input.trim();
    let mut indices = Vec::new();
    if let Some(expr) = input.strip_prefix("re:") {
        let Ok(regex) = RegexBuilder::new(expr).case_insensitive(true).build() else {
            return Ok(json!(-1));
        };
        for (i, name) in names.iter().enumerate() {
            if regex.is_match(text(name)) {
                indices.push(i)
            }
        }
    } else {
        let patterns: Vec<_> = input
            .to_lowercase()
            .split(|ch: char| ch.is_whitespace() || ch == ';')
            .filter(|s| !s.is_empty())
            .filter_map(|s| {
                Pattern::new(s)
                    .or_else(|_| Pattern::new(&Pattern::escape(s)))
                    .ok()
            })
            .collect();
        for (i, name) in names.iter().enumerate() {
            let lower = text(name).to_lowercase();
            if patterns.iter().any(|p| p.matches(&lower)) {
                indices.push(i)
            }
        }
    }
    Ok(json!(indices))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn select_by_glob_and_regex() {
        let names = [json!("a.JPG"), json!("hero42.png"), json!("a.jpg.old")];
        assert_eq!(pattern("*.jpg;hero??.*", &names).unwrap(), json!([0, 1]));
        assert_eq!(pattern(r"re:^hero\d+", &names).unwrap(), json!([1]));
        assert_eq!(pattern("re:(", &names).unwrap(), json!(-1));
    }

    #[test]
    fn reject_binary_and_large_content() -> std::io::Result<()> {
        let temp = tempfile::tempdir()?;
        let file = temp.path().join("text");
        fs::write(&file, "abc DATA")?;
        assert!(contains(&file, "data"));
        fs::write(&file, b"\0abc DATA")?;
        assert!(!contains(&file, "data"));
        fs::write(&file, b"data")?;
        File::options()
            .write(true)
            .open(&file)?
            .set_len(MAX_BYTES + 1)?;
        assert!(!contains(&file, "data"));
        Ok(())
    }

    #[test]
    fn filters_are_conjunctive() {
        let row = json!({"grupo":"video","tags":["v"],"tamanho":500,"avaliacao":8,"ehPasta":false});
        assert!(matches(
            &row,
            &json!({"tag":"v","grupo":"video","tamanhoMin":500,"tamanhoMax":500,"avaliacaoMin":8})
        ));
        for opts in [
            json!({"tag":"x"}),
            json!({"grupo":"audio"}),
            json!({"tamanhoMax":1}),
            json!({"avaliacaoMin":9}),
        ] {
            assert!(!matches(&row, &opts));
        }
    }
}
