//! The pages that are more than rows of settings. Each has a file here, one in
//! `qml/pages` and one in `tests/pages`, and touches nothing of the others.
//! docs/NEW-DEN.md says how one is made.

use crate::Shared;
use crate::den::Den;
use rt::{App, Handle};
use serde_json::Value;
use std::path::PathBuf;
use std::sync::Arc;

mod agents;
mod animations;
mod backups;
mod cards;
mod dictation;
mod displays;
mod gaming;
mod keys;
mod lights;
mod login;
mod looks;
mod network;
mod performance;
mod phone;
mod plugins;
mod power;
mod reactions;
mod rules;
mod shots;
mod sound;
mod sounds;
mod themes;
mod updates;
mod walls;
mod widgets;

/// What a page knows between two commands lives in the type that implements this,
/// behind a lock of its own; its commands hold the same `Arc`.
pub trait Page: Send + Sync {
    /// It is opened: put what is already known into the state, quickly. What takes
    /// longer the page asks for itself, with a `.background` command.
    fn open(&self, _den: &mut Den, _rt: &Handle) {}
    /// The settings changed, here or elsewhere, while it is open; also right after `open`.
    fn show(&self, _den: &Den, _rt: &Handle) {}
    /// It is left: let go of what only it needs.
    fn left(&self, _den: &mut Den, _rt: &Handle) {}
    /// Files besides the settings that it shows and others may change.
    fn follow(&self, _den: &Den) -> Vec<PathBuf> {
        vec![]
    }
    /// What on it fits these words, in small letters, for the search. A hit has a `name`, a `place`, a
    /// `value` and the `row` that the page's `find` knows.
    fn find(&self, _den: &Den, _words: &str) -> Vec<Value> {
        vec![]
    }
    /// The window closes.
    fn finish(&self) {}
}

/// By the name in the list on the left.
pub type Pages = Vec<(&'static str, Arc<dyn Page>)>;

/// Every page with its commands.
pub fn add(mut app: App, s: &Shared) -> (App, Pages) {
    let mut all: Pages = vec![];
    app = themes::add(app, s, &mut all);
    app = walls::add(app, s, &mut all);
    app = looks::add(app, s, &mut all);
    app = animations::add(app, s, &mut all);
    app = keys::add(app, s, &mut all);
    app = rules::add(app, s, &mut all);
    app = performance::add(app, s, &mut all);
    app = sounds::add(app, s, &mut all);
    app = widgets::add(app, s, &mut all);
    app = agents::add(app, s, &mut all);
    app = reactions::add(app, s, &mut all);
    app = plugins::add(app, s, &mut all);
    app = login::add(app, s, &mut all);
    app = displays::add(app, s, &mut all);
    app = sound::add(app, s, &mut all);
    app = network::add(app, s, &mut all);
    app = power::add(app, s, &mut all);
    app = updates::add(app, s, &mut all);
    app = backups::add(app, s, &mut all);
    app = shots::add(app, s, &mut all);
    app = gaming::add(app, s, &mut all);
    app = dictation::add(app, s, &mut all);
    app = lights::add(app, s, &mut all);
    app = phone::add(app, s, &mut all);
    app = cards::add(app, s);
    (app, all)
}

#[cfg(test)]
mod tests {
    use crate::nav::{self, How};

    #[test]
    fn every_page_of_its_own_is_in_the_list_once() {
        let s = crate::Shared::for_tests();
        let (_, all) = super::add(rt::App::new("org.mirai.Test", "Test"), &s);
        let listed: Vec<&str> = nav::all().filter(|e| matches!(e.how, How::Own(..))).map(|e| e.name).collect();
        for (name, _) in &all {
            assert_eq!(listed.iter().filter(|l| *l == name).count(), 1, "{name}");
        }
        assert_eq!(all.len(), listed.len());
        // Two of one name, and QML takes the one that the page did not mean.
        let qml = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("qml");
        for f in qml.join("pages").read_dir().unwrap().flatten() {
            assert!(!qml.join(f.file_name()).exists(), "{} is in qml as well", f.file_name().display());
        }
        for e in nav::all() {
            if let How::Own(file, ..) = e.how {
                assert!(std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join(format!("qml/pages/{file}.qml")).is_file(), "{file}");
            }
        }
    }
}
