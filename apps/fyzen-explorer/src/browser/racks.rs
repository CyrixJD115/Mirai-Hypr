//! What the front of a rack shows: the first items of a folder, or bytes read
//! at even steps through a file.
use super::folders::remote;
use crate::{cancelled, items, partial};
use rustix::fs::OFlags;
use serde_json::{Value, json};
use std::{
    fs, io,
    os::unix::fs::{FileExt, OpenOptionsExt},
    path::Path,
};

const SLOTS: usize = 32;
const ROWS: u64 = 32;
const ROW: usize = 32;
const CELLS: usize = 8;
const MAX_SCAN: usize = 50_000;

fn folder(path: &str, hidden: bool) -> io::Result<Value> {
    let mut all = Vec::new();
    for entry in fs::read_dir(path)?.flatten().take(MAX_SCAN) {
        if cancelled() {
            return Err(io::ErrorKind::Interrupted.into());
        }
        let Ok(name) = entry.file_name().into_string() else {
            continue;
        };
        if !hidden && name.starts_with('.') {
            continue;
        }
        let kind = entry.file_type()?;
        let dir = kind.is_dir() || (kind.is_symlink() && entry.path().is_dir());
        all.push((dir, name));
    }
    let total = all.len();
    all.sort_by_cached_key(|(dir, name)| (!dir, items::natural(name)));
    let rows: Vec<_> = all
        .iter()
        .take(SLOTS)
        .filter_map(|(_, name)| {
            let child = Path::new(path).join(name);
            let child = child.to_str()?;
            let mut row = items::read(child).ok()?;
            if row["ehPasta"] == true {
                row["filhos"] = json!(super::folders::count(child, hidden));
            }
            Some(row)
        })
        .collect();
    Ok(json!({"itens": rows, "total": total}))
}

/// Up to 32 rows of 32 bytes with their offsets. A row is drawn as eight cells
/// of four bytes. Their light, from 0 to 7, is packed in one number.
fn file(path: &str) -> io::Result<Value> {
    let empty = json!({"linhas": [], "niveis": []});
    // Reading a kernel file can wait forever or have an effect of its own.
    if ["/proc/", "/sys/", "/dev/"]
        .iter()
        .any(|p| path.starts_with(p))
    {
        return Ok(empty);
    }
    let meta = fs::metadata(path)?;
    if !meta.is_file() {
        return Ok(empty);
    }
    let input = fs::File::options()
        .read(true)
        .custom_flags(OFlags::NONBLOCK.bits() as i32)
        .open(path)?;
    let size = meta.len();
    let rows = size.div_ceil(ROW as u64).min(ROWS);
    let (mut lines, mut lights) = (Vec::new(), Vec::new());
    for i in 0..rows {
        if cancelled() {
            return Err(io::ErrorKind::Interrupted.into());
        }
        // Whole rows, so that a small file reads from top to bottom.
        let steps = size.div_ceil(ROW as u64);
        let at = (i * steps / rows) * ROW as u64;
        let mut buf = [0u8; ROW];
        let n = input.read_at(&mut buf, at)?;
        let mut cells = [None; CELLS];
        for (cell, bytes) in cells.iter_mut().zip(buf[..n].chunks(ROW / CELLS)) {
            *cell = Some(bytes.iter().map(|b| u32::from(*b)).sum::<u32>() / bytes.len() as u32);
        }
        let hex: String = buf[..n].iter().map(|b| format!("{b:02X}")).collect();
        lines.push(json!([at, hex]));
        lights.push(cells);
    }
    // Text only uses a few of the values, so spread what is there.
    let known = || lights.iter().flatten().flatten().copied();
    let (low, high) = (known().min().unwrap_or(0), known().max().unwrap_or(0));
    let level = |v: u32| match (v, high - low) {
        (0, _) => 1,
        (_, 0) => 4,
        (v, span) => 1 + (v - low) * 6 / span,
    };
    let packed: Vec<u32> = lights
        .iter()
        .map(|row| {
            row.iter()
                .enumerate()
                .map(|(i, v)| v.map_or(0, level) << (3 * i))
                .sum()
        })
        .collect();
    Ok(json!({"linhas": lines, "niveis": packed}))
}

pub fn read_all(paths: &[Value], hidden: bool) -> Value {
    let mut batch = Vec::new();
    for path in paths.iter().filter_map(Value::as_str) {
        if cancelled() {
            break;
        }
        let result = if remote(path) {
            Ok(json!({"remoto": true}))
        } else if Path::new(path).is_dir() {
            folder(path, hidden)
        } else {
            file(path)
        };
        batch.push(json!([
            path,
            result.unwrap_or_else(|_| json!({"fechado": true}))
        ]));
        if batch.len() >= 4 {
            partial(Value::Array(std::mem::take(&mut batch)));
        }
    }
    Value::Array(batch)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_folder_lists_folders_first_and_counts_the_rest() -> io::Result<()> {
        let temp = tempfile::tempdir()?;
        for i in 1..=40 {
            fs::write(temp.path().join(format!("file {i}")), "x")?;
        }
        fs::create_dir_all(temp.path().join("zoo/inner"))?;
        fs::write(temp.path().join(".hidden"), "")?;
        let path = temp.path().to_str().unwrap();
        let r = folder(path, false)?;
        assert_eq!(r["total"], 41);
        assert_eq!(r["itens"].as_array().unwrap().len(), SLOTS);
        assert_eq!(r["itens"][0]["nome"], "zoo");
        assert_eq!(r["itens"][0]["filhos"], 1);
        assert_eq!(r["itens"][2]["nome"], "file 2");
        assert_eq!(folder(path, true)?["total"], 42);
        Ok(())
    }

    #[test]
    fn a_file_shows_its_own_bytes() -> io::Result<()> {
        let temp = tempfile::tempdir()?;
        let at = |name: &str| temp.path().join(name).to_str().unwrap().to_owned();
        fs::write(at("empty"), "")?;
        assert_eq!(file(&at("empty"))?["linhas"], json!([]));
        fs::write(at("small"), "Hello rack")?;
        let r = file(&at("small"))?;
        assert_eq!(r["linhas"], json!([[0, "48656C6C6F207261636B"]]));
        // Three cells hold data, the other five stay dark.
        let packed = r["niveis"][0].as_u64().unwrap();
        assert!(packed > 0 && packed < 1 << 9);
        let mut big = vec![0u8; 1 << 20];
        big[1 << 19..].fill(0xFF);
        fs::write(at("big"), &big)?;
        let r = file(&at("big"))?;
        let rows = r["linhas"].as_array().unwrap();
        assert_eq!(rows.len(), 32);
        assert_eq!(rows[16][0], 1 << 19);
        assert!(rows[16][1].as_str().unwrap().starts_with("FFFF"));
        assert_eq!(r["niveis"][0], 0o11111111);
        assert_eq!(r["niveis"][31], 0o77777777);
        assert_eq!(file("/proc/self/environ")?["linhas"], json!([]));
        Ok(())
    }
}
