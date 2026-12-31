#version 440
// The one frame, from modern to futuristic: soft, round and raised, or cut,
// flat and drawn with light, and everything between (core/style.json says what
// belongs to a position). `open` unfolds it: two sparks draw a line, the line
// thickens, splits and slides apart into a frame.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float open;      // 0 closed, 1 open
    float flat_;     // 1: the line lies down and opens up and down
    float cut;       // how large the cut corners are, px
    float glow;
    float body;      // how solid the inside is
    float grid;      // dots inside
    float lit;       // 0 to 1, brighter: focus, hover, alarm
    vec2 size;       // with the margin
    float margin;
    float heavy;     // 1: chunky corners and notches, as it was at first
    vec4 accent;
    vec4 inside;
    float travel;
    float centered;
    float line;      // how bright the lines are; at 0 the plain one in `steel` is left
    float radius;    // how round the corners are, px
    float shade;     // 0 to 1: raised, with the light from above
    float shadow;    // 0 to 1: how much it throws, within the margin
    float ticks;     // 1: square, with a bracket at each corner
    vec4 steel;
};
float box(vec2 p, vec2 h, float c, float r) {
    vec2 q = abs(p) - h + r;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    // The upper right and the lower left corner are cut, once that takes more than the rounding does.
    return max(d, (abs(p.x - p.y) - (h.x + h.y - c)) * 0.7071);
}
void main() {
    vec2 p = qt_TexCoord0 * size - size * 0.5;
    vec2 h = size * 0.5 - margin;
    if (flat_ > 0.5) { p = p.yx; h = h.yx; }
    float span = smoothstep(0.0, centered > 0.5 ? 0.34 : 0.15, open);
    float wide = travel;
    vec2 now = vec2(mix(1.0 + 2.5 * smoothstep(0.3, 0.45, open), h.x, wide), max(1.0, h.y * span));
    if (centered < 0.5) p.x += h.x - now.x;
    float c = cut * mix(0.6, 1.0, heavy) * wide * (1.0 - ticks);
    float r = min(radius, min(now.x, now.y)) * (1.0 - ticks);
    float d = box(p, now, c, r);
    // What is chosen lights up, also where nothing else does.
    float bright = mix(line, max(line, 1.0), lit * shade);
    float px = 1.0;
    float edge = 1.0 - smoothstep(0.0, px, abs(d + 0.5) - 0.1);
    // The corners are drawn once more, brighter, as thin as the rest.
    vec2 q = now - abs(p);
    float reach = min(13.0, min(now.x, now.y) * 0.5);
    float corner = (1.0 - smoothstep(0.0, 0.001 + 26.0 * shade, q.x + q.y - reach - max(c, r))) * step(-1.0, min(q.x, q.y));
    float strong = edge * corner * step(0.02, wide) * (0.62 + 0.38 * lit) * span * bright;
    if (heavy > 0.5) {
        float far = step(q.x + q.y, min(30.0, min(now.x, now.y) * 0.55) + c * 0.6);
        float side = step(abs(p.y), min(20.0, now.y * 0.22)) * step(q.x, 7.0);
        strong = max(strong, (1.0 - smoothstep(0.0, px, abs(d + 1.6) - 1.4)) * max(far, side) * step(0.02, wide) * span * bright);
    }
    if (ticks > 0.5) {
        float far = max(q.x, q.y), near = min(q.x, q.y);
        float bracket = (1.0 - smoothstep(reach - 0.5, reach + 0.5, far)) * (1.0 - smoothstep(1.7, 2.3, near)) * step(0.0, near);
        strong = max(strong * 0.3, bracket * step(0.02, wide) * span * clamp(bright, 0.55, 1.0));
    }
    // While it is still a line, all of it is hot.
    float hot = pow(1.0 - wide, 5.0) * (1.0 - smoothstep(0.0, 1.5, d));
    // The sparks run ahead of the line.
    vec2 tip = vec2(0.0, h.y * span);
    float spark = (1.0 - smoothstep(0.34, 0.5, open)) * (exp(-length(p - tip) * 0.35) + exp(-length(p + tip) * 0.35)) * step(0.001, open);
    float in_ = 1.0 - smoothstep(-px, 0.0, d);
    float dots = 0.0;
    if (grid > 0.0) {
        vec2 g = abs(fract((qt_TexCoord0 * size - margin) / 32.0 + 0.5) - 0.5) * 32.0;
        dots = max(1.0 - smoothstep(0.0, 1.0, g.x), 1.0 - smoothstep(0.0, 1.0, g.y)) * grid * in_ * wide * 0.16;
    }
    float halo = exp(-max(d, 0.0) * 0.32) * step(0.0, d) * glow * (0.10 + 0.40 * lit);
    float inner = exp(min(d, 0.0) * 0.11) * in_ * (0.035 * (1.0 - shade) + 0.06 * lit) * wide;
    float fill = in_ * body * (centered > 0.5 ? smoothstep(0.42, 0.65, open) : smoothstep(0.15, 0.26, open));
    float up = 1.0 - clamp((qt_TexCoord0.y * size.y - margin) / max(1.0, size.y - 2.0 * margin), 0.0, 1.0);
    vec3 rgb = min(inside.rgb * (1.0 + 0.4 * shade * up), 1.0) * fill;
    float a = fill;
    float plain = clamp(edge * span * steel.a * (1.0 - min(bright, 1.0)), 0.0, 1.0);
    rgb = mix(rgb, mix(steel.rgb, vec3(1.0), 0.18 * shade * up), plain); a = max(a, plain);
    vec3 white = mix(accent.rgb, vec3(1.0), 0.75);
    float line_ = clamp(edge * (0.20 + 0.35 * lit) * span * bright, 0.0, 1.0);
    rgb = mix(rgb, accent.rgb, line_); a = max(a, line_);
    rgb = mix(rgb, mix(accent.rgb, white, 0.25 * lit), clamp(strong, 0.0, 1.0)); a = max(a, min(strong, 1.0));
    rgb += accent.rgb * (inner + dots * 0.22); a = max(a, inner + dots * 0.22);
    rgb = mix(rgb, white, clamp(hot, 0.0, 1.0)); a = max(a, hot);
    rgb += white * spark; a = max(a, spark);
    rgb += accent.rgb * halo * (1.0 - a); a = max(a, halo);
    // A short luminous scan head follows the deploying edge, never at rest.
    if (centered < 0.5 && wide < 1.0) {
        float scan = exp(-abs(q.x) * 0.28) * in_ * step(0.0, p.x) * (1.0 - smoothstep(0.86, 1.0, wide)) * (1.0 - 0.7 * shade);
        rgb += accent.rgb * scan * 0.55;
        a = max(a, scan);
    }
    if (shadow > 0.0) {
        vec2 fall = flat_ > 0.5 ? vec2(3.0, 0.0) : vec2(0.0, 3.0);
        float s = 1.0 - smoothstep(-9.0, margin - 3.0, box(p - fall, now, c, r));
        a += s * s * 0.75 * shadow * (1.0 - in_) * span * wide * (1.0 - a);
    }
    float seen = step(0.0005, open);
    color = vec4(min(rgb, vec3(1.0)), clamp(a, 0.0, 1.0)) * qt_Opacity * seen;
}
