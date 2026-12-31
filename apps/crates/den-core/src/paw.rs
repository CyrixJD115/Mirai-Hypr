//! What Pawprint does as long as nobody chose otherwise. Den's catalogue has the
//! choices, `paw-core` reads them.

use serde_json::{Value, json};

/// By the name in the catalogue, `desktop:paw…`.
pub fn default(id: &str) -> Value {
    match id.trim_start_matches("desktop:") {
        "pawAfter" => json!("edit"),
        "pawName" => json!("{date}_{time}"),
        "pawFormat" => json!("png"),
        "pawQuality" => json!(90),
        "pawPointer" | "pawShadow" => json!(false),
        "pawBorder" => json!(true),
        "pawDelay" => json!(0),
        "pawFilm" => json!("mp4"),
        "pawFps" => json!(60),
        "pawSound" => json!("desktop"),
        _ => Value::Null,
    }
}
