//! What stands in a picture. Everything is read on this computer.

use image::{RgbaImage, imageops};

/// The words, read by tesseract.
pub fn words(im: &RgbaImage) -> Result<String, String> {
    // It reads small letters better when they are larger.
    let big = imageops::resize(im, im.width() * 2, im.height() * 2, imageops::FilterType::Triangle);
    let text = String::from_utf8_lossy(&crate::feed("tesseract", &["-", "-"], &crate::keep::png(&big)?)?).trim().to_owned();
    if text.is_empty() { Err("there are no words that can be read".into()) } else { Ok(text) }
}

/// What QR and bar codes in it say.
pub fn codes(_im: &RgbaImage) -> Result<Vec<String>, String> {
    Err("codes cannot be read yet".into())
}
