//! Copy a widget package, independently of its placed instances.
use super::{Type, check_folder, own_dir};
use serde_json::{Map, Value};
use std::fs::{self, File};
use std::io::{self, Write};
use std::os::unix::fs::{OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};

pub fn fork(types: &[Type], kind: &str, name: &str) -> Result<PathBuf, String> {
    fork_into(types, kind, name, &own_dir())
}

fn fork_into(types: &[Type], kind: &str, name: &str, root: &Path) -> Result<PathBuf, String> {
    let source = types.iter().find(|t| t.name == kind).ok_or_else(|| format!("no widget '{kind}', see den widget types"))?;
    source.ensure_ready()?;
    let id = crate::plain_name(name).ok_or("give the copy a name with letters or numbers (up to 60 characters)")?;
    if types.iter().any(|t| t.name == id) {
        return Err(format!("there is already a widget '{id}'"));
    }
    let dir = root.join(&id);
    fs::create_dir_all(root).map_err(|e| format!("{}: {e}", root.display()))?;
    // create_dir and create_new reserve each path atomically. If another
    // writer wins, remove only entries we created, never their directory.
    let mut made = vec![];
    let result = copy(&source.folder, &dir, Some((&id, name.trim())), &mut made)
        .map_err(|e| format!("cannot fork '{kind}' into {}: {e}", dir.display()))
        .and_then(|_| check_folder(&dir)?.ensure_ready());
    if let Err(error) = result {
        for path in made.iter().rev() {
            let _ = if path.is_dir() { fs::remove_dir(path) } else { fs::remove_file(path) };
        }
        return Err(error);
    }
    Ok(dir)
}

fn copy(from: &Path, to: &Path, rename: Option<(&str, &str)>, made: &mut Vec<PathBuf>) -> io::Result<()> {
    if !from.symlink_metadata()?.is_dir() {
        return Err(io::Error::other(format!("expected a directory, not a link at {}", from.display())));
    }
    fs::create_dir(to)?;
    made.push(to.to_owned());
    for entry in fs::read_dir(from)? {
        let entry = entry?;
        let name = entry.file_name();
        let path = to.join(&name);
        let kind = entry.file_type()?;
        if kind.is_dir() {
            if !name.as_encoded_bytes().starts_with(b".") {
                copy(&entry.path(), &path, None, made)?;
            }
            continue;
        }
        if !kind.is_file() {
            return Err(io::Error::other(format!("cannot copy a link or special file: {}", entry.path().display())));
        }
        let mut input = File::options().read(true).custom_flags(libc::O_NOFOLLOW).open(entry.path())?;
        let mut output = File::create_new(&path)?;
        made.push(path);
        if let Some((id, title)) = rename.filter(|_| name == "widget.json") {
            // Keep author metadata and custom fields Den doesn't know about.
            let mut manifest: Map<String, Value> = serde_json::from_reader(input)?;
            manifest.insert("title".into(), title.into());
            if manifest.contains_key("name") {
                manifest.insert("name".into(), id.into());
            }
            serde_json::to_writer_pretty(&mut output, &manifest)?;
            writeln!(output)?;
        } else {
            io::copy(&mut input, &mut output)?;
            // Scripts still run and even a read-only installed copy is editable.
            if input.metadata()?.permissions().mode() & 0o111 != 0 {
                output.set_permissions(fs::Permissions::from_mode(0o700))?;
            }
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::symlink;

    fn package(test: &str) -> (PathBuf, Type) {
        let root = std::env::temp_dir().join(format!("den-fork-{}-{test}", std::process::id()));
        fs::create_dir(&root).unwrap();
        let src = root.join("original");
        fs::create_dir(&src).unwrap();
        fs::write(src.join("widget.json"), r#"{"title":"Original","name":"original","author":"Test","options":[{"key":"a","title":"A","kind":"switch","default":true}]}"#).unwrap();
        fs::write(src.join("Widget.qml"), "import qs.widgets\nBase {}").unwrap();
        (root, check_folder(&src).unwrap())
    }

    #[test]
    fn copies_helpers_and_custom_metadata_without_changing_the_source() {
        let (root, mut t) = package("independent");
        t.own = false;
        let src = t.folder.clone();
        fs::create_dir_all(src.join("parts/.git")).unwrap();
        fs::write(src.join("parts/Button.qml"), "Item {}").unwrap();
        fs::write(src.join("parts/widget.json"), "{}").unwrap();
        let dir = fork_into(&[t], "original", "  My copy  ", &root).unwrap();
        assert_eq!(dir, root.join("my-copy"));
        assert!(!dir.join("parts/.git").exists());
        assert_eq!(fs::read_to_string(dir.join("parts/Button.qml")).unwrap(), "Item {}");
        assert_eq!(fs::read_to_string(dir.join("parts/widget.json")).unwrap(), "{}");
        let manifest: Value = serde_json::from_reader(File::open(dir.join("widget.json")).unwrap()).unwrap();
        assert_eq!(manifest["title"], "My copy");
        assert_eq!(manifest["name"], "my-copy");
        assert_eq!(manifest["author"], "Test");
        assert_eq!(manifest["options"][0]["default"], true);
        fs::write(dir.join("Widget.qml"), "Changed").unwrap();
        assert_eq!(fs::read_to_string(src.join("Widget.qml")).unwrap(), "import qs.widgets\nBase {}");
        assert_eq!(check_folder(&src).unwrap().title, "Original");
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn a_stale_catalog_cannot_overwrite_another_fork_or_existing_folder() {
        let (root, t) = package("occupied");
        let types = [t];
        let dir = fork_into(&types, "original", "Other", &root).unwrap();
        fs::write(dir.join("Widget.qml"), "Keep me").unwrap();
        assert!(fork_into(&types, "original", "Other", &root).is_err());
        assert_eq!(fs::read_to_string(dir.join("Widget.qml")).unwrap(), "Keep me");
        fs::create_dir(root.join("empty")).unwrap();
        assert!(fork_into(&types, "original", "Empty", &root).is_err());
        assert!(root.join("empty").is_dir());
        assert!(fork_into(&types, "original", "Original", &root).is_err());
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn links_and_incomplete_packages_leave_nothing_behind() {
        let (root, t) = package("incomplete");
        let types = [t];
        let link = root.join("original/link");
        symlink(root.join("original/Widget.qml"), &link).unwrap();
        assert!(fork_into(&types, "original", "Copy", &root).unwrap_err().contains("link"));
        assert!(!root.join("copy").exists());
        fs::remove_file(link).unwrap();
        fs::remove_file(root.join("original/Widget.qml")).unwrap();
        assert!(fork_into(&types, "original", "Copy", &root).unwrap_err().contains("Widget.qml"));
        assert!(!root.join("copy").exists());
        fs::remove_dir_all(root).unwrap();
    }
}
