//! Portal dialogs use the same worker queue, MIME detection and ordering as
//! Explorer. Filename filters are hints, never an authorization decision.
use super::*;
use glob::{MatchOptions, Pattern};

pub(super) fn target(input: &str, base: &str) -> Result<Value, String> {
    let path = resolve(input, base)
        .filter(|p| p.is_absolute())
        .ok_or("Enter a local file or folder path.")?;
    Ok(json!({"path":path, "directory":path.is_dir()}))
}

pub(super) fn create(base: &str, name: &str) -> Result<Value, String> {
    if !Path::new(base).is_absolute() || Path::new(name).file_name() != Some(name.as_ref()) {
        return Err("Enter a single folder name.".into());
    }
    let path = Path::new(base).join(name);
    fs::create_dir(&path).map_err(|e| e.to_string())?;
    Ok(json!(path))
}

pub(super) fn read(dir: &str, opts: &Value) -> Result<Value, String> {
    if !Path::new(dir).is_absolute() {
        return Err("Choose a local folder.".into());
    }
    let filter = &opts["filter"];
    let patterns = list(&filter["patterns"]);
    let mimes = list(&filter["mimeTypes"]);
    let globs: Vec<_> = patterns
        .iter()
        .filter_map(|p| Pattern::new(text(p)).ok())
        .collect();
    let matches = MatchOptions {
        case_sensitive: false,
        ..MatchOptions::new()
    };
    let mut result = scan(dir, opts)?;
    if let Some(rows) = result["rows"].as_array_mut() {
        rows.retain(|row| {
            if row["oculto"] == true && opts["hidden"] != true {
                return false;
            }
            if row["ehPasta"] == true {
                return true;
            }
            if opts["directory"] == true {
                return false;
            }
            let mime = text(&row["mime"]);
            (patterns.is_empty() && mimes.is_empty())
                || globs
                    .iter()
                    .any(|g| g.matches_with(text(&row["nome"]), matches))
                || mimes.iter().any(|m| {
                    let m = text(m);
                    m == "*/*"
                        || m == mime
                        || m.strip_suffix("/*").is_some_and(|kind| {
                            mime.split_once('/').is_some_and(|(group, _)| group == kind)
                        })
                })
        });
    }
    Ok(result["rows"].take())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn dialog_filters_keep_folders_and_handle_combined_rules() {
        let tmp = tempfile::tempdir().unwrap();
        let root = tmp.path().to_str().unwrap();
        for name in ["a.TXT", "b.png", "c.pdf", ".hidden.txt"] {
            fs::write(tmp.path().join(name), "").unwrap();
        }
        create(root, "inside").unwrap();
        let opts = json!({"filter":{"patterns":["*.[tT]xt"],"mimeTypes":["image/*"]}});
        let names = |opts: &Value| {
            read(root, opts)
                .unwrap()
                .as_array()
                .unwrap()
                .iter()
                .map(|r| r["nome"].clone())
                .collect::<Vec<_>>()
        };
        assert_eq!(names(&opts), ["inside", "a.TXT", "b.png"]);
        assert_eq!(names(&json!({"directory":true})), ["inside"]);
        assert_eq!(names(&json!({"hidden":true})).len(), 5);
        assert_eq!(target("inside", root).unwrap()["directory"], true);
        assert_eq!(target("a.TXT", root).unwrap()["directory"], false);
        for invalid in ["", ".", "..", "foo/bar", "../escape", "/tmp", "end/"] {
            assert!(create(root, invalid).is_err());
        }
        assert!(create(root, "inside").is_err());
    }
}
