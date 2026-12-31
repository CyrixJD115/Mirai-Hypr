//! What `den_core::style` makes of settings, for tests that hold the shell's own
//! reading of the table against it: a JSON array of settings in, one of styles out.

use serde_json::{Map, Value};

fn main() {
    let all: Vec<Map<String, Value>> = serde_json::from_reader(std::io::stdin()).expect("a JSON array of objects, as in hypr-shell.json");
    println!("{}", all.iter().map(den_core::style::of).map(Value::Object).collect::<Value>());
}
