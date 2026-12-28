//! Only owned text crosses threads. Qt objects stay on the GUI thread.
#[cxx::bridge]
mod ffi {
    // SAFETY: signatures match qt.hpp. The adapter copies what it is lent
    // before it hands it on, and never keeps a pointer into Rust.
    unsafe extern "C++" {
        include!("qt.hpp");
        fn launch(options: &str) -> i32;
        fn deliver(line: &str);
    }
    extern "Rust" {
        fn say(line: &str);
        fn begin();
    }
}
pub use ffi::{deliver, launch};

fn say(line: &str) {
    crate::say(line);
}
fn begin() {
    crate::begin();
}
