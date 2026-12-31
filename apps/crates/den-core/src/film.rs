//! The films of window effects, as both Dens draw them: small painted windows
//! that open and close with the very shader the Hyprland plugin runs.
//!
//! `apps/mirai/build.rs` takes this file as it is, to make the shader for Qt,
//! so it uses nothing but Rust itself.

/// The plugin's source. Its shader is taken from there, so what is shown can
/// never drift away from what windows do.
const PLUGIN: &str = include_str!("../../../../plugins/vortex/vortex_gl.cpp");

/// How many effects there are, and the one that picks another.
pub const COUNT: i32 = 14;
pub const SURPRISE: i32 = 6;

/// Each effect by its number and what it does, in the order they are shown.
/// What they are called is in the settings' catalogue.
pub const EFFECTS: [(i32, &str); COUNT as usize] = [
    (7, "A line opens into a frame"), (8, "Points of light gather"), (9, "A bar reads it into being"), (10, "Opens from the centre"), (11, "Unfolds like an accordion"),
    (12, "Along glowing traces"), (13, "A quiet diagonal wipe"), (0, "Swirls into the core"), (1, "Eaten by a glowing edge"), (2, "Falls apart into grains"),
    (3, "A signal that breaks up"), (4, "Switched off like a tube"), (5, "Turns over, tile by tile"), (SURPRISE, "Another one each time"),
];

/// A painted window instead of a texture: a title, a list on the left, and
/// lines of text.
const WINDOW: &str = "
vec2 coord;
vec4 fragColor;
float bar(vec2 q, vec2 at, vec2 size) {
    vec2 d = step(at, q) * step(q, at + size);
    return d.x * d.y;
}
vec4 pick(vec2 px) {
    vec2  q = px - box.xy;
    vec2  e = abs(q - box.zw * 0.5) - box.zw * 0.5 + 14.0;
    float d = length(max(e, 0.0)) + min(max(e.x, e.y), 0.0) - 14.0;
    if (d > 0.0) return vec4(0.0);
    vec3  c = inside.rgb * (0.86 + 0.2 * q.y / box.w);
    c = mix(c, words.rgb, bar(q, vec2(20.0, 18.0), vec2(box.z * 0.3, 6.0)));
    c = mix(c, accent, bar(q, vec2(box.z - 32.0, 16.0), vec2(12.0, 10.0)) * 0.9);
    c = mix(c, words.rgb, bar(q, vec2(0.0, 42.0), vec2(box.z, 2.0)) * 0.35);
    c = mix(c, words.rgb, bar(q, vec2(box.z * 0.27, 42.0), vec2(2.0, box.w)) * 0.35);
    float row = floor((q.y - 60.0) / 22.0);
    float y = q.y - 60.0 - row * 22.0;
    if (row >= 0.0 && y < 8.0 && q.y < box.w - 18.0) {
        float far = fract(sin(row * 12.9 + 4.1) * 43758.5);
        c = mix(c, words.rgb, bar(vec2(q.x, y), vec2(20.0, 0.0), vec2(box.z * (0.09 + 0.09 * far), 8.0)) * 0.55);
        float hot = row == 1.0 ? 1.0 : 0.0;
        c = mix(c, mix(words.rgb, accent, hot), bar(vec2(q.x, y), vec2(box.z * 0.33, 0.0), vec2(box.z * (0.25 + 0.34 * fract(far * 7.3)), 8.0)) * 0.8);
    }
    c = mix(c, accent, step(-3.0, d));
    return vec4(c, 1.0);
}
";
/// Several looks at each pixel, because the window is shown smaller.
const TAIL: &str = "
void main() {
    int  n = max(looks, 1);
    vec4 sum = vec4(0.0);
    for (int i = 0; i < n * n; ++i) {
        coord = spot((vec2(float(i % n), float(i / n)) + 0.5) / float(n) - 0.5);
        // Decode uses a signed distance to draw a one-pixel border. Its
        // canvas in the plugin ends at the window. Keep our padding clear.
        if (style == 9 && (any(lessThan(coord, box.xy)) || any(greaterThan(coord, box.xy + box.zw)))) continue;
        shade();
        sum += fragColor;
    }
    result = sum / float(n * n) * seen;
}
";

/// The plugin's shader for another renderer. `head` has what differs there:
/// `box`, `inside`, `words`, `accent`, `p`, `twist`, `seed`, `glow`, `style`,
/// `fringe`, `looks`, `seen` and `dstPos`, `result`, and `vec2 spot(vec2 part)`, which says
/// where in the picture, in the window's own pixels, a part of this pixel is.
pub fn shader(head: &str) -> String {
    let between = |text: &'static str, from: &str, to: &str| text.split_once(from).and_then(|(_, r)| r.split_once(to)).map(|(t, _)| t);
    let body = between(PLUGIN, "const char* FRAG = R\"(", ")\";").and_then(|f| f.split_once("vec2 rot(")).expect("the plugin's shader begins as it did").1;
    format!("{head}{WINDOW}vec2 rot({}{TAIL}", body.replace("void main()", "void shade()").replace("gl_FragCoord.xy", "coord"))
}

/// For Qt Quick. The names in the block are those of the properties of the
/// `ShaderEffect` in `apps/mirai/qml/Effect.qml`.
pub fn for_qt() -> String {
    shader(
        "#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 result;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float p;
    float twist;
    float seed;
    float glow;
    float effect;
    float detail;
    float several;
    vec2 size;  // of the picture, in the window's own pixels
    vec2 pixel; // so large is one of the screen's there
    vec4 box;
    vec4 tone;
    vec4 inside;
    vec4 words;
};
#define accent tone.rgb
#define style int(effect + 0.5)
#define fringe (detail > 0.5)
#define looks int(several + 0.5)
#define seen qt_Opacity
#define dstPos vec2(0.0)
vec2 spot(vec2 part) { return qt_TexCoord0 * size + part * pixel; }
",
    )
}

/// How much larger the window is than its picture, and the room around it for
/// sparks and light, as a part of the picture.
pub const ZOOM: f32 = 2.6;
pub const ZOOM_LARGE: f32 = 2.2;
pub const ROOM: f32 = 0.09;

/// Times as they are set for the plugin.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Timing {
    pub open_ms: f32,
    pub close_ms: f32,
}

const BEFORE: f32 = 0.35;
const STAYS: f32 = 1.1;

impl Timing {
    /// How long the film is, and when the window begins to close.
    pub fn whole(self) -> f32 {
        self.closes() + self.close_ms.max(1.0) * 0.001
    }

    pub fn closes(self) -> f32 {
        BEFORE + self.open_ms.max(1.0) * 0.001 + STAYS
    }

    /// A picture that says most, for whoever wants no motion.
    pub fn still(self) -> f32 {
        BEFORE + self.open_ms * 0.00055
    }

    /// From when on it is what: for each part of the film its beginning and a word.
    pub fn phases(self) -> [(f32, &'static str); 4] {
        [(0.0, "Ready"), (BEFORE, "Opening"), (BEFORE + self.open_ms.max(1.0) * 0.001, "Open"), (self.closes(), "Closing")]
    }

    pub fn phase(self, time: f32) -> &'static str {
        let t = time.rem_euclid(self.whole());
        self.phases().iter().rev().find(|(from, _)| *from <= t).map_or("Ready", |p| p.1)
    }
}

/// Where the film is after `time` seconds: how much of the window is gone,
/// whether it is closing, and how often it has played.
pub fn at(style: i32, time: f32, t: Timing) -> (f32, bool, u32) {
    let (open, close, whole) = (t.open_ms.max(1.0) / 1000.0, t.close_ms.max(1.0) / 1000.0, t.whole());
    let (round, now) = ((time / whole) as u32, time.rem_euclid(whole) - BEFORE);
    // As in the plugin's main.cpp: openingProgress and CVortexFadeout::render.
    if now < 0.0 {
        (1.0, false, round)
    } else if now < open + STAYS {
        let left = 1.0 - (now / open).min(1.0);
        (
            if style > SURPRISE {
                left
            } else if style > 0 {
                left * left
            } else {
                left.powi(3)
            },
            false,
            round,
        )
    } else {
        let gone = ((now - open - STAYS) / close).min(1.0);
        (if style > SURPRISE { gone } else { gone * gone * (3.0 - 2.0 * gone) }, true, round)
    }
}

/// Another effect each time, but the same for the same number.
pub fn surprise(turn: u32) -> i32 {
    let i = (turn.wrapping_mul(2_654_435_761) >> 16) as i32 % (COUNT - 1);
    if i < SURPRISE { i } else { i + 1 }
}

/// What to draw at one moment.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Take {
    /// How much of the window is gone.
    pub p: f32,
    pub style: i32,
    pub seed: f32,
}

/// The film of a window that opens in one way and closes in another.
pub fn take(open: i32, close: i32, time: f32, t: Timing) -> Take {
    let (_, closing, round) = at(open, time, t);
    let turn = round * 2 + u32::from(closing);
    let style = match if closing { close } else { open } {
        SURPRISE => surprise(turn),
        s => s,
    };
    // The two may count differently; the one that is seen has the last word.
    Take { p: at(style, time, t).0, style, seed: (turn as f32 * 0.379).fract() }
}

/// The film of an effect in equal steps, to be played without asking again:
/// how much of the window is gone, from its beginning to its end.
pub fn reel(style: i32, t: Timing, steps: usize) -> Vec<f32> {
    let last = t.whole() - 0.0005;
    (0..=steps).map(|i| at(style, (i as f32 / steps as f32 * t.whole()).min(last), t).0).map(|p| (p * 1000.0).round() / 1000.0).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn it_moves_like_the_plugin() {
        let main = include_str!("../../../../plugins/vortex/main.cpp");
        for same in [
            "return style > 6 ? remaining : style ? remaining * remaining : remaining * remaining * remaining;",
            "d.progress = m_reveal.style > 6 ? T : T * T * (3.F - 2.F * T);",
            "return R < 6 ? R : R + 1;",
        ] {
            assert!(main.contains(same), "main.cpp moves differently now; follow it here: {same}");
        }
        let t = Timing { open_ms: 640.0, close_ms: 420.0 };
        let whole = BEFORE + 0.64 + STAYS + 0.42;
        assert_eq!(t.whole(), whole);
        for style in [0, 3, 7] {
            assert_eq!(at(style, 0.1, t), (1.0, false, 0), "nothing yet");
            assert_eq!(at(style, BEFORE + 0.7, t), (0.0, false, 0), "all there");
            assert!(at(style, whole - 0.001, t).0 > 0.98 && at(style, whole - 0.001, t).1, "gone again");
            assert_eq!(at(style, whole * 3.0 + 0.1, t).2, 3);
            let reel = reel(style, t, 200);
            assert_eq!((reel.len(), reel[0], reel[120], reel[200] > 0.99), (201, 1.0, 0.0, true));
        }
        assert!((at(7, BEFORE + 0.32, t).0 - 0.5).abs() < 0.01 && (at(1, BEFORE + 0.32, t).0 - 0.25).abs() < 0.01);
    }

    #[test]
    fn a_pair_opens_one_way_and_closes_another() {
        let t = Timing { open_ms: 640.0, close_ms: 420.0 };
        assert_eq!(take(8, 0, t.still(), t).style, 8);
        let shut = take(8, 0, t.closes() + 0.21, t);
        assert_eq!((shut.style, shut.p), (0, at(0, t.closes() + 0.21, t).0));
        assert_ne!(take(SURPRISE, SURPRISE, 0.5, t).style, SURPRISE);
        assert_ne!(take(1, 1, 0.5, t).seed, take(1, 1, 0.5 + t.whole(), t).seed, "burns elsewhere the next time");
    }

    #[test]
    fn a_surprise_is_any_but_itself() {
        let all: std::collections::BTreeSet<i32> = (0..400).map(surprise).collect();
        assert_eq!(all.len() as i32, COUNT - 1);
        assert!(!all.contains(&SURPRISE) && all.iter().all(|s| (0..COUNT).contains(s)));
        let shown: std::collections::BTreeSet<i32> = EFFECTS.iter().map(|e| e.0).collect();
        assert!(shown.iter().copied().eq(0..COUNT), "every effect has its film");
    }

    #[test]
    fn phase_follows_both_configured_durations() {
        let t = Timing { open_ms: 1200.0, close_ms: 250.0 };
        assert_eq!(t.phase(t.still()), "Opening");
        assert_eq!(t.phase(BEFORE + 1.21), "Open");
        assert_eq!(t.phase(BEFORE + 1.2 + STAYS + 0.24), "Closing");
        assert_eq!(t.phase(BEFORE + 1.2 + STAYS + 0.26), "Ready");
    }

    /// Every function of the plugin's shader is in the one for Qt, word for word.
    #[test]
    fn nothing_of_the_plugin_is_left_out() {
        let ours = for_qt();
        let theirs = PLUGIN.split_once("const char* FRAG = R\"(").unwrap().1.split_once(")\";").unwrap().0;
        let names = theirs.lines().filter(|l| l.starts_with(['v', 'f']) && l.ends_with('{')).filter(|l| !l.contains(" pick(") && !l.contains(" main("));
        let mut n = 0;
        for line in names {
            let whole = theirs.split_once(line).unwrap().1.split_once("\n}").unwrap().0;
            assert!(ours.contains(line) && ours.contains(whole), "{line}");
            n += 1;
        }
        assert!(n >= 20, "{n} functions");
        let main = theirs.split_once("void main() {").unwrap().1.replace("gl_FragCoord.xy", "coord");
        assert!(ours.contains(main.trim_end()), "and what chooses among them");
    }
}
