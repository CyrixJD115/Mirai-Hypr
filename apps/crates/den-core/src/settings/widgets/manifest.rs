//! Validate a widget before the shell or Den builds controls from its options.
use super::{Kind, Opt, Type, api, glass};
use serde_json::{Value, json};
use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};

impl Opt {
    pub(super) fn check(&self, value: &Value) -> Result<Value, String> {
        let Kind::Number { min, max, step, .. } = self.kind else {
            return self.kind.check(value);
        };
        if min >= max || step <= 0.0 || !((max - min) / step).is_finite() {
            return Err("min must be below max and step must be positive".into());
        }
        let n = value.as_f64().ok_or("must be a number")?;
        if n < min - 1e-9 || n > max + 1e-9 {
            return Err(format!("must be from {min} to {max}"));
        }
        // The widget slider starts at min, which need not be a multiple of step.
        let snapped = min + ((n - min) / step).round() * step;
        let n = ((snapped * 1e4).round() / 1e4).clamp(min, max);
        Ok(if n.fract() == 0.0 { json!(n as i64) } else { json!(n) })
    }
}

impl Type {
    /// Check a proposed widget manifest before writing any files.
    pub fn validate(&self) -> Result<(), String> {
        if self.api != api() {
            return Err(format!("unsupported widget API {} (expected {})", self.api, api()));
        }
        if self.title.trim().is_empty() {
            return Err("title cannot be empty".into());
        }
        if !matches!(self.back.as_str(), "none" | "glass" | "solid") {
            return Err("back must be none, glass or solid".into());
        }
        let mut options = HashMap::new();
        for opt in &self.options {
            let key = opt.key.as_str();
            if key.trim().is_empty() || opt.title.trim().is_empty() {
                return Err(format!("option '{key}' needs a key and title"));
            }
            if matches!(key, "x" | "y" | "scale" | "turn" | "tilt" | "lean" | "locked" | "pin" | "through" | "away" | "spot" | "opacity" | "tone" | "back" | "screen" | "__proto__" | "constructor") {
                return Err(format!("option '{key}' uses a reserved key"));
            }
            if options.insert(key, opt).is_some() {
                return Err(format!("duplicate option '{key}'"));
            }
            match &opt.kind {
                Kind::Places | Kind::Parts { .. } | Kind::Curve => return Err(format!("option '{key}' needs a widget control (switch, number, choice, color or text)")),
                Kind::Choice { of } => {
                    if of.is_empty() {
                        return Err(format!("option '{key}' needs at least one choice"));
                    }
                    for (i, (value, label)) in of.iter().enumerate() {
                        if label.trim().is_empty() || !matches!(value, Value::Bool(_) | Value::Number(_) | Value::String(_)) {
                            return Err(format!("option '{key}' needs a string, number or boolean and a label for each choice"));
                        }
                        if of[..i].iter().any(|(other, _)| other == value) {
                            return Err(format!("option '{key}' repeats choice {value}"));
                        }
                    }
                }
                _ => {}
            }
            opt.check(&opt.default).map_err(|e| format!("option '{key}' default: {e}"))?;
        }
        // Forward references work. A typo or a cycle could hide a control forever.
        for opt in &self.options {
            let mut seen = HashSet::new();
            let mut current = opt;
            while let Some((key, value)) = &current.when {
                if !seen.insert(&current.key) {
                    return Err(format!("option '{}' has a circular when condition", opt.key));
                }
                let parent = options.get(key.as_str()).ok_or_else(|| format!("option '{}' refers to unknown option '{key}' in when", current.key))?;
                parent.check(value).map_err(|e| format!("option '{}' when '{key}': {e}", current.key))?;
                current = parent;
            }
        }
        Ok(())
    }

    pub fn ensure_ready(&self) -> Result<(), String> {
        match &self.broken {
            Some(error) => Err(format!("{}: {error}", self.folder.display())),
            None => Ok(()),
        }
    }
}

fn source(folder: &Path, file: &str) -> Result<String, String> {
    let path = folder.join(file);
    if !path.is_file() {
        return Err(format!("missing {file}"));
    }
    let text = std::fs::read_to_string(path).map_err(|e| format!("{file}: {e}"))?;
    if text.trim().is_empty() {
        return Err(format!("{file} is empty"));
    }
    Ok(text)
}

pub(super) fn read(folder: &Path, own: bool, about: &str) -> Option<Type> {
    let name = folder.file_name()?.to_str()?.to_owned();
    let parsed = source(folder, about).and_then(|text| serde_json::from_str::<Type>(&text).map_err(|e| format!("{about}: {e}")));
    let mut t = parsed.unwrap_or_else(|error| Type {
        name: String::new(), api: api(), category: String::new(), keywords: vec![],
        title: name.clone(), help: String::new(), symbol: String::new(),
        options: vec![], back: glass(), own, folder: PathBuf::new(), broken: Some(error),
    });
    (t.name, t.own, t.folder) = (name, own, folder.to_owned());
    Some(t)
}

pub(super) fn widget(folder: &Path, own: bool) -> Option<Type> {
    let mut t = read(folder, own, "widget.json")?;
    if t.broken.is_none() {
        t.broken = t.validate().map_err(|e| format!("widget.json: {e}")).and_then(|_| source(folder, "Widget.qml")).err();
    }
    if t.broken.is_some() {
        // Keep the entry visible for diagnosis. Never build a malformed slider.
        t.options.clear();
        if t.title.trim().is_empty() {
            t.title.clone_from(&t.name);
        }
    }
    Some(t)
}

/// Inspect a package outside the catalog without installing or executing it.
pub fn check_folder(folder: &Path) -> Result<Type, String> {
    let path = folder.canonicalize().map_err(|e| format!("{}: {e}", folder.display()))?;
    if !path.is_dir() {
        return Err(format!("{} is not a folder", path.display()));
    }
    widget(&path, true).ok_or_else(|| format!("{} needs a UTF-8 folder name", path.display()))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parse(value: Value) -> Type {
        serde_json::from_value(value).unwrap()
    }

    #[test]
    fn api_one_and_search_metadata_are_optional() {
        let t = parse(json!({"title":"Legacy"}));
        assert_eq!(t.api, 1);
        assert!(t.category.is_empty() && t.keywords.is_empty());
        t.validate().unwrap();
        let t = parse(json!({"title":"Stats","category":"Gaming","keywords":["fps","cpu"]}));
        assert_eq!(t.category, "Gaming");
        assert_eq!(t.keywords, ["fps","cpu"]);
        assert!(parse(json!({"title":"Future","api":2})).validate().unwrap_err().contains("API"));
    }

    #[test]
    fn only_usable_controls_reach_the_catalog() {
        let toggle = json!({"key":"enabled","title":"Show","kind":"switch","default":true});
        for (options, hint) in [
            (json!([toggle, toggle]), "duplicate"),
            (json!([{"key":"opacity","title":"A","kind":"switch","default":true}]), "reserved"),
            (json!([{"key":"a","title":"A","kind":"switch","default":"yes"}]), "default"),
            (json!([{"key":"a","title":"A","kind":"number","min":0,"max":1,"step":0,"default":0}]), "step"),
            (json!([{"key":"a","title":"A","kind":"number","min":2,"max":1,"step":1,"default":1}]), "min"),
            (json!([{"key":"a","title":"A","kind":"choice","of":[["a","A"],["a","B"]],"default":"a"}]), "repeats"),
            (json!([{"key":"a","title":"A","kind":"switch","when":["b",true],"default":false}]), "unknown"),
            (json!([{"key":"a","title":"A","kind":"switch","when":["enabled","yes"],"default":false}, toggle]), "when"),
            (json!([{"key":"a","title":"A","kind":"switch","when":["b",true],"default":true},
                    {"key":"b","title":"B","kind":"switch","when":["a",true],"default":true}]), "circular"),
        ] {
            let error = parse(json!({"title":"Demo","options":options})).validate().unwrap_err();
            assert!(error.contains(hint), "{error}");
        }
        parse(json!({"title":"Demo","options":[
            {"key":"a","title":"A","kind":"text","when":["enabled",true],"default":"Hello"}, toggle
        ]})).validate().unwrap();
    }

    #[test]
    fn sliders_start_at_the_minimum_and_stay_in_bounds() {
        let option: Opt = serde_json::from_value(json!({"key":"size","title":"Size","kind":"number","min":1,"max":8,"step":2,"default":3})).unwrap();
        assert_eq!(option.check(&json!(1)).unwrap(), json!(1));
        assert_eq!(option.check(&json!(4)).unwrap(), json!(5));
        assert_eq!(option.check(&json!(8)).unwrap(), json!(8));
        assert!(option.check(&json!(10)).is_err());
    }

    #[test]
    fn incomplete_folders_stay_visible_for_repair() {
        let dir = std::env::temp_dir().join(format!("den-widget-check-{}", std::process::id()));
        std::fs::create_dir(&dir).unwrap();
        let problem = || check_folder(&dir).unwrap().ensure_ready().unwrap_err();
        assert!(problem().contains("widget.json"));
        std::fs::write(dir.join("widget.json"), r#"{"title":"Demo"}"#).unwrap();
        assert!(problem().contains("Widget.qml"));
        std::fs::write(dir.join("Widget.qml"), "  ").unwrap();
        assert!(problem().contains("empty"));
        std::fs::write(dir.join("Widget.qml"), "import qs.widgets\nBase {}").unwrap();
        check_folder(&dir).unwrap().ensure_ready().unwrap();
        std::fs::write(dir.join("widget.json"), "{").unwrap();
        assert!(problem().contains("widget.json"));
        std::fs::remove_dir_all(dir).unwrap();
    }
}
