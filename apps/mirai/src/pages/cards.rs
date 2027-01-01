//! What two pages of settings have beside their rows: a way to hear the desktop
//! on Hologram, and Fyzen Explorer itself on its page.

use crate::den::call;
use crate::{Shared, light};
use den_core::{fyzen, voice};
use rt::App;
use serde_json::{Value, json};

pub fn add(mut app: App, s: &Shared) -> App {
    // Which voice there is, or why there is none.
    app = s.on(app, "voice.look", |den, _: Value| {
        Ok(match voice::found(&den.store) {
            Ok(voice::Engine::Piper) => json!({ "there": true, "words": "Piper speaks" }),
            Ok(voice::Engine::Espeak) => json!({ "there": true, "words": "eSpeak speaks" }),
            Err(e) => json!({ "there": false, "words": e }),
        })
    });
    // Both take as long as they last.
    app = s.slow(app, "voice.say", |s, _, _: Value| {
        s.lock().store.flush();
        call(&["voice", "say", "Good evening. All systems are ready."], true)
    });
    app = s.slow(app, "voice.startup", |s, _, _: Value| {
        s.lock().store.flush();
        call(&["startup"], true)
    });
    app = s.slow(app, "fyzen.look", |_, _, _: Value| Ok(fyzen::find().map(|f| f.title)));
    s.slow(app, "fyzen.open", |s, _, settings: bool| {
        s.lock().store.flush();
        let f = fyzen::find().ok_or("Fyzen Explorer is not there any more.")?;
        f.launch(if settings { &["--settings"] } else { &[] }, |path| light::child(path))
    })
}
