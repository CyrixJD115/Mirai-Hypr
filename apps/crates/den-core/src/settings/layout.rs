//! Serialise edits of widgets.json across Den processes. Lock a sibling:
//! desktop::write replaces the layout inode on every successful save.

use super::{Store, Widget};
use std::collections::HashSet;
use std::fs::{self, File};
use std::path::Path;

fn lock(config: &Path) -> Result<File, String> {
    let dir = config.join("furarchy");
    let open = || {
        fs::create_dir_all(&dir)?;
        let f = File::options().create(true).append(true).open(dir.join(".widgets.lock"))?;
        f.lock()?;
        Ok(f)
    };
    open().map_err(|e: std::io::Error| format!("cannot lock widgets.json: {e}"))
}

pub(super) fn validate(items: &[Widget]) -> Result<(), String> {
    let mut ids = HashSet::new();
    for w in items {
        if w.id.trim().is_empty() || w.kind.trim().is_empty() {
            return Err("widgets.json needs an id and kind for each widget".into());
        }
        if !ids.insert(&w.id) {
            return Err(format!("widgets.json has two widgets named '{}'", w.id));
        }
        for (key, n, min, max) in [
            ("x", w.x, 0., 1.), ("y", w.y, 0., 1.), ("scale", w.scale, 0.3, 4.),
            ("opacity", w.opacity, 0.1, 1.), ("turn", w.turn, -180., 180.),
            ("lean", w.lean, -60., 60.), ("tilt", w.tilt, -60., 60.),
        ] {
            if !(min..=max).contains(&n) {
                return Err(format!("widgets.json: {} {key} must be between {min} and {max}", w.id));
            }
        }
    }
    Ok(())
}

impl Store {
    pub fn list_widgets() -> Result<Vec<Widget>, String> {
        Self::read_layout(&crate::config_dir().join("furarchy/widgets.json"))
    }

    pub(super) fn read_layout(path: &Path) -> Result<Vec<Widget>, String> {
        let bytes = match fs::read(path) {
            Ok(bytes) => bytes,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(vec![]),
            Err(e) => return Err(format!("widgets.json: {e}")),
        };
        let items: Vec<Widget> = serde_json::from_slice(&bytes).map_err(|e| format!("widgets.json: {e}"))?;
        validate(&items)?;
        Ok(items)
    }

    /// Take the lock *before* reading the layout and undo history. The CLI
    /// must pick IDs from the previous writer's result, even for rapid adds.
    pub fn widget_editor() -> Result<Self, String> {
        let guard = lock(&crate::config_dir())?;
        let mut store = Self::open();
        store.widgets = Self::read_layout(&store.widgets_file())?;
        store.widget_lock = Some(guard);
        Ok(store)
    }

    /// A long-lived window may already have a snapshot. Never replace a newer
    /// layout with it, or turn a temporarily malformed file into an empty one.
    pub(super) fn begin_layout_change(&mut self) -> Result<(), String> {
        if self.widget_lock.is_none() {
            let guard = lock(&self.config)?;
            if self.widgets != Self::read_layout(&self.widgets_file())? {
                return Err("The widget layout changed elsewhere. Refresh and try again.".into());
            }
            self.widget_lock = Some(guard);
        }
        Ok(())
    }

    /// Only walk adjacent widget edits. Never undo an unrelated Den action
    /// just because the user pressed Ctrl+Z in the desktop editor.
    pub fn widget_history(&mut self, redo: bool) -> Result<String, String> {
        let next = if redo { self.history.undone.last() } else { self.history.done.last() };
        let c = next.filter(|c| c.id == "widgets").ok_or("no adjacent widget edit in Den history")?;
        let expected = if redo { &c.before } else { &c.after };
        let before: Vec<Widget> = serde_json::from_value(expected.clone()).map_err(|e| e.to_string())?;
        if before != self.widgets {
            return Err("widgets.json has changed outside Den".into());
        }
        if redo { self.redo() } else { self.undo() }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_stale_or_partial_layout_is_never_written_back() {
        let dir = std::env::temp_dir().join(format!("den-layout-{}", std::process::id()));
        let open = || Store::at(dir.join("config"), dir.join("state"), false);
        let mut first = open();
        let mut stale = open();
        let mut note = Widget { id: "note".into(), kind: "note".into(), ..Widget::default() };
        first.set_widgets("Add note", &[note.clone()]).unwrap();
        first.flush_checked().unwrap();
        note.x = 0.3;
        assert!(stale.set_widgets("Move note", &[note]).is_err());
        stale.read_again();
        assert_eq!(stale.widgets()[0].x, 0.5);
        fs::write(first.widgets_file(), "[").unwrap();
        stale.read_again();
        assert_eq!(stale.widgets(), first.widgets());
        assert!(stale.set_widgets("Remove", &[]).is_err());
        assert_eq!(fs::read_to_string(first.widgets_file()).unwrap(), "[");
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn a_failed_save_does_not_record_a_phantom_undo() {
        let dir = std::env::temp_dir().join(format!("den-layout-write-{}", std::process::id()));
        let mut s = Store::at(dir.join("config"), dir.join("state"), false);
        let note = Widget { id: "note".into(), kind: "note".into(), ..Widget::default() };
        s.set_widgets("Add", &[note]).unwrap();
        fs::create_dir(s.widgets_file()).unwrap();
        assert!(s.flush_checked().is_err());
        assert!(!s.history_file().exists());
        assert!(s.is_stale());
        fs::remove_dir_all(dir).unwrap();
    }
}
