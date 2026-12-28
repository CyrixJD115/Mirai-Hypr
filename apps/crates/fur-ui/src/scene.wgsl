// The living backdrop: dot lattice with a radar sweep, drifting light and
// specks, and the login screen's orbit with the emblem in it. A theme change
// spreads out from where it was clicked.
struct Look { ink: vec4f, bg: vec4f, accent: vec4f, second: vec4f, line: vec4f }
struct Scene {
    view: vec4f,     // width, height, pixels per unit, seconds
    orbit: vec4f,    // centre x, y, radius of the core, strength
    pointer: vec4f,  // x, y, charge of the ring 0..1, energy 0..1
    wipe: vec4f,     // x, y, radius, brightness of its edge
    was: Look,
    now: Look,
    branding: vec4f, // x selects the Furarchy fox
}
@group(0) @binding(0) var<uniform> s: Scene;
@group(0) @binding(1) var fox: texture_2d<f32>;
@group(0) @binding(2) var smooth_: sampler;
@group(0) @binding(3) var mirai: texture_2d<f32>;

struct Out { @builtin(position) at: vec4f, @location(0) uv: vec2f }
@vertex fn vs(@builtin(vertex_index) i: u32) -> Out {
    let p = vec2f(f32((i << 1u) & 2u), f32(i & 2u));
    return Out(vec4f(p * vec2f(2.0, -2.0) + vec2f(-1.0, 1.0), 0.0, 1.0), p);
}

const TAU = 6.2831853;
fn hash(p: vec2f) -> f32 {
    var q = fract(p * vec2f(123.34, 456.21));
    q += dot(q, q + 45.32);
    return fract(q.x * q.y);
}
fn hash2(p: vec2f) -> vec2f { return vec2f(hash(p), hash(p + 17.3)); }

// A line of the given half width around zero, with soft edges.
fn stroke(d: f32, half: f32) -> f32 {
    let px = 0.75 / s.view.z;
    return 1.0 - smoothstep(half - px, half + px, abs(d));
}
// 1 inside the lit part of n dashes around a circle.
fn dashes(a: f32, n: f32, lit: f32, r: f32) -> f32 {
    let f = abs(fract(a / TAU * n) - 0.5) / n * TAU * r;
    let px = 0.75 / s.view.z;
    let half = lit * 0.5 / n * TAU * r;
    return 1.0 - smoothstep(half - px, half + px, f);
}
fn turn(a: f32) -> f32 { return a - TAU * floor(a / TAU); }

fn specks(p: vec2f, cell: f32, r: f32, t: f32) -> f32 {
    let id = floor(p / cell);
    let h = hash2(id);
    if h.x > 0.42 { return 0.0; }
    let c = 0.5 + 0.32 * vec2f(sin(t * (0.3 + h.y * 0.4) + h.x * 40.0), cos(t * (0.24 + h.x * 0.5) + h.y * 40.0));
    let d = length(fract(p / cell) - c) * cell;
    return smoothstep(r, 0.0, d) * (0.5 + 0.5 * sin(t * (0.6 + h.y) + h.y * 30.0));
}

fn to_hsv(c: vec3f) -> vec3f {
    let hi = max(c.r, max(c.g, c.b));
    let d = hi - min(c.r, min(c.g, c.b));
    var h = 0.0;
    if d > 0.0001 {
        if hi == c.r { h = (c.g - c.b) / d; } else if hi == c.g { h = 2.0 + (c.b - c.r) / d; } else { h = 4.0 + (c.r - c.g) / d; }
    }
    return vec3f(fract(h / 6.0 + 1.0), select(0.0, d / hi, hi > 0.0), hi);
}
fn to_rgb(c: vec3f) -> vec3f {
    let k = abs(fract(c.x + vec3f(0.0, 2.0, 1.0) / 3.0) * 6.0 - 3.0);
    return c.z * mix(vec3f(1.0), clamp(k - 1.0, vec3f(0.0), vec3f(1.0)), c.y);
}
// The fox wears the theme: its cyan becomes the accent, its blues the second.
fn dye(c: vec3f, look: Look) -> vec3f {
    let h = to_hsv(c);
    let cyan = 1.0 - smoothstep(0.525, 0.545, h.x);
    let to = to_hsv(mix(look.second.rgb, look.accent.rgb, cyan));
    return to_rgb(vec3f(to.x, h.y * mix(0.75, 1.0, to.y), h.z));
}

@fragment fn fs(in: Out) -> @location(0) vec4f {
    let p = in.uv * s.view.xy;
    let t = s.view.w;
    let from_wipe = distance(p, s.wipe.xy) - s.wipe.z;
    var look = s.was;
    if from_wipe < 0.0 { look = s.now; }
    let accent = look.accent.rgb;
    let second = look.second.rgb;

    var c = mix(look.ink.rgb, look.bg.rgb, smoothstep(0.0, 1.0, in.uv.y));
    // Slow clouds of light.
    let b1 = s.view.xy * vec2f(0.24 + 0.10 * sin(t * 0.11), 0.92 + 0.06 * cos(t * 0.13));
    let b2 = s.view.xy * vec2f(0.86 + 0.07 * cos(t * 0.09), 0.10 + 0.08 * sin(t * 0.12));
    let reach = 0.42 * s.view.x;
    c += second * 0.085 * exp(-dot(p - b1, p - b1) / (reach * reach) * 3.0);
    c += accent * 0.070 * exp(-dot(p - b2, p - b2) / (reach * reach) * 3.4);

    let q = p - s.orbit.xy;
    let d = length(q);
    let a = atan2(q.y, q.x);
    let core = max(s.orbit.z, 1.0);

    // Dot lattice, lit by the sweep and by the pointer.
    let cell = 26.0;
    let id = floor(p / cell);
    let dot_ = 1.0 - smoothstep(0.55, 1.25, length((fract(p / cell) - 0.5) * cell));
    let sweep = pow(1.0 - turn(t * 0.42 - a) / TAU, 7.0) * exp(-d / (core * 7.0)) * s.orbit.w;
    let near = exp(-dot(p - s.pointer.xy, p - s.pointer.xy) / 16000.0);
    let twinkle = pow(max(0.0, sin(t * (0.4 + hash(id)) + hash(id + 3.0) * 60.0)), 24.0);
    c += dot_ * (look.line.rgb * 0.42 + accent * (0.85 * sweep + 0.75 * near + 0.5 * twinkle));
    c += accent * 0.035 * near;

    c += accent * specks(p + vec2f(t * 5.0, -t * 4.0), 170.0, 2.6, t) * 0.45;
    c += second * specks(p + vec2f(-t * 3.0, -t * 2.5) + 400.0, 110.0, 1.8, t) * 0.35;

    // The orbit.
    if s.orbit.w > 0.002 && d < core * 3.0 {
        let k = s.orbit.w;
        let breath = 0.5 + 0.5 * sin(t * 0.95);
        let busy = s.pointer.w;
        var o = vec3f(0.0);
        let halo = (d - core * 0.90) / (core * 0.17);
        o += accent * exp(-halo * halo) * (0.16 + 0.07 * breath + 0.22 * busy);
        o += look.line.rgb * stroke(d - core, 0.6) * 0.55;
        // Charge ring: 32 segments that fill up.
        let seg = dashes(a + TAU * 0.25, 32.0, 0.74, core * 1.13);
        let on = step(floor(turn(a + TAU * 0.25) / TAU * 32.0) + 0.5, s.pointer.z * 32.0);
        let band = stroke(d - core * 1.13, core * 0.013);
        o += band * seg * mix(look.line.rgb * 0.75, accent, on);
        o += accent * on * seg * 0.30 * exp(-pow((d - core * 1.13) / (core * 0.045), 2.0));
        // Tick ring turns with the seconds.
        let at = a - t * TAU / 60.0;
        let big = dashes(at, 12.0, 0.012, 1.0 * core * 1.62);
        let small = dashes(at, 60.0, 0.055, core * 1.62);
        let lit = pow(max(0.0, cos(a)), 40.0);
        o += stroke(d - core * 1.62, core * 0.045) * big * mix(second, accent, lit) * 0.85;
        o += stroke(d - core * 1.62, core * 0.018) * small * mix(look.line.rgb, accent, lit) * 0.8;
        // The outer rings pass behind text on their left: dimmer there.
        let calm = mix(0.30, 1.0, smoothstep(-1.5, -0.2, q.x / core));
        var far = vec3f(0.0);
        // Outer dashes run the other way.
        let ao = a + t * 0.045;
        far += stroke(d - core * 2.05, 0.8) * dashes(ao, 48.0, 0.32, core * 2.05) * look.line.rgb * 0.7;
        far += stroke(d - core * 2.05, 1.3) * dashes(ao, 12.0, 0.055, core * 2.05) * second * 0.8;
        // Brackets.
        let br = turn(a - t * 0.03) / TAU * 4.0;
        let bf = abs(fract(br) - 0.5);
        far += second * 0.55 * stroke(d - core * 2.32, 0.7) * (1.0 - smoothstep(0.225, 0.228, bf));
        far += second * 0.55 * stroke(d - core * 2.32, core * 0.035) * stroke((bf - 0.225) * TAU / 4.0 * core * 2.32, 0.8);
        o += far * calm;
        // Two sparks on their way, with tails.
        for (var i = 0; i < 2; i++) {
            let r = core * select(1.36, 2.32, i == 1);
            let v = select(0.55, -0.23, i == 1);
            let behind = turn((t * v + f32(i) * 2.0 - a) * sign(v));
            o += accent * stroke(d - r, 1.1) * exp(-behind * 2.6) * 0.9 * calm;
            let n = s.orbit.xy + r * vec2f(cos(t * v + f32(i) * 2.0), sin(t * v + f32(i) * 2.0));
            o += accent * exp(-dot(p - n, p - n) / 14.0) + accent * 0.35 * exp(-dot(p - n, p - n) / 160.0);
        }
        c += o * k;

        // The emblem floats, and leans to the pointer.
        let lean = clamp((s.pointer.xy - s.orbit.xy) / s.view.xy, vec2f(-1.0), vec2f(1.0));
        let size = core * 1.36 * (1.0 + 0.012 * breath + 0.05 * busy);
        var f = (q - lean * core * 0.07 - vec2f(0.0, sin(t * 0.8) * core * 0.02)) / size;
        let r = lean.x * 0.07 + sin(t * 0.5) * 0.012;
        f = vec2f(f.x * cos(r) + f.y * sin(r), f.y * cos(r) - f.x * sin(r)) + 0.5;
        var tex: vec4f;
        if (s.branding.x > 0.5) {
            tex = textureSampleLevel(fox, smooth_, f, max(0.0, log2(f32(textureDimensions(fox).x) / (size * s.view.z))));
            tex = vec4f(dye(tex.rgb / max(tex.a, 0.001), look) * tex.a, tex.a);
        } else {
            tex = textureSampleLevel(mirai, smooth_, f, max(0.0, log2(f32(textureDimensions(mirai).x) / (size * s.view.z))));
        }
        let inside = step(0.0, f.x) * step(f.x, 1.0) * step(0.0, f.y) * step(f.y, 1.0);
        c = mix(c, tex.rgb / max(tex.a, 0.001), tex.a * inside * k);
    }

    // The edge of a theme change.
    c += s.now.accent.rgb * s.wipe.w * (exp(-abs(from_wipe) / 5.0) + 0.35 * exp(-abs(from_wipe) / 60.0));
    // A little noise hides steps in the dark gradients.
    c += (hash(p + fract(t)) - 0.5) / 160.0;
    return vec4f(c, 1.0);
}
