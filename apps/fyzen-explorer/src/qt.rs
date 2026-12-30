//! Only owned values cross threads. Qt objects stay on the GUI thread.
use serde_json::Value;

#[cxx::bridge]
mod ffi {
    // SAFETY: signatures match qt.hpp. The Qt adapter copies borrowed strings
    // before scheduling asynchronous work, and never retains Rust pointers.
    unsafe extern "C++" {
        include!("qt.hpp");
        fn launch(options: &str) -> i32;
        fn mime_info(path: &str) -> Vec<String>;
        fn dimensions(path: &str) -> Vec<i32>;
        fn send_partial(result: &str);
        fn is_cancelled() -> bool;
    }
    extern "Rust" {
        fn dispatch(method: &str, args: &str) -> String;
    }
}

pub use ffi::launch;

// Inside the administrator helper the window is on the other end of a socket.
pub fn cancelled() -> bool {
    crate::admin::cancelled().unwrap_or_else(ffi::is_cancelled)
}

pub fn partial(result: Value) {
    if !crate::admin::partial(&result) {
        ffi::send_partial(&result.to_string())
    }
}
pub fn mime(path: &str) -> (String, String, String, String) {
    let mut iter = ffi::mime_info(path).into_iter();
    let mut next = || iter.next().unwrap_or_default();
    (next(), next(), next(), next())
}
pub fn image_size(path: &str) -> (i32, i32) {
    // Image plugins have no business running as root.
    if crate::admin::elevated() {
        return (0, 0);
    }
    match ffi::dimensions(path).as_slice() {
        [w, h] => (*w, *h),
        _ => (0, 0),
    }
}

fn dispatch(method: &str, args: &str) -> String {
    let result = std::panic::catch_unwind(|| {
        let args = serde_json::from_str(args).map_err(|e| e.to_string())?;
        crate::call(method, &args)
    })
    .unwrap_or_else(|_| Err(format!("Unexpected error in {method}")));
    match result {
        Ok(value) => format!("[{value}]"),
        Err(msg) => format!("[null,{}]", Value::String(msg)),
    }
}
