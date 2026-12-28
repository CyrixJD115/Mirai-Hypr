#include "vortex_gl.hpp"
#include <EGL/egl.h>
#include <GLES2/gl2ext.h>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

namespace {
    const char* VERT = R"(#version 300 es
void main() {
    vec2 p = vec2(float((gl_VertexID & 1) << 2) - 1.0, float((gl_VertexID & 2) << 1) - 1.0);
    gl_Position = vec4(p, 0.0, 1.0);
})";

    const char* FRAG = R"(#version 300 es
precision highp float;
uniform sampler2D tex;
uniform vec2 dstPos;
uniform vec4 src;     // source texture rect: x, y, w, h
uniform vec4 box;     // window rect
uniform float p, twist, glow;
uniform vec3 accent;
uniform bool fringe;
uniform int style;
uniform float seed;
layout(location = 0) out vec4 fragColor;

vec4 pick(vec2 px) {
    vec2 uv = (px - src.xy) / src.zw;
    vec2 in01 = step(vec2(0.0), uv) * step(uv, vec2(1.0));
    return texture(tex, uv) * in01.x * in01.y;
}
vec2 rot(vec2 v, float a) {
    float s = sin(a), c = cos(a);
    return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}
float hash(vec2 v) {
    v = fract(v * vec2(123.34, 456.21) + seed);
    v += dot(v, v + 45.32);
    return fract(v.x * v.y);
}
float noise(vec2 v) {
    vec2 i = floor(v), f = fract(v);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// Eaten by a glowing edge, from below.
vec4 burn(vec2 at, vec2 uv) {
    float n = noise(at / 90.0) * 0.6 + noise(at / 28.0) * 0.28 + noise(at / 9.0) * 0.12;
    float left = n * 0.75 + (1.0 - uv.y) * 0.45 - p * 1.35 + 0.08; // above 0 is still there
    vec4  c = pick(at) * step(0.0, left);
    float edge = exp(-max(left, 0.0) * 26.0) * step(0.0, left) * smoothstep(0.0, 0.08, p);
    c.rgb = mix(c.rgb, mix(accent, vec3(1.0), edge * edge * 0.7) * c.a, clamp(edge * glow, 0.0, 1.0));
    return c;
}
// Falls apart into grains that drift up.
vec4 dust(vec2 at, vec2 uv) {
    const float G = 5.0;
    float wave = p * 1.6 - uv.x * 0.6;
    float t = clamp(wave - hash(floor(at / G)) * 0.25, 0.0, 1.0);
    vec2  from = at + vec2(-(noise(at / 60.0) - 0.2) * 160.0, 130.0 + 60.0 * noise(at / 25.0)) * t * t;
    vec2  cell = floor(from / G);
    float k = clamp(wave - hash(cell) * 0.5, 0.0, 1.0);
    vec4  c = k <= 0.0 ? pick(from) : pick((cell + 0.5) * G);
    float grain = step(length(fract(from / G) - 0.5), mix(0.75, 0.0, k));
    c *= k <= 0.0 ? 1.0 : grain;
    c.rgb = mix(c.rgb, accent * c.a, clamp(sin(k * 3.14) * glow * 0.8, 0.0, 1.0));
    return c;
}
// A signal that breaks up.
vec4 glitch(vec2 at, vec2 uv) {
    float beat = floor(p * 14.0);
    float bar = floor(uv.y * 24.0);
    float off = (hash(vec2(bar, beat)) - 0.5) * step(0.45, hash(vec2(beat, bar * 1.7))) * p * 0.5 * box.z;
    float split = (0.004 + 0.03 * p) * box.z * p;
    vec2  s = at + vec2(off, 0.0);
    vec4  g = pick(s);
    vec4  c = fringe ? vec4(pick(s + vec2(split, 0.0)).r, g.g, pick(s - vec2(split, 0.0)).b, g.a) : g;
    c.rgb = min(c.rgb, vec3(c.a));
    c.rgb *= 1.0 - 0.35 * p * step(0.5, fract(at.y / 4.0));
    float hit = step(1.0 - p * 0.25, hash(vec2(floor(uv.x * 14.0), bar + beat * 3.1)));
    c.rgb = mix(c.rgb, accent * c.a, hit * clamp(glow, 0.0, 1.0) * 0.8);
    return c * step(p * p, 0.985 - 0.9 * p * p * hash(vec2(bar, floor(uv.x * 8.0) + beat)));
}
// Switched off like an old television.
vec4 tv(vec2 d) {
    float y = max(1.0 - smoothstep(0.0, 0.6, p), 0.006);
    float x = max(1.0 - smoothstep(0.55, 1.0, p), 0.002);
    vec2  q = d / vec2(x, y);
    vec4  c = pick(box.xy + box.zw * 0.5 + q);
    float hot = smoothstep(0.15, 0.65, p) * clamp(glow, 0.0, 1.0);
    c.rgb = mix(c.rgb, mix(accent, vec3(1.0), 0.75) * c.a, hot);
    float halo = exp(-abs(d.y) / 7.0) * step(abs(d.x), box.z * 0.5 * x) * hot * (1.0 - smoothstep(0.92, 1.0, p));
    return c + vec4(accent, 1.0) * halo * (1.0 - c.a);
}
// Turns over and away, tile by tile.
vec4 tiles(vec2 at, vec2 uv) {
    float size = max(48.0, box.z / 14.0);
    vec2  cell = floor((at - box.xy) / size);
    vec2  mid = box.xy + (cell + 0.5) * size;
    vec2  far = (mid - box.xy) / box.zw;
    float t = clamp(p * 2.0 - (far.x + 1.0 - far.y) * 0.4 - hash(cell) * 0.2, 0.0, 1.0);
    float turn = cos(t * 1.5708);
    vec2  q = (at - mid) / vec2(max(turn, 0.001), mix(1.0, 0.8, t));
    vec4  c = pick(mid + q) * step(max(abs(q.x), abs(q.y)), size * 0.5) * step(t, 0.999);
    c.rgb = mix(c.rgb, accent * c.a, clamp(sin(t * 3.14) * glow * 0.55, 0.0, 1.0));
    return c;
}
float luma(vec4 c) { return dot(c.rgb, vec3(0.3, 0.6, 0.1)); }
vec4 over(vec4 c, vec3 light, float a) { // light on top, premultiplied
    a = clamp(a, 0.0, 1.0);
    return vec4(mix(c.rgb, light, a), mix(c.a, 1.0, a));
}
float box_(vec2 q, vec2 h, float cut) {
    vec2 e = abs(q) - h;
    float d = max(e.x, e.y);
    return max(d, (abs(q.x + q.y) - (h.x + h.y - cut)) * 0.7071);
}
// Strips that slip aside for a moment, with split colours.
vec4 slip(vec2 at, vec2 uv, float o, float when, float span) {
    if (!fringe || abs(o - when) >= span) return pick(at);
    float near = 1.0 - smoothstep(0.0, span, abs(o - when));
    float bar = floor(uv.y * 38.0), beat = floor(o * 60.0);
    float off = (hash(vec2(bar, beat)) - 0.5) * step(0.72, hash(vec2(beat, bar * 1.7))) * near * 70.0;
    if (abs(off) < 0.5) return pick(at);
    vec4 g = pick(at + vec2(off, 0.0));
    vec4 c = vec4(pick(at + vec2(off + 5.0, 0.0)).r, g.g, pick(at + vec2(off - 5.0, 0.0)).b, g.a);
    c.rgb = min(c.rgb, vec3(c.a));
    return c;
}
// Two sparks draw a line, the line thickens, splits and slides apart into a
// frame, and the window turns up inside.
vec4 hologram(vec2 at, vec2 uv) {
    float o = 1.0 - p;
    vec2  h = box.zw * 0.5 - 1.0, q = at - box.xy - box.zw * 0.5;
    float line = smoothstep(0.0, 0.2, o);
    float wide = clamp((o - 0.26) / 0.5, 0.0, 1.0);
    wide = 1.0 - pow(1.0 - wide, 3.0);
    vec2  now = vec2(mix(1.0 + 3.0 * smoothstep(0.17, 0.27, o), h.x, wide), h.y * line);
    float cut = 26.0 * wide * (1.0 - smoothstep(0.86, 1.0, o));
    float d = box_(q, now, cut);
    if (d > (o < 0.32 ? 56.0 : 1.0)) return vec4(0.0);
    float inside = step(d, 0.0);
    // The window: first only its light, then itself.
    float real = smoothstep(0.5, 0.9, o);
    vec4  c = o > 0.26 ? slip(at, uv, o, 0.62, 0.05) : vec4(0.0);
    float rows = 0.72 + 0.28 * step(0.5, fract(at.y / 3.0));
    vec3  ghost = (accent * (luma(c) * 1.5 + 0.05) + vec3(0.012, 0.03, 0.045)) * rows;
    c = mix(vec4(ghost, 0.82) * smoothstep(0.26, 0.5, o), c, real) * inside;
    // A sweep of light goes down through it.
    float sweep = (uv.y - (o - 0.45) * 2.6) * box.w;
    c.rgb += accent * c.a * exp(-abs(sweep) / 26.0) * 0.5 * glow * (1.0 - real);
    float frame = 1.0 - smoothstep(0.84, 1.0, o);
    vec2  e = now - abs(q);
    float reach = min(70.0, min(now.x, now.y) * 0.5);
    float corner = step(e.x + e.y, reach);
    float notch = step(abs(q.y), min(46.0, now.y * 0.2)) * step(e.x, 9.0);
    float thin = 1.0 - smoothstep(0.6, 1.8, abs(d + 1.2));
    float thick = (1.0 - smoothstep(2.0, 3.2, abs(d + 3.0))) * max(corner, notch) * step(0.02, wide);
    float halo = exp(min(d, 0.0) / 11.0) * inside * 0.4 * wide;
    vec3  white = mix(accent, vec3(1.0), 0.8);
    c = over(c, accent, (thin * 0.8 + halo * glow) * frame);
    c = over(c, mix(accent, white, 0.35), thick * frame);
    // While it is still a line, it is white-hot, with a spark at both ends.
    float hot = pow(1.0 - wide, 9.0) * (inside + exp(-max(d, 0.0) / 5.0) * 0.7) * step(0.001, o);
    c = over(c, white, hot);
    float tip = min(length(q - vec2(0.0, now.y)), length(q + vec2(0.0, now.y)));
    c = over(c, white, exp(-tip / 9.0) * (1.0 - smoothstep(0.2, 0.32, o)) * smoothstep(0.0, 0.03, o));
    return c;
}
// One point of light of the net, on its way to its place.
vec2 mote(vec2 cell, float size, float away) {
    vec2 r = vec2(hash(cell), hash(cell + 7.7)) - 0.5;
    return (cell + 0.5 + r * (0.6 + 0.35 * sin(away * 9.0 + r.yx * 20.0) * away)) * size;
}
float strand(vec2 a, vec2 b, vec2 q) {
    vec2  v = b - a, w = q - a;
    float t = clamp(dot(w, v) / dot(v, v), 0.0, 1.0);
    return length(w - v * t);
}
// Points of light fly in, tie themselves into a net and become the window.
vec4 particles(vec2 at, vec2 uv) {
    const float SIZE = 34.0;
    float o = 1.0 - p;
    float away = 1.0 - smoothstep(0.0, 0.62, o);
    vec2  mid = box.xy + box.zw * 0.5;
    // Coming from all sides, turning a little.
    vec2  q = mid + rot(at - mid, away * away * 0.9) / (1.0 + away * away * 1.7);
    vec2  home = floor(q / SIZE - 0.5);
    float tie = smoothstep(0.1, 0.4, o) * (1.0 - smoothstep(0.62, 0.88, o));
    float there = smoothstep(0.0, 0.2, o) * (1.0 - smoothstep(0.62, 0.9, o));
    float light = 0.0, net = 0.0;
    if (there > 0.0 && fringe) {
        vec2 m[4];
        for (int i = 0; i < 4; ++i) {
            vec2  cell = home + vec2(i & 1, i >> 1);
            m[i] = mote(cell, SIZE, away);
            float r = length(q - m[i]), big = 0.6 + 1.3 * hash(cell + 3.1);
            light += exp(-r * r / (big * big * 2.2)) + 0.12 * exp(-r / 5.0);
        }
        float near = min(min(strand(m[0], m[1], q), strand(m[0], m[2], q)), min(strand(m[1], m[3], q), strand(m[2], m[3], q)));
        if (hash(home + 5.5) > 0.5) near = min(near, strand(m[0], m[3], q));
        net = 1.0 - smoothstep(0.3, 1.2, near);
    } else if (there > 0.0) {
        // Keep the nearest point of light, omit the connecting strands.
        vec2 v = q - mote(floor(q / SIZE), SIZE, away);
        light = exp(-dot(v, v) / 5.0);
    }
    // Grain by grain it becomes solid, from the middle to the rim.
    const float G = 6.0;
    vec2  grain = floor(at / G);
    float from = hash(grain) * 0.35 + length((uv - 0.5) * vec2(1.0, 0.8)) * 0.35;
    float k = clamp((o - 0.38 - from * 0.55) / 0.2, 0.0, 1.0);
    vec4  c = k >= 1.0 ? pick(at) : pick((grain + 0.5) * G);
    c *= step(max(abs(fract(at.x / G) - 0.5), abs(fract(at.y / G) - 0.5)), 0.12 + 0.4 * k) * step(0.001, k);
    vec3  white = mix(accent, vec3(1.0), 0.7);
    c.rgb = mix(c.rgb, mix(accent, white, 1.0 - k) * c.a, clamp((1.0 - k) * glow, 0.0, 1.0));
    c = over(c, accent, net * tie * 0.45 * (1.0 - k));
    return over(c, mix(accent, white, clamp(light - 0.4, 0.0, 1.0)), light * there * (1.0 - k * 0.8));
}
// A bar of light runs down. Behind it signs turn into the window.
vec4 decode(vec2 at, vec2 uv) {
    float o = 1.0 - p;
    float bar = o * 1.5 - 0.02;
    float behind = bar - uv.y;               // how far the bar is past this
    vec2  edge = min(at - box.xy, box.xy + box.zw - at);
    float rim = min(edge.x, edge.y);
    float start = smoothstep(0.0, 0.08, o);
    vec3  white = mix(accent, vec3(1.0), 0.75);
    float frame = (1.0 - smoothstep(0.5, 1.8, rim)) * start * (1.0 - smoothstep(0.85, 1.0, o));
    vec4  c = vec4(0.0);
    if (behind < 0.0) {
        // Not yet read: dots, waiting.
        vec2 g = abs(fract((at - box.xy) / 18.0) - 0.5) * 18.0;
        c = vec4(vec3(0.01, 0.03, 0.045), 0.55) * start;
        c = over(c, accent, (1.0 - smoothstep(0.5, 1.4, length(g))) * 0.5 * start);
    } else {
        const vec2 CELL = vec2(10.0, 16.0);
        vec2  cell = floor((at - box.xy) / CELL);
        float done = behind * 2.4 - hash(cell) * 0.7;
        if (done > 0.25) {
            c = pick(at);
            c.rgb = mix(c.rgb, accent * c.a, clamp((0.45 - done) * 2.0, 0.0, 0.6));
        } else {
            vec4  there = fringe ? pick(box.xy + (cell + 0.5) * CELL) : vec4(0.4);
            vec2  bit = floor(fract((at - box.xy) / CELL) * vec2(5.0, 7.0));
            float ink = step(bit.x, 3.0) * step(bit.y, 5.0) * step(0.5, hash(cell * 3.3 + bit + floor(o * 34.0) * 0.37));
            c = vec4(vec3(0.01, 0.03, 0.045), 0.8);
            c = over(c, mix(accent, white, luma(there)), ink * (0.3 + 0.7 * hash(cell + 9.0)));
        }
    }
    float far = abs(behind) * box.w;
    float run = step(bar, 1.05);
    c = over(c, accent, exp(-far / 24.0) * 0.55 * glow * run);
    c = over(c, white, (1.0 - smoothstep(1.0, 2.4, far)) * run);
    // Small arrows ride along at both edges.
    float side = min(at.x - box.x, box.x + box.z - at.x);
    c = over(c, white, step(far + side, 13.0) * run);
    return over(c, accent, frame);
}

// An expanding aperture with two counter-rotating, broken guide rings.
vec4 iris(vec2 at, vec2 uv) {
    vec2 q = (uv - 0.5) * box.zw;
    float r = length(q);
    float t = 1.0 - p;
    float edge = (0.5 * length(box.zw) + 32.0) * smoothstep(0.0, 1.0, t);
    float d = r - edge;
    if (d > 25.0) return vec4(0.0);
    if (d < -24.0) return pick(at);
    float light = glow * smoothstep(0.0, 0.09, t);
    vec4 c = d < 0.0 ? pick(at) * smoothstep(0.0, 12.0, -d) : vec4(0.0);
    float ring = 1.0 - smoothstep(0.5, 1.7, abs(d));
    float guides = 0.0;
    if (fringe && d > 4.0 && r > 0.0) {
        float angle = atan(q.y, q.x) * 0.159155;
        float arc = step(0.25, fract(6.0 * angle + t * 1.5));
        float tick = step(0.80, fract(48.0 * angle - t * 2.0));
        guides = arc * (1.0 - smoothstep(0.6, 1.8, abs(d - 9.0)))
               + tick * (1.0 - smoothstep(1.6, 2.6, abs(d - 17.0)));
    }
    c = over(c, accent, light * (0.72 * guides + 0.45 * (1.0 - smoothstep(0.0, 22.0, abs(d)))));
    return over(c, mix(accent, vec3(1.0), 0.75), ring * light);
}

// An accordion opens from the spine. Every pair of faces shares a hinge
// and recedes together, keeping the picture continuous across the fold.
vec4 fold(vec2 at, vec2 uv) {
    float t = 1.0 - p;
    float span = smoothstep(0.0, 1.0, t);
    vec2 q = uv - 0.5;
    q.x /= max(span, 0.0001);
    if (abs(q.x) > 0.5 + 4.0 / box.z) return vec4(0.0);
    float pairs = clamp(floor(box.z / 180.0 + 0.5), 2.0, 10.0);
    float x = fract((q.x + 0.5) * pairs);
    float depth = abs(x * 2.0 - 1.0);
    float tilt = sqrt(max(0.0, 1.0 - span * span));
    q.y *= 1.0 + depth * tilt * 0.24;
    if (abs(q.y) > 0.5 + 4.0 / box.w) return vec4(0.0);
    vec4 c = pick(box.xy + (q + 0.5) * box.zw);
    c.rgb *= 1.0 - tilt * (0.28 * depth + 0.34 * step(0.5, x));
    float crease = depth * span * box.z / (2.0 * pairs);
    float edge = 1.0 - smoothstep(0.2, 1.2, crease);
    if (fringe) edge += 0.36 * (1.0 - smoothstep(0.0, 9.0, crease));
    c = over(c, accent, c.a * glow * edge * tilt);
    return c * smoothstep(0.0, 0.12, t);
}

// Staggered traces advance in parallel. A spark leads each copper track,
// then the strip of window behind it settles into place.
vec4 circuit(vec2 at, vec2 uv) {
    float t = 1.0 - p;
    float pitch = clamp(box.w / 18.0, 14.0, 44.0);
    float row = floor((at.y - box.y) / pitch);
    float phase = hash(vec2(row, 4.0));
    float d = (t * 1.48 - phase * 0.22 - uv.x) * box.z;
    if (d < -8.0) return vec4(0.0);
    float trail = min(box.z * 0.19, 140.0);
    if (d >= trail) return pick(at);
    vec4 c = d > 0.0 ? pick(at) * smoothstep(0.0, trail, d) : vec4(0.0);
    float y = (fract((at.y - box.y) / pitch) - 0.5) * pitch;
    float bend = clamp((uv.x - 0.3 - phase * 0.4) * box.z, -0.22 * pitch, 0.22 * pitch);
    y += mod(row, 2.0) < 1.0 ? bend : -bend;
    float spark = length(vec2(d, y));
    float trace = (1.0 - smoothstep(0.4, 1.3, abs(y))) * step(0.0, d);
    float light = glow * smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.0, trail, d));
    if (fringe) trace += 0.5 * (1.0 - smoothstep(0.0, 8.0, spark));
    c = over(c, accent, trace * light);
    return over(c, mix(accent, vec3(1.0), 0.8), (1.0 - smoothstep(1.2, 3.0, spark)) * light);
}

// A quiet diagonal wipe, with no distortion or moving texture coordinates.
vec4 veil(vec2 at, vec2 uv) {
    float d = (1.0 - p) * 1.36 - 0.18 - dot(uv, vec2(0.62, 0.38));
    if (d <= -0.15) return vec4(0.0);
    vec4 c = pick(at);
    if (d >= 0.15) return c;
    float band = 1.0 - smoothstep(0.0, 0.12, abs(d));
    if (fringe) band += 0.45 * (1.0 - smoothstep(0.0, 0.006, abs(d)));
    return over(c, accent, c.a * band * glow * 0.42) * smoothstep(-0.15, 0.15, d);
}

vec4 materialize(vec2 at, vec2 uv) {
    if (p <= 0.0) return pick(at);
    if (p >= 1.0) return vec4(0.0);
    if (style == 7) return hologram(at, uv);
    if (style == 8) return particles(at, uv);
    if (style == 9) return decode(at, uv);
    if (style == 10) return iris(at, uv);
    if (style == 11) return fold(at, uv);
    if (style == 12) return circuit(at, uv);
    return veil(at, uv);
}

void main() {
    if (style > 6) {
        vec2 at = gl_FragCoord.xy + dstPos, uv = (at - box.xy) / box.zw;
        fragColor = clamp(materialize(at, uv), 0.0, 1.0);
        fragColor.rgb = min(fragColor.rgb, vec3(fragColor.a));
        return;
    }
    if (style > 0) {
        vec2 at = gl_FragCoord.xy + dstPos, uv = (at - box.xy) / box.zw;
        vec4 o = style == 1 ? burn(at, uv) : style == 2 ? dust(at, uv) : style == 3 ? glitch(at, uv) : style == 4 ? tv(at - box.xy - box.zw * 0.5) : tiles(at, uv);
        fragColor = clamp(o * (1.0 - smoothstep(0.97, 1.0, p)), 0.0, 1.0);
        return;
    }
    vec2  centre = box.xy + box.zw * 0.5;
    vec2  d = gl_FragCoord.xy + dstPos - centre;
    float R = length(box.zw) * 0.5;
    float size = max(1.0 - p, 0.001);          // how much of the window is left
    float r = length(d) / (R * size);          // 0 centre .. 1 rim, shrinking
    float hold = 1.0 - clamp(r, 0.0, 1.0);
    float a = twist * p * hold * hold + 1.2 * p * p; // the core turns fastest
    vec2  s = d / size;

    vec4 c;
    if (fringe) {
        float split = 0.05 * p;
        vec4 m = pick(centre + rot(s, a));
        c = vec4(pick(centre + rot(s, a + split)).r, m.g, pick(centre + rot(s, a - split)).b, m.a);
        c.rgb = min(c.rgb, vec3(c.a));         // stay premultiplied
    } else
        c = pick(centre + rot(s, a));

    // Neon arms, only on the window itself.
    float th = atan(d.y, d.x);
    float arms = 0.5 + 0.5 * cos(3.0 * th + 7.0 * log(r + 0.05) + a * 2.0);
    arms *= arms; arms *= arms;
    float heat = glow * p * (1.0 - p) * 4.0;
    c.rgb = mix(c.rgb, accent * c.a, clamp(arms * heat * 0.75, 0.0, 1.0));

    // The core: a small light the window falls into.
    float q = length(d) / (R * 0.16);
    float core = exp(-q * q * 3.0) * heat * 0.8;
    c += vec4(mix(accent, vec3(1.0), clamp(core, 0.0, 1.0) * 0.6), 1.0) * clamp(core, 0.0, 1.0) * (1.0 - c.a * 0.5);
    fragColor = clamp(c, 0.0, 1.0);
})";

    GLuint g_program = 0, g_vao = 0;
    struct {
        GLint tex, dstPos, src, box, p, twist, glow, accent, fringe, style, seed;
    } g_u;

    PFNGLGENQUERIESEXTPROC          genQueries       = nullptr;
    PFNGLDELETEQUERIESEXTPROC       deleteQueries    = nullptr;
    PFNGLBEGINQUERYEXTPROC          beginQuery       = nullptr;
    PFNGLENDQUERYEXTPROC            endQuery         = nullptr;
    PFNGLGETQUERYOBJECTUIVEXTPROC   getQueryUiv      = nullptr;
    PFNGLGETQUERYOBJECTUI64VEXTPROC getQueryU64      = nullptr;
    constexpr size_t                QUERIES          = 32;
    std::array<GLuint, QUERIES>     g_queries        = {};
    std::array<bool, QUERIES>       g_pending        = {};
    bool                            g_timing         = false;
    Vortex::SStats                  g_stats;

    GLuint compile(GLenum type, const char* text, std::string& error) {
        GLuint s = glCreateShader(type);
        glShaderSource(s, 1, &text, nullptr);
        glCompileShader(s);
        GLint ok = 0;
        glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
        if (!ok) {
            char log[2048] = {};
            glGetShaderInfoLog(s, sizeof(log) - 1, nullptr, log);
            error = log;
            glDeleteShader(s);
            return 0;
        }
        return s;
    }

    // Results arrive a few frames late; never wait for them.
    int freeQuery() {
        int slot = -1;
        for (size_t i = 0; i < QUERIES; ++i) {
            if (g_pending[i]) {
                GLuint ready = 0;
                getQueryUiv(g_queries[i], GL_QUERY_RESULT_AVAILABLE_EXT, &ready);
                if (!ready)
                    continue;
                GLuint64 ns = 0;
                getQueryU64(g_queries[i], GL_QUERY_RESULT_EXT, &ns);
                g_pending[i]     = false;
                const double us  = ns / 1000.0;
                g_stats.lastUs   = us;
                g_stats.maxUs    = std::max(g_stats.maxUs, us);
                g_stats.recentUs = g_stats.samples ? g_stats.recentUs * 0.8 + us * 0.2 : us;
                g_stats.avgUs += (us - g_stats.avgUs) / double(++g_stats.samples);
            }
            slot = int(i);
        }
        return slot;
    }

    // Test aid: FURARCHY_VORTEX_DUMP=<dir> writes every drawn frame as RGBA.
    void dump(const Vortex::SDraw& d) {
        static const char* DIR = getenv("FURARCHY_VORTEX_DUMP");
        static int         n   = 0;
        if (!DIR || n > 400)
            return;
        std::vector<uint8_t> px(size_t(d.dstW) * d.dstH * 4);
        glReadPixels(0, 0, d.dstW, d.dstH, GL_RGBA, GL_UNSIGNED_BYTE, px.data());
        char path[512];
        snprintf(path, sizeof(path), "%s/%04d_%dx%d_%.3f.rgba", DIR, n++, d.dstW, d.dstH, d.progress);
        if (FILE* f = fopen(path, "wb")) {
            fwrite(px.data(), 1, px.size(), f);
            fclose(f);
        }
    }
}

bool Vortex::init(std::string& error) {
    GLuint v = compile(GL_VERTEX_SHADER, VERT, error);
    GLuint f = v ? compile(GL_FRAGMENT_SHADER, FRAG, error) : 0;
    if (!v || !f) {
        glDeleteShader(v);
        return false;
    }
    g_program = glCreateProgram();
    glAttachShader(g_program, v);
    glAttachShader(g_program, f);
    glLinkProgram(g_program);
    glDeleteShader(v);
    glDeleteShader(f);
    GLint ok = 0;
    glGetProgramiv(g_program, GL_LINK_STATUS, &ok);
    if (!ok) {
        error = "shader link failed";
        destroy();
        return false;
    }
    g_u = {
        .tex    = glGetUniformLocation(g_program, "tex"),
        .dstPos = glGetUniformLocation(g_program, "dstPos"),
        .src    = glGetUniformLocation(g_program, "src"),
        .box    = glGetUniformLocation(g_program, "box"),
        .p      = glGetUniformLocation(g_program, "p"),
        .twist  = glGetUniformLocation(g_program, "twist"),
        .glow   = glGetUniformLocation(g_program, "glow"),
        .accent = glGetUniformLocation(g_program, "accent"),
        .fringe = glGetUniformLocation(g_program, "fringe"),
        .style  = glGetUniformLocation(g_program, "style"),
        .seed   = glGetUniformLocation(g_program, "seed"),
    };
    glGenVertexArrays(1, &g_vao);

    const char* ext = reinterpret_cast<const char*>(glGetString(GL_EXTENSIONS));
    if (ext && strstr(ext, "GL_EXT_disjoint_timer_query")) {
        genQueries    = reinterpret_cast<PFNGLGENQUERIESEXTPROC>(eglGetProcAddress("glGenQueriesEXT"));
        deleteQueries = reinterpret_cast<PFNGLDELETEQUERIESEXTPROC>(eglGetProcAddress("glDeleteQueriesEXT"));
        beginQuery    = reinterpret_cast<PFNGLBEGINQUERYEXTPROC>(eglGetProcAddress("glBeginQueryEXT"));
        endQuery      = reinterpret_cast<PFNGLENDQUERYEXTPROC>(eglGetProcAddress("glEndQueryEXT"));
        getQueryUiv   = reinterpret_cast<PFNGLGETQUERYOBJECTUIVEXTPROC>(eglGetProcAddress("glGetQueryObjectuivEXT"));
        getQueryU64   = reinterpret_cast<PFNGLGETQUERYOBJECTUI64VEXTPROC>(eglGetProcAddress("glGetQueryObjectui64vEXT"));
        g_timing      = genQueries && deleteQueries && beginQuery && endQuery && getQueryUiv && getQueryU64;
        if (g_timing)
            genQueries(QUERIES, g_queries.data());
    }
    return true;
}

void Vortex::destroy() {
    if (g_timing)
        deleteQueries(QUERIES, g_queries.data());
    g_timing  = false;
    g_pending = {};
    if (g_vao)
        glDeleteVertexArrays(1, &g_vao);
    if (g_program)
        glDeleteProgram(g_program);
    g_vao = g_program = 0;
}

void Vortex::draw(const SDraw& d) {
    if (!g_program || d.dstW <= 0 || d.dstH <= 0)
        return;

    // Hyprland caches its GL state, so put back exactly what was there.
    GLint     program, vao, activeTex, tex, drawFB, readFB, viewport[4];
    glGetIntegerv(GL_CURRENT_PROGRAM, &program);
    glGetIntegerv(GL_VERTEX_ARRAY_BINDING, &vao);
    glGetIntegerv(GL_ACTIVE_TEXTURE, &activeTex);
    glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING, &drawFB);
    glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING, &readFB);
    glGetIntegerv(GL_VIEWPORT, viewport);
    const bool blend = glIsEnabled(GL_BLEND), scissor = glIsEnabled(GL_SCISSOR_TEST), stencil = glIsEnabled(GL_STENCIL_TEST);
    glActiveTexture(GL_TEXTURE0);
    glGetIntegerv(GL_TEXTURE_BINDING_2D, &tex);

    glBindFramebuffer(GL_FRAMEBUFFER, d.dstFramebuffer);
    glViewport(0, 0, d.dstW, d.dstH);
    glDisable(GL_BLEND);
    glDisable(GL_SCISSOR_TEST);
    glDisable(GL_STENCIL_TEST);
    glUseProgram(g_program);
    glBindVertexArray(g_vao);
    glBindTexture(GL_TEXTURE_2D, d.srcTexture);
    glUniform1i(g_u.tex, 0);
    glUniform2f(g_u.dstPos, d.dstX, d.dstY);
    glUniform4f(g_u.src, d.srcX, d.srcY, d.srcW, d.srcH);
    glUniform4f(g_u.box, d.boxX, d.boxY, d.boxW, d.boxH);
    glUniform1f(g_u.p, std::clamp(d.progress, 0.F, 1.F));
    glUniform1f(g_u.twist, d.twist);
    glUniform1f(g_u.glow, d.glow);
    glUniform3f(g_u.accent, d.accent[0], d.accent[1], d.accent[2]);
    glUniform1i(g_u.fringe, d.fringe);
    glUniform1i(g_u.style, d.style);
    glUniform1f(g_u.seed, d.seed);

    const int slot = g_timing ? freeQuery() : -1;
    if (slot >= 0)
        beginQuery(GL_TIME_ELAPSED_EXT, g_queries[slot]);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    if (slot >= 0) {
        endQuery(GL_TIME_ELAPSED_EXT);
        g_pending[slot] = true;
    }
    ++g_stats.draws;
    g_stats.simplified += !d.fringe;
    dump(d);

    glBindTexture(GL_TEXTURE_2D, tex);
    glActiveTexture(activeTex);
    glBindVertexArray(vao);
    glUseProgram(program);
    if (blend) glEnable(GL_BLEND);
    if (scissor) glEnable(GL_SCISSOR_TEST);
    if (stencil) glEnable(GL_STENCIL_TEST);
    glViewport(viewport[0], viewport[1], viewport[2], viewport[3]);
    glBindFramebuffer(GL_DRAW_FRAMEBUFFER, drawFB);
    glBindFramebuffer(GL_READ_FRAMEBUFFER, readFB);
}

const Vortex::SStats& Vortex::stats() { return g_stats; }
void Vortex::resetStats() {
    g_stats = {};
    g_pending = {}; // Discard results from before the reset.
}
