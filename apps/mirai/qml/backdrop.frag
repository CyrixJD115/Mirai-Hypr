#version 440
// The living backdrop, as in the old Den: a lattice of dots with a radar sweep,
// drifting light and specks, and the emblem in its orbit. One pass for all of
// it. It has no clock of its own: while `time` stands still, so does this.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float near;      // how much the pointer lights
    float fine;      // pixels of the screen for one of ours
    vec2 size;
    vec2 pointer;
    vec4 orbit;      // centre, radius of the core, strength
    vec4 light;      // line, glow, grid and rim of the hologram
    vec2 face;       // how much of a square the emblem fills
    float charge;    // of the ring, 0 to 1
    float energy;    // while something happens, 0 to 1
    float side;      // the list on the left is darker, under the emblem
    float across;    // pixels of the emblem's picture
    float amount;    // how much of the hologram there is: light and rings around the emblem
    float dots;      // the same for the lattice
    vec4 ink; vec4 bg; vec4 accent; vec4 second; vec4 line;
};
layout(binding = 1) uniform sampler2D emblem;

const float TAU = 6.2831853;
float hash(vec2 p) {
    vec2 q = fract(p * vec2(123.34, 456.21));
    q += dot(q, q + 45.32);
    return fract(q.x * q.y);
}
// A line of the given half width around zero, with soft edges.
float stroke(float d, float w) {
    float px = 0.75 / fine;
    return 1.0 - smoothstep(w - px, w + px, abs(d));
}
// 1 inside the lit part of n dashes around a circle.
float dashes(float a, float n, float lit, float r) {
    float f = abs(fract(a / TAU * n) - 0.5) / n * TAU * r, px = 0.75 / fine, w = lit * 0.5 / n * TAU * r;
    return 1.0 - smoothstep(w - px, w + px, f);
}
float turn(float a) { return a - TAU * floor(a / TAU); }
float specks(vec2 p, float cell, float r) {
    vec2 id = floor(p / cell);
    float h = hash(id), g = hash(id + 17.3);
    if (h > 0.42) return 0.0;
    vec2 c = 0.5 + 0.32 * vec2(sin(time * (0.3 + g * 0.4) + h * 40.0), cos(time * (0.24 + h * 0.5) + g * 40.0));
    float d = length(fract(p / cell) - c) * cell;
    return (1.0 - smoothstep(0.0, r, d)) * (0.5 + 0.5 * sin(time * (0.6 + g) + g * 30.0));
}
void main() {
    vec2 p = qt_TexCoord0 * size;
    float t = time;
    vec3 a1 = accent.rgb, a2 = second.rgb;
    vec3 c = mix(ink.rgb, bg.rgb, smoothstep(0.0, 1.0, qt_TexCoord0.y));

    // Slow clouds of light.
    vec2 one = p - size * vec2(0.24 + 0.10 * sin(t * 0.11), 0.92 + 0.06 * cos(t * 0.13));
    vec2 two = p - size * vec2(0.86 + 0.07 * cos(t * 0.09), 0.10 + 0.08 * sin(t * 0.12));
    float reach = 0.42 * size.x;
    c += a2 * 0.085 * exp(-dot(one, one) / (reach * reach) * 3.0);
    c += a1 * 0.070 * exp(-dot(two, two) / (reach * reach) * 3.4);

    vec2 q = p - orbit.xy;
    float d = length(q), a = atan(q.y, q.x), core = max(orbit.z, 1.0), k = orbit.w;

    // The lattice, lit by the sweep and by the pointer.
    vec2 to = p - pointer;
    float by = near * exp(-dot(to, to) / 16000.0);
    float spot = 1.0 - smoothstep(0.55, 1.25, length((fract(p / 26.0) - 0.5) * 26.0));
    if (spot * dots > 0.0) {
        vec2 id = floor(p / 26.0);
        float sweep = pow(1.0 - turn(t * 0.42 - a) / TAU, 7.0) * exp(-d / (core * 7.0)) * k;
        float twinkle = pow(max(0.0, sin(t * (0.4 + hash(id)) + hash(id + 3.0) * 60.0)), 24.0);
        c += spot * dots * (line.rgb * 0.42 + a1 * (0.85 * sweep + 0.75 * by + 0.5 * twinkle));
    }
    c += a1 * 0.035 * by;
    c += a1 * specks(p + vec2(t * 5.0, -t * 4.0), 170.0, 2.6) * 0.45 * dots;
    c += a2 * specks(p + vec2(-t * 3.0, -t * 2.5) + 400.0, 110.0, 1.8) * 0.35 * dots;

    c = mix(c, ink.rgb, 0.38 * (1.0 - step(side, p.x)));

    // The orbit.
    if (k > 0.002 && d < core * 3.0) {
        float breath = 0.5 + 0.5 * sin(t * 0.95);
        vec3 o = vec3(0.0);
        // Without the hologram only what says something stays, where it is large enough to.
        float rings = mix(smoothstep(24.0, 60.0, core), 1.0, amount);
        float halo = (d - core * 0.90) / (core * 0.17);
        o += a1 * exp(-halo * halo) * mix(0.3, 1.0, amount) * (0.16 + 0.07 * breath + 0.22 * energy);
        o += line.rgb * stroke(d - core, 0.6) * 0.55 * rings;
        // 32 segments that fill up, the last one little by little.
        float place = turn(a + TAU * 0.25) / TAU * 32.0, split = min(1.0, amount * 2.5);
        float seg = mix(1.0, dashes(a + TAU * 0.25, 32.0, 0.74, core * 1.13), split);
        float run = smoothstep(-0.7, 0.7, (charge - place / 32.0) * TAU * core * 1.13) * step(0.0005, charge);
        float on = mix(run, clamp(charge * 32.0 - floor(place), 0.0, 1.0), split);
        o += stroke(d - core * 1.13, core * 0.013) * seg * mix(line.rgb * 0.75, a1, on) * rings;
        float ring = (d - core * 1.13) / (core * 0.045);
        o += a1 * on * seg * 0.30 * exp(-ring * ring) * amount;
        // Ticks that turn with the seconds.
        float at = a - t * TAU / 60.0, lit = pow(max(0.0, cos(a)), 40.0);
        o += stroke(d - core * 1.62, core * 0.045) * dashes(at, 12.0, 0.012, core * 1.62) * mix(a2, a1, lit) * 0.85 * amount;
        o += stroke(d - core * 1.62, core * 0.018) * dashes(at, 60.0, 0.055, core * 1.62) * mix(line.rgb, a1, lit) * 0.8 * amount;
        // The outer rings pass behind text on their left: dimmer there.
        float calm = amount * mix(0.30, 1.0, smoothstep(-1.5, -0.2, q.x / core));
        float ao = a + t * 0.045;
        vec3 far = stroke(d - core * 2.05, 0.8) * dashes(ao, 48.0, 0.32, core * 2.05) * line.rgb * 0.7;
        far += stroke(d - core * 2.05, 1.3) * dashes(ao, 12.0, 0.055, core * 2.05) * a2 * 0.8;
        // Brackets.
        float bf = abs(fract(turn(a - t * 0.03) / TAU * 4.0) - 0.5);
        far += a2 * 0.55 * stroke(d - core * 2.32, 0.7) * (1.0 - smoothstep(0.225, 0.228, bf));
        far += a2 * 0.55 * stroke(d - core * 2.32, core * 0.035) * stroke((bf - 0.225) * TAU / 4.0 * core * 2.32, 0.8);
        o += far * calm;
        // Two sparks on their way, with tails.
        for (int i = 0; i < 2; i++) {
            float r = core * (i == 1 ? 2.32 : 1.36), v = i == 1 ? -0.23 : 0.55, w = t * v + float(i) * 2.0;
            o += a1 * stroke(d - r, 1.1) * exp(-turn((w - a) * sign(v)) * 2.6) * 0.9 * calm;
            vec2 n = p - orbit.xy - r * vec2(cos(w), sin(w));
            float far_ = dot(n, n) / clamp(core * core / 4900.0, 0.12, 1.0);
            o += a1 * (exp(-far_ / 14.0) + 0.35 * exp(-far_ / 160.0)) * amount;
        }
        c += o * k;

        // The emblem floats, and leans to the pointer.
        vec2 lean = clamp((pointer - orbit.xy) / size, vec2(-1.0), vec2(1.0)) * near;
        float wide = core * 1.36 * (1.0 + 0.012 * breath + 0.05 * energy);
        vec2 f = (q - lean * core * 0.07 - vec2(0.0, sin(t * 0.8) * core * 0.02)) / wide;
        float r = lean.x * 0.07 + sin(t * 0.5) * 0.012;
        f = vec2(f.x * cos(r) + f.y * sin(r), f.y * cos(r) - f.x * sin(r)) / face + 0.5;
        if (all(greaterThanEqual(f, vec2(0.0))) && all(lessThanEqual(f, vec2(1.0)))) {
            float lod = max(0.0, log2(across / (wide * fine)));
            vec4 tex = textureLod(emblem, f, lod);
            vec3 pigment = tex.rgb / max(tex.a, 0.001);
            // As HoloIcon.qml lights it.
            if (amount > 0.0) {
                float rim = textureLod(emblem, f, lod + light.w).a, around = textureLod(emblem, f, lod + 3.0).a;
                vec3 shine = mix(a2, a1, 1.0 - f.y);
                pigment = mix(pigment, shine, 0.13 * amount) * (1.0 - 0.12 * (0.5 + 0.5 * cos(f.y * wide * 2.0944)) * light.z * amount);
                pigment += mix(shine, vec3(1.0), 0.42) * max(0.0, tex.a - rim) * light.x * amount;
                c += shine * around * (1.0 - tex.a) * k * 0.58 * light.y * amount;
            }
            c = mix(c, pigment, tex.a * k);
        }
    }
    c += (hash(p + fract(t)) - 0.5) / 160.0; // hides steps in the dark gradients
    color = vec4(c, 1.0) * qt_Opacity;
}
