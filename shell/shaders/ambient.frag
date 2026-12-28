#version 440
// One light layer over the wallpaper: a breathing halo plus the theme's effect.
// Everything is computed per pixel, so it costs no CPU however many specks.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float effect;   // 0 none, 1 drift, 2 embers, 3 aurora, 4 grid
    vec2 size;      // in screen pixels
    vec4 mark;      // glow centre x, y, radius (pixels), strength
    vec4 colA;
    vec4 colB;
    float sound;    // 0 to 1
    float load;     // how busy the computer is, 0 to 1
};
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
// Fine fibres that grow out of the mark and drift like something in deep water.
vec3 strands(vec2 p) {
    vec2 q = (p - mark.xy) / mark.z;
    float r = length(q);
    if (r < 0.75) return vec3(0.0);
    float th = atan(q.y, q.x), out_ = r - 0.75;
    vec3 c = vec3(0.0);
    for (int layer = 0; layer < 3; ++layer) {
        float k = float(layer), n = 46.0 + 34.0 * k;
        // They bend more the further out they are, and with the sound.
        float bend = sin(out_ * (2.2 + k) - time * (0.22 + 0.05 * k) + th * 3.0) * 0.10 * out_ + sin(out_ * 5.0 + time * 0.31 + th * (5.0 + k)) * (0.018 + 0.05 * sound) * smoothstep(0.0, 0.8, out_);
        float a = (th + bend + k * 0.7) / 6.2831853 * n, id = floor(a), h = hash(vec2(mod(id, n), k + 3.0));
        if (h < 0.42) continue;
        float wide = r * mark.z * 6.2831853 / n; // px between two of them
        float d = abs(fract(a) - 0.5 - (h - 0.7) * 0.7) * wide;
        float reach = (0.7 + 2.6 * h * h) * (0.9 + 0.12 * sin(time * 0.2 + h * 40.0));
        float body = smoothstep(0.0, 0.25, out_) * (1.0 - smoothstep(reach * 0.45, reach, out_));
        // Light that runs along them, faster when the computer works.
        float run = pow(0.5 + 0.5 * sin(out_ * 4.5 - time * (0.7 + 1.3 * load) + h * 60.0), 6.0);
        float line = 1.0 - smoothstep(0.35, 1.5 + 0.6 * h, d);
        float veil = exp(-d * 0.16) * 0.10;
        vec3 tone = mix(colB.rgb, colA.rgb, h);
        if (h > 0.965) tone = vec3(0.85, 0.46, 0.18);
        c += tone * (line * (0.10 + 0.55 * run + 0.25 * sound) + veil * (0.35 + run)) * body * (0.75 - 0.18 * k);
    }
    return c;
}

// One soft speck per cell, wandering inside it.
float specks(vec2 p, float cell, float r, float t, float keep) {
    vec2 id = floor(p / cell), f = fract(p / cell);
    float h = hash(id);
    if (h > keep) return 0.0;
    float h2 = hash(id + 7.1);
    vec2 c = 0.5 + 0.3 * vec2(sin(t * (0.3 + h2 * 0.4) + h * 40.0), cos(t * (0.25 + h * 2.0 * 0.3) + h2 * 40.0));
    float d = length(f - c) * cell;
    float twinkle = 0.55 + 0.45 * sin(t * (0.5 + h2) + h2 * 30.0);
    return smoothstep(r, 0.0, d) * twinkle;
}
void main() {
    vec2 p = qt_TexCoord0 * size;
    vec3 c = vec3(0.0);
    if (mark.w > 0.0) {
        float d = (length(p - mark.xy) - mark.z) / mark.z;
        float halo = d > 0.0 ? exp(-d * 4.5) : exp(d * 7.0);
        c += colA.rgb * halo * mark.w * (0.55 + 0.45 * sin(time * 0.92));
    }
    if (effect > 0.5 && effect < 1.5) {
        c += colA.rgb * specks(p + vec2(time * 5.0, -time * 3.0), 190.0, 3.4, time, 0.5) * 0.6;
        c += colB.rgb * specks(p + vec2(-time * 3.0, -time * 2.0) + 400.0, 120.0, 2.2, time, 0.4) * 0.45;
    } else if (effect < 2.5 && effect > 1.5) {
        float fade = smoothstep(0.05, 0.95, qt_TexCoord0.y);
        vec2 q = p + vec2(sin(p.y * 0.006 + time * 0.4) * 24.0, time * 26.0);
        c += colA.rgb * specks(q, 150.0, 3.6, time * 1.6, 0.55) * fade;
        c += colB.rgb * specks(q * 1.0 + vec2(300.0, time * 16.0), 96.0, 2.2, time * 2.0, 0.4) * fade * 0.7;
    } else if (effect < 3.5 && effect > 2.5) {
        for (int i = 0; i < 3; ++i) {
            float k = float(i), x = qt_TexCoord0.x * (3.0 + k) + k * 2.1;
            float y = 0.20 + 0.11 * k + 0.07 * sin(x + time * 0.17) + 0.035 * sin(x * 2.3 - time * 0.23);
            float d = qt_TexCoord0.y - y;
            float band = d > 0.0 ? exp(-d * 26.0) : exp(d * 8.0);
            band *= 0.6 + 0.4 * sin(qt_TexCoord0.x * 38.0 + time * 0.5 + k * 3.0) * sin(x * 3.0 - time * 0.3);
            c += mix(colA.rgb, colB.rgb, k * 0.45) * band * 0.13;
        }
        c += colA.rgb * specks(p + time * 2.0, 210.0, 2.4, time, 0.4) * 0.4;
    } else if (effect > 3.5 && effect < 4.5) {
        float horizon = 0.70, y = qt_TexCoord0.y;
        if (y > horizon) {
            float z = 0.09 / (y - horizon + 0.004);
            vec2 g = vec2((qt_TexCoord0.x - 0.5) * z * 9.0, z * 3.2 + time * 0.22);
            vec2 w = fwidth(g) * 1.2, l = smoothstep(w, vec2(0.0), abs(fract(g + 0.5) - 0.5));
            float near = smoothstep(horizon, 1.0, y);
            c += mix(colB.rgb, colA.rgb, near) * max(l.x, l.y) * near * 0.42;
        } else c += colB.rgb * specks(p + time * 1.5, 130.0, 2.0, time, 0.45) * (1.0 - y / horizon) * 0.7;
        c += colA.rgb * exp(-abs(y - horizon) * 60.0) * 0.16;
    }
    if (effect > 4.5) {
        c = strands(p) * 0.8 + colA.rgb * specks(p + vec2(time * 2.0, -time * 1.4), 230.0, 2.4, time, 0.4) * 0.3;
    }
    // Adds light only (premultiplied, no alpha); a little noise hides banding.
    c += (hash(p + fract(time)) - 0.5) / 255.0 * step(0.004, c.r + c.g + c.b);
    fragColor = vec4(max(c, 0.0), 0.0) * qt_Opacity;
}
