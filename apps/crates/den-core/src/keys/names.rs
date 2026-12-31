//! What Hyprland calls a key. It goes by the sign that a key has without Shift
//! or any other modifier, in the first of the user's layouts; a window hears
//! which place on the keyboard was pressed, and which sign came of it.

use serde::Deserialize;
use std::ffi::{CString, c_char};
use xkbcommon_dl::{XkbCommon, xkb_context_flags, xkb_keymap, xkb_keymap_compile_flags, xkb_keysym_flags, xkb_rule_names, xkbcommon_option};

/// A key press as Qt tells of it.
#[derive(Clone, Copy, PartialEq, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Pressed {
    pub key: u32,
    /// The place on the keyboard. 0 when nobody knows.
    pub scan: u32,
    pub mods: u32,
}

const SHIFT: u32 = 0x0200_0000;
const CTRL: u32 = 0x0400_0000;
const ALT: u32 = 0x0800_0000;
const SUPER: u32 = 0x1000_0000;
const KEYPAD: u32 = 0x2000_0000;

/// As in Hyprland's `input:kb_…`.
#[derive(Clone, PartialEq, Debug, Default)]
pub struct Layout {
    pub rules: String,
    pub model: String,
    pub layout: String,
    pub variant: String,
    pub options: String,
}

impl Layout {
    pub fn of(s: &crate::settings::Store) -> Self {
        let get = |k: &str| s.get(&format!("hypr:input:kb_{k}")).as_str().unwrap_or_default().to_owned();
        Self { rules: get("rules"), model: get("model"), layout: get("layout"), variant: get("variant"), options: get("options") }
    }
}

impl Pressed {
    /// `SUPER + SHIFT + Q`. Nothing for a modifier alone, or a key without a name.
    pub fn spelled(&self, layout: &Layout) -> Option<String> {
        // Shift, Ctrl, Super, Alt, the locks, the other Supers, AltGr and its like.
        if matches!(self.key, 0x0100_0020..=0x0100_0026 | 0x0100_0053 | 0x0100_0054 | 0x0100_0056 | 0x0100_0057 | 0x0100_1103 | 0x0100_1120..=0x0100_117E) {
            return None;
        }
        let name = by_place(self, layout).or_else(|| by_sign(self))?;
        let mods = [(SUPER, "SUPER + "), (CTRL, "CTRL + "), (ALT, "ALT + "), (SHIFT, "SHIFT + ")];
        Some(mods.iter().filter(|(m, _)| self.mods & m != 0).map(|(_, n)| *n).collect::<String>() + &name)
    }
}

/// The same way of writing for all of them, as in the shortcuts that come with the desktop.
fn tidy(name: &str) -> String {
    match name {
        "Left" | "Right" | "Up" | "Down" => name.to_lowercase(),
        "space" => "Space".into(),
        "ISO_Left_Tab" => "Tab".into(),
        "Page_Up" => "Prior".into(),
        "Page_Down" => "Next".into(),
        n if n.len() == 1 => n.to_uppercase(),
        n => n.into(),
    }
}

/// From the place on the keyboard, with the library that Hyprland asks too.
fn by_place(p: &Pressed, l: &Layout) -> Option<String> {
    if p.scan < 9 {
        return None;
    }
    let xkb = xkbcommon_option()?;
    let words = [&l.rules, &l.model, &l.layout, &l.variant, &l.options].map(|w| CString::new(w.as_str()).unwrap_or_default());
    let [rules, model, layout, variant, options] = words.each_ref().map(|w| w.as_ptr());
    let names = xkb_rule_names { rules, model, layout, variant, options };
    // SAFETY: what these make is given back below, and `names` outlives the calls. Each may answer null.
    unsafe {
        let context = (xkb.xkb_context_new)(xkb_context_flags::XKB_CONTEXT_NO_FLAGS);
        if context.is_null() {
            return None;
        }
        let map = (xkb.xkb_keymap_new_from_names)(context, &raw const names, xkb_keymap_compile_flags::XKB_KEYMAP_COMPILE_NO_FLAGS);
        let name = if map.is_null() { None } else { sign(xkb, map, p) };
        if !map.is_null() {
            (xkb.xkb_keymap_unref)(map);
        }
        (xkb.xkb_context_unref)(context);
        name
    }
}

/// # Safety
/// `map` is a map of keys that lives.
unsafe fn sign(xkb: &XkbCommon, map: *mut xkb_keymap, p: &Pressed) -> Option<String> {
    let at = |layout: u32, level: u32| {
        let mut all: *const u32 = std::ptr::null();
        // SAFETY: the answer belongs to the map, and is as long as it says.
        let n = unsafe { (xkb.xkb_keymap_key_get_syms_by_level)(map, p.scan, layout, level, &raw mut all) };
        if n > 0 && !all.is_null() { unsafe { *all } } else { 0 }
    };
    let first = at(0, 0);
    if first == 0 {
        return None;
    }
    // Another program that types brings a keyboard of its own, where the places
    // mean something else. Then the sign that came of it is nowhere on this key.
    if let Some(came) = char::from_u32(p.key).filter(|_| p.key > 0x20 && p.key < 0x0100_0000) {
        let same = |sym: u32| char::from_u32(unsafe { (xkb.xkb_keysym_to_utf32)(sym) }).is_some_and(|c| c.to_uppercase().eq(came.to_uppercase()));
        let layouts = unsafe { (xkb.xkb_keymap_num_layouts_for_key)(map, p.scan) };
        let here = (0..layouts).any(|l| (0..unsafe { (xkb.xkb_keymap_num_levels_for_key)(map, p.scan, l) }).any(|v| same(at(l, v))));
        if !here {
            return None;
        }
    }
    let mut name = [0_u8; 64];
    // SAFETY: it writes no more than it is told there is room for.
    let n = unsafe { (xkb.xkb_keysym_get_name)(first, name.as_mut_ptr().cast::<c_char>(), name.len()) };
    let name = std::str::from_utf8(name.get(..usize::try_from(n).ok()?)?).ok()?;
    Some(tidy(name))
}

/// The signs of a keyboard as in the USA, without and with Shift.
const SIGNS: [(char, char, &str); 11] = [
    ('`', '~', "grave"), ('-', '_', "minus"), ('=', '+', "equal"), ('[', '{', "bracketleft"), (']', '}', "bracketright"), ('\\', '|', "backslash"),
    (';', ':', "semicolon"), ('\'', '"', "apostrophe"), (',', '<', "comma"), ('.', '>', "period"), ('/', '?', "slash"),
];
const DIGITS: &str = ")!@#$%^&*(";

/// Keys that write nothing, as Qt numbers them.
const NAMED: [(u32, &str); 54] = [
    (0x0100_0000, "Escape"), (0x0100_0001, "Tab"), (0x0100_0002, "Tab"), (0x0100_0003, "BackSpace"), (0x0100_0004, "Return"), (0x0100_0005, "KP_Enter"),
    (0x0100_0006, "Insert"), (0x0100_0007, "Delete"), (0x0100_0008, "Pause"), (0x0100_0009, "Print"), (0x0100_000A, "Print"), (0x0100_000B, "Clear"),
    (0x0100_0010, "Home"), (0x0100_0011, "End"), (0x0100_0012, "left"), (0x0100_0013, "up"), (0x0100_0014, "right"), (0x0100_0015, "down"), (0x0100_0016, "Prior"), (0x0100_0017, "Next"),
    (0x0100_0055, "Menu"), (0x0100_0058, "Help"),
    (0x0100_0061, "XF86Back"), (0x0100_0062, "XF86Forward"), (0x0100_0063, "XF86Stop"), (0x0100_0064, "XF86Refresh"),
    (0x0100_0070, "XF86AudioLowerVolume"), (0x0100_0071, "XF86AudioMute"), (0x0100_0072, "XF86AudioRaiseVolume"), (0x0100_0113, "XF86AudioMicMute"),
    (0x0100_0080, "XF86AudioPlay"), (0x0100_0081, "XF86AudioStop"), (0x0100_0082, "XF86AudioPrev"), (0x0100_0083, "XF86AudioNext"), (0x0100_0084, "XF86AudioRecord"), (0x0100_0085, "XF86AudioPause"), (0x0100_0086, "XF86AudioPlay"),
    (0x0100_0090, "XF86HomePage"), (0x0100_0091, "XF86Favorites"), (0x0100_0092, "XF86Search"), (0x0100_00A0, "XF86Mail"), (0x0100_00A1, "XF86AudioMedia"),
    (0x0100_00B2, "XF86MonBrightnessUp"), (0x0100_00B3, "XF86MonBrightnessDown"), (0x0100_00B4, "XF86KbdLightOnOff"), (0x0100_00B5, "XF86KbdBrightnessUp"), (0x0100_00B6, "XF86KbdBrightnessDown"),
    (0x0100_00B7, "XF86PowerOff"), (0x0100_00B9, "XF86Eject"), (0x0100_00CB, "XF86Calculator"), (0x0100_00D1, "XF86Display"), (0x0100_00D5, "XF86Explorer"), (0x0100_00F1, "XF86Tools"), (0x0102_0004, "XF86Sleep"),
];

/// On the keypad the arrows count, as if Num Lock were off: digit, key beside it, name.
const KEYPAD_KEYS: [(char, &str); 11] = [('0', "Insert"), ('1', "End"), ('2', "Down"), ('3', "Next"), ('4', "Left"), ('5', "Begin"), ('6', "Right"), ('7', "Home"), ('8', "Up"), ('9', "Prior"), ('.', "Delete")];
const KEYPAD_SIGNS: [(char, &str); 5] = [('+', "Add"), ('-', "Subtract"), ('*', "Multiply"), ('/', "Divide"), ('=', "Equal")];

/// From the sign alone, for a keyboard as in the USA.
fn by_sign(p: &Pressed) -> Option<String> {
    if let Some(i) = p.key.checked_sub(0x0100_0030).filter(|i| *i < 35) {
        return Some(format!("F{}", i + 1));
    }
    let named = NAMED.iter().find(|(k, _)| *k == p.key).map(|(_, n)| *n);
    let sign = char::from_u32(p.key).filter(char::is_ascii);
    if p.mods & KEYPAD != 0 {
        let of = |all: &[(char, &str)]| sign.and_then(|c| all.iter().find(|(s, _)| *s == c).map(|(_, n)| format!("KP_{n}")));
        let beside = || named.and_then(|n| KEYPAD_KEYS.iter().find(|(_, k)| k.eq_ignore_ascii_case(n)).map(|(_, k)| format!("KP_{k}")));
        return of(&KEYPAD_KEYS).or_else(|| of(&KEYPAD_SIGNS)).or_else(beside).or_else(|| named.map(str::to_owned));
    }
    if let Some(n) = named {
        return Some(n.into());
    }
    let c = sign?;
    match c {
        ' ' => Some("Space".into()),
        'A'..='Z' | 'a'..='z' | '0'..='9' => Some(c.to_uppercase().collect()),
        _ => SIGNS.iter().find(|(plain, shifted, _)| c == *plain || c == *shifted).map(|(_, _, n)| (*n).to_owned()).or_else(|| DIGITS.find(c).map(|i| i.to_string())),
    }
}

/// The sign that a key writes, where its name is another: `numbersign` is #.
pub(super) fn sign_of(name: &str) -> Option<String> {
    let xkb = xkbcommon_option()?;
    let word = CString::new(name).ok()?;
    // SAFETY: both only read what they are given.
    let c = unsafe { char::from_u32((xkb.xkb_keysym_to_utf32)((xkb.xkb_keysym_from_name)(word.as_ptr(), xkb_keysym_flags::XKB_KEYSYM_NO_FLAGS)))? };
    let mut large = c.to_uppercase();
    let one = large.next().filter(|_| large.next().is_none()).unwrap_or(c);
    (!c.is_control() && !c.is_whitespace()).then(|| one.to_string())
}

/// What stands on a key of the keypad.
pub(super) fn keypad(name: &str) -> Option<String> {
    let k = name.strip_prefix("KP_")?;
    let sign = KEYPAD_KEYS.iter().chain(&KEYPAD_SIGNS).find(|(_, n)| n.eq_ignore_ascii_case(k)).map(|(c, _)| c.to_string());
    Some(format!("Num {}", sign.unwrap_or_else(|| if k == "Enter" { "⏎".into() } else { k.to_owned() })))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn us() -> Layout {
        Layout { layout: "us".into(), ..Layout::default() }
    }

    fn say(key: u32, scan: u32, mods: u32, l: &Layout) -> String {
        Pressed { key, scan, mods }.spelled(l).unwrap_or_default()
    }

    #[test]
    fn by_the_sign_when_that_is_all_there_is() {
        let of = |key: u32, mods| say(key, 0, mods, &us());
        let c = |c: char, mods| of(c as u32, mods);
        assert_eq!(c('Q', SUPER | SHIFT), "SUPER + SHIFT + Q");
        assert_eq!(c(',', SUPER), "SUPER + comma");
        assert_eq!(c('<', SUPER | SHIFT), "SUPER + SHIFT + comma");
        assert_eq!((c('!', SHIFT).as_str(), c(')', SHIFT).as_str(), c('_', SHIFT).as_str()), ("SHIFT + 1", "SHIFT + 0", "SHIFT + minus"));
        assert_eq!(of(0x0100_0012, CTRL | ALT), "CTRL + ALT + left");
        assert_eq!((of(0x0100_0034, 0).as_str(), of(0x0100_0052, 0).as_str()), ("F5", "F35"));
        assert_eq!((of(0x0100_0009, ALT).as_str(), of(0x0100_000A, ALT).as_str()), ("ALT + Print", "ALT + Print"), "with Alt that key says something else");
        assert_eq!((of(0x0100_0002, SHIFT).as_str(), of(0x20, SUPER).as_str()), ("SHIFT + Tab", "SUPER + Space"));
        assert_eq!((of(0x0100_0072, 0).as_str(), of(0x0100_00B2, 0).as_str(), of(0x0100_0113, 0).as_str()), ("XF86AudioRaiseVolume", "XF86MonBrightnessUp", "XF86AudioMicMute"));
        // The keypad, with Num Lock and without.
        assert_eq!((c('7', KEYPAD).as_str(), of(0x0100_0010, KEYPAD).as_str(), of(0x0100_0016, KEYPAD).as_str()), ("KP_Home", "KP_Home", "KP_Prior"));
        assert_eq!((c('+', KEYPAD).as_str(), of(0x0100_0005, KEYPAD | SUPER).as_str(), c('.', KEYPAD).as_str()), ("KP_Add", "SUPER + KP_Enter", "KP_Delete"));
        // Modifiers alone, and what has no name.
        for alone in [0x0100_0020, 0x0100_0021, 0x0100_0022, 0x0100_0023, 0x0100_0024, 0x0100_0053, 0x0100_1103, 0x01FF_FFFF, 0] {
            assert_eq!(of(alone, SUPER), "", "{alone:x}");
        }
    }

    #[test]
    fn by_the_place_on_any_layout() {
        if xkbcommon_option().is_none() {
            return;
        }
        let of = |l: &str, key: char, scan, mods| say(key as u32, scan, mods, &Layout { layout: l.into(), ..Layout::default() });
        assert_eq!(of("us", '!', 10, SUPER | SHIFT), "SUPER + SHIFT + 1");
        assert_eq!(of("us", 'Q', 24, SUPER), "SUPER + Q");
        // German: Shift and the key beside Return give an apostrophe, but it is the key of #.
        assert_eq!(of("de", '\'', 51, SHIFT), "SHIFT + numbersign");
        assert_eq!(of("de", 'Z', 29, SUPER), "SUPER + Z");
        // French: the digits are the ones that need Shift.
        assert_eq!((of("fr", '1', 10, SUPER | SHIFT).as_str(), of("fr", '&', 10, SUPER).as_str()), ("SUPER + SHIFT + ampersand", "SUPER + ampersand"));
        // Hyprland goes by the first layout, also while another one is in use.
        assert_eq!((of("us,de", 'Z', 29, SUPER).as_str(), of("us,ru", '\u{0419}', 24, SUPER).as_str()), ("SUPER + Y", "SUPER + Q"));
        assert_eq!(of("ru", '\u{0419}', 24, 0), "Cyrillic_shorti");
        assert_eq!([sign_of("numbersign"), sign_of("odiaeresis"), sign_of("ssharp"), sign_of("Return"), sign_of("nothing")], [Some("#".into()), Some("Ö".into()), Some("ß".into()), None, None]);
        // Someone else types: that place has another sign here.
        assert_eq!(of("us", 'Q', 11, SUPER), "SUPER + Q");
    }

    #[test]
    fn keys_that_write_nothing_have_the_same_name_either_way() {
        if xkbcommon_option().is_none() {
            return;
        }
        for (key, scan, mods) in [
            (0x0100_0000, 9, 0), (0x0100_0001, 23, 0), (0x0100_0002, 23, SHIFT), (0x0100_0003, 22, 0), (0x0100_0004, 36, 0), (0x0100_0005, 104, KEYPAD), (0x0100_0006, 118, 0), (0x0100_0007, 119, 0),
            (0x0100_0008, 127, 0), (0x0100_0009, 107, 0), (0x0100_000A, 107, ALT), (0x0100_0010, 110, 0), (0x0100_0011, 115, 0), (0x0100_0012, 113, 0), (0x0100_0013, 111, 0), (0x0100_0014, 114, 0), (0x0100_0015, 116, 0),
            (0x0100_0016, 112, 0), (0x0100_0017, 117, 0), (0x0100_0030, 67, 0), (0x0100_003B, 96, 0), (0x0100_0055, 135, 0), (0x20, 65, 0),
            (0x0100_0070, 122, 0), (0x0100_0071, 121, 0), (0x0100_0072, 123, 0), (0x0100_0113, 198, 0), (0x0100_0080, 172, 0), (0x0100_0082, 173, 0), (0x0100_0083, 171, 0), (0x0100_00B2, 233, 0), (0x0100_00B3, 232, 0), (0x0100_00CB, 148, 0),
            ('7' as u32, 79, KEYPAD), ('5' as u32, 84, KEYPAD), (0x0100_0011, 87, KEYPAD), ('+' as u32, 86, KEYPAD), ('/' as u32, 106, KEYPAD), ('.' as u32, 91, KEYPAD), ('0' as u32, 90, KEYPAD),
        ] {
            let p = Pressed { key, scan, mods };
            assert_eq!(by_place(&p, &us()), by_sign(&p), "{key:x} at {scan}");
        }
    }
}
