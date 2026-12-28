//! Filesystem metadata and formatting shared by all Fyzen Explorer views and jobs.
//! See CyberKDE app/arquivos/nucleo/{itens,tags}.py for the model contract.

use chrono::{Local, TimeZone};
use percent_encoding::{AsciiSet, NON_ALPHANUMERIC, utf8_percent_encode};
use rustix::fs::{Access, access};
use serde_json::{Value, json};
use std::{env, fmt::Write, fs, os::unix::fs::MetadataExt, path::Path};
use unicode_normalization::{UnicodeNormalization, char::canonical_combining_class};

const COMPACTADOS: &[&str] = &[
    "application/zip",
    "application/x-7z-compressed",
    "application/x-tar",
    "application/x-compressed-tar",
    "application/x-bzip-compressed-tar",
    "application/x-xz-compressed-tar",
    "application/x-zstd-compressed-tar",
    "application/gzip",
    "application/x-bzip2",
    "application/x-xz",
    "application/zstd",
    "application/x-rar",
    "application/vnd.rar",
    "application/x-rar-compressed",
    "application/x-lzma",
    "application/x-cpio",
    "application/vnd.debian.binary-package",
    "application/x-rpm",
    "application/x-iso9660-image",
    "application/java-archive",
    "application/x-archive",
];

const DOCUMENTOS_PREFIXO: &[&str] = &[
    "application/vnd.oasis.opendocument",
    "application/vnd.openxmlformats",
    "application/vnd.ms-",
    "application/msword",
    "application/pdf",
    "application/epub",
    "application/rtf",
    "application/x-mobipocket",
    "text/markdown",
    "text/x-markdown",
    "text/csv",
    "application/vnd.comicbook",
];

const CODIGO: &[&str] = &[
    "text/x-python",
    "text/x-python3",
    "application/x-shellscript",
    "text/x-shellscript",
    "application/javascript",
    "text/javascript",
    "application/json",
    "text/x-csrc",
    "text/x-chdr",
    "text/x-c++src",
    "text/x-c++hdr",
    "text/x-java",
    "text/x-rust",
    "text/x-go",
    "text/rust",
    "text/x-kotlin",
    "application/x-php",
    "text/x-php",
    "text/html",
    "text/css",
    "application/xml",
    "text/xml",
    "application/x-yaml",
    "text/x-yaml",
    "application/yaml",
    "application/toml",
    "text/x-toml",
    "text/x-qml",
    "text/x-cmake",
    "text/x-makefile",
    "application/sql",
    "text/x-sql",
    "application/x-ruby",
    "text/x-lua",
    "text/x-csharp",
    "application/typescript",
    "text/x-typescript",
    "application/x-desktop",
    "text/x-patch",
    "text/x-diff",
    "application/x-perl",
    "application/x-gdscript",
    "text/x-gdscript",
    "application/x-godot-scene",
    "text/x-tex",
    "text/x-log",
    "application/x-ipynb+json",
    "text/x-dart",
    "text/x-swift",
    "text/x-scss",
    "text/x-sass",
];

const EXECUTAVEIS: &[&str] = &[
    "application/x-executable",
    "application/x-sharedlib",
    "application/x-pie-executable",
    "application/x-appimage",
    "application/vnd.appimage",
    "application/x-ms-dos-executable",
    "application/x-msdownload",
    "application/x-msi",
    "application/vnd.flatpak.ref",
];

pub fn group(mime: &str, is_dir: bool, executable: bool) -> &'static str {
    if is_dir {
        "pastas"
    } else if COMPACTADOS.contains(&mime) {
        "compactado"
    } else if CODIGO.contains(&mime) {
        "codigo"
    } else if mime.starts_with("image/") {
        "imagem"
    } else if mime.starts_with("video/") {
        "video"
    } else if mime.starts_with("audio/") {
        "audio"
    } else if DOCUMENTOS_PREFIXO.iter().any(|p| mime.starts_with(p)) || mime == "text/plain" {
        "documento"
    } else if mime.starts_with("text/") {
        "codigo"
    } else if EXECUTAVEIS.contains(&mime) || executable {
        "executavel"
    } else {
        "outro"
    }
}

pub fn code(ino: u64, dev: u64) -> String {
    format!("0x{:06X}", (ino ^ (dev << 7) ^ (dev >> 3)) & 0xFFFFFF)
}

pub fn fold(text: &str) -> String {
    if text.is_ascii() {
        return text.to_ascii_lowercase();
    }
    text.chars()
        .flat_map(char::to_lowercase)
        .nfkd()
        .filter(|&c| canonical_combining_class(c) == 0)
        .collect::<String>()
        .replace('ß', "ss")
        .replace('ς', "σ")
}

#[derive(Ord, PartialOrd, PartialEq, Eq)]
enum Part {
    Number(usize, String),
    Text(String),
}

pub fn natural(name: &str) -> impl Ord + use<> {
    // Significant digit count is the primary key, keeping arbitrarily long
    // numbers comparable without parsing them as bounded machine integers.
    let mut key = Vec::new();
    let name = fold(name);
    let mut rest = name.as_str();
    while let Some(first) = rest.chars().next() {
        let numeric = first.is_ascii_digit();
        let end = rest
            .find(|c: char| c.is_ascii_digit() != numeric)
            .unwrap_or(rest.len());
        let token = &rest[..end];
        if numeric {
            let digits = token.trim_start_matches('0');
            key.push(Part::Number(digits.len(), digits.to_owned()));
        } else {
            key.push(Part::Text(token.to_owned()));
        }
        rest = &rest[end..];
    }
    key
}

pub fn size(bytes: u64) -> String {
    let units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"];
    let mut value = bytes as f64;
    let mut unit = 0;
    while value >= 1024. && unit + 1 < units.len() {
        value /= 1024.;
        unit += 1;
    }
    let precision = usize::from(unit > 0 && value < 100.);
    format!("{value:.precision$} {}", units[unit])
}

pub fn date(timestamp: i64) -> String {
    if timestamp == 0 {
        return String::new();
    }
    Local
        .timestamp_opt(timestamp, 0)
        .single()
        .map(|d| d.format("%Y-%m-%d %H:%M").to_string())
        .unwrap_or_default()
}

pub fn brief(path: &str) -> String {
    if let Ok(home) = env::var("HOME")
        && let Some(rest) = path.strip_prefix(&home)
        && (rest.is_empty() || rest.starts_with('/'))
    {
        return format!("~{rest}");
    }
    path.to_string()
}

pub fn permissions(mode: u32) -> String {
    let mut out = String::with_capacity(9);
    for (shift, special, flag) in [(6, 0o4000, 's'), (3, 0o2000, 's'), (0, 0o1000, 't')] {
        let bits = mode >> shift;
        out.push(if bits & 4 != 0 { 'r' } else { '-' });
        out.push(if bits & 2 != 0 { 'w' } else { '-' });
        out.push(match (mode & special != 0, bits & 1 != 0) {
            (true, true) => flag,
            (true, false) => flag.to_ascii_uppercase(),
            (false, true) => 'x',
            (false, false) => '-',
        });
    }
    out
}

pub fn quoted(text: &str) -> String {
    const QUOTE: &AsciiSet = &NON_ALPHANUMERIC
        .remove(b'/')
        .remove(b'.')
        .remove(b'-')
        .remove(b'_')
        .remove(b'~');
    utf8_percent_encode(text, QUOTE).to_string()
}

// QUrl::fromLocalFile(...).toString() preserves spaces and Unicode in the
// display URL. Providers, unlike this display role, require full escaping.
fn display_url(path: &str) -> String {
    let mut output = String::from(if path.starts_with('/') {
        "file://"
    } else {
        "file:"
    });
    for c in path.chars() {
        if c.is_ascii_control() || "\"#%<>?[\\]^`{|}".contains(c) {
            let _ = write!(output, "%{:02X}", c as u32);
        } else {
            output.push(c);
        }
    }
    output
}

pub fn tags(path: &str) -> Value {
    let attr = |name: &str| {
        let v = xattr::get_deref(path, name)
            .ok()
            .flatten()
            .unwrap_or_default();
        String::from_utf8_lossy(&v).into_owned()
    };
    let tags = attr("user.xdg.tags");
    let tags: Vec<_> = tags
        .split(',')
        .map(str::trim)
        .filter(|t| !t.is_empty())
        .collect();
    let rating = attr("user.baloo.rating")
        .trim()
        .parse::<i32>()
        .unwrap_or(0)
        .clamp(0, 10);
    json!({"tags": tags, "avaliacao": rating, "comentario": attr("user.xdg.comment")})
}

pub fn read(path: &str) -> Result<Value, String> {
    let file = Path::new(path);
    let name = file.file_name().and_then(|n| n.to_str()).unwrap_or(path);
    let parent = file.parent().and_then(|p| p.to_str()).unwrap_or("/");
    let link_meta = fs::symlink_metadata(file).map_err(|e| e.to_string())?;
    let link = link_meta.is_symlink();
    let target = link
        .then(|| fs::read_link(file).ok())
        .flatten()
        .unwrap_or_default();
    let target_meta = link.then(|| file.metadata().ok()).flatten();
    let broken = link && target_meta.is_none();
    let meta = target_meta.as_ref().unwrap_or(&link_meta);
    let dir = meta.is_dir();
    let executable = meta.is_file() && meta.mode() & 0o111 != 0;
    let (mut mime, description, mut icon, mut generic) = crate::mime(path);
    if dir {
        mime = "inode/directory".into();
        icon = crate::desktop::xdg_icon(path).into();
        generic = "folder".into();
    } else if broken {
        mime = "inode/symlink".into();
        icon = "emblem-symbolic-link".into();
        generic = "text-x-generic".into();
    }
    for field in [&mut icon, &mut generic] {
        if field.is_empty() {
            *field = "text-x-generic".into();
        }
    }
    let thumbnail = if !dir
        && meta.is_file()
        && ((mime.starts_with("image/") && mime != "image/x-icns")
            || mime.starts_with("video/")
            || mime == "application/pdf")
    {
        format!("image://miniatura/{}?m={}", quoted(path), meta.mtime())
    } else {
        String::new()
    };
    let mut item = json!({
        "nome": name,
        "caminho": path,
        "url": display_url(path),
        "ehPasta": dir,
        "ehLink": link,
        "alvoLink": target.to_string_lossy(),
        "oculto": name.starts_with('.'),
        "tamanho": if dir {-1} else {meta.size() as i64},
        "tamanhoTexto": if dir {String::new()} else {size(meta.size())},
        "modificado": meta.mtime().saturating_mul(1000).saturating_add(meta.mtime_nsec()/1_000_000),
        "modificadoTexto": date(meta.mtime()),
        "mime": mime,
        "tipo": if description.is_empty() {&mime} else {&description},
        "grupo": group(&mime, dir, executable),
        "icone": icon,
        "iconeUrl": format!("image://icone/{}?g={}", quoted(&icon), quoted(&generic)),
        "miniatura": thumbnail,
        "filhos": -1,
        "filhosLimite": false,
        "subpastas": [],
        "subpastasTotal": -1,
        "arquivosTotal": -1,
        "subpastasEstado": "",
        "codigo": code(link_meta.ino(),link_meta.dev()),
        "permissoes": permissions(meta.mode()),
        "legivel": access(path, Access::READ_OK).is_ok(),
        "gravavel": access(path, Access::WRITE_OK).is_ok(),
        "selecionado": false,
        "pastaPai": parent,
        "local": brief(parent),
        "origem": "",
        "apagadoEm": "",
        "secao": "",
    });
    if let (Some(map), Value::Object(extra)) = (item.as_object_mut(), tags(path)) {
        map.extend(extra);
    }
    Ok(item)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn size_units_and_rounding() {
        for (bytes, en) in [
            (0, "0 B"),
            (1023, "1023 B"),
            (1024, "1.0 KiB"),
            (1280, "1.2 KiB"),
            (100 * 1024, "100 KiB"),
            (1024 * 1024, "1.0 MiB"),
            (1 << 50, "1.0 PiB"),
        ] {
            assert_eq!(size(bytes), en);
        }
    }

    #[test]
    fn mode_includes_special_bits() {
        assert_eq!(permissions(0o1777), "rwxrwxrwt");
        assert_eq!(permissions(0o6644), "rwSr-Sr--");
        assert_eq!(permissions(0o4755), "rwsr-xr-x");
        assert_eq!(permissions(0o1000), "--------T");
    }

    #[test]
    fn order_is_numeric_case_and_accent_insensitive() {
        assert!(natural("Árvore2") < natural("arvore10"));
        assert!(natural("résumé2") == natural("Resume002"));
        assert!(natural("a999999999999999999999999999999") > natural("a23"));
        assert_eq!(fold("Straße"), fold("STRASSE"));
    }

    #[test]
    fn urls_escape_provider_paths() {
        assert_eq!(quoted("/tmp/hey #á?.png"), "/tmp/hey%20%23%C3%A1%3F.png");
        assert_eq!(
            display_url("/tmp/hey #á?.png"),
            "file:///tmp/hey %23á%3F.png"
        );
    }

    #[test]
    fn priority_of_mime_over_exec_bits() {
        assert_eq!(group("text/x-rust", false, true), "codigo");
        assert_eq!(group("application/zip", false, true), "compactado");
        assert_eq!(group("text/plain", false, true), "documento");
        assert_eq!(group("application/octet-stream", false, true), "executavel");
        assert_eq!(group("image/jpeg", false, true), "imagem");
        assert_eq!(group("inode/directory", true, true), "pastas");
    }
}
