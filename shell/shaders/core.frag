#version 440
// Rings that each show one reading: the fuller, the more of it is lit.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float count;
    float open;
    float sound;
    float px;       // one pixel, in halves of the picture
    vec4 va; vec4 vb;   // how full
    vec4 aa; vec4 ab;   // turned how far
    vec4 colA; vec4 colB; vec4 bad;
    float alarms;   // one bit for each
    float hot;      // the light in the middle
    vec4 warm;
};
const float TAU = 6.2831853;
float at(vec4 a, vec4 b, int i) { return i < 4 ? a[i] : b[i - 4]; }
void main() {
    vec2 p = qt_TexCoord0 * 2.0 - 1.0;
    float r = length(p), th = atan(p.x, -p.y);
    vec3 light = vec3(0.0);
    int n = int(count);
    float room = 0.62 / max(count, 1.0);
    for (int i = 0; i < n; ++i) {
        // Growing out of the middle, one after the other.
        float o = clamp(open * 1.8 - float(i) * 0.8 / count, 0.0, 1.0);
        o = 1.0 - pow(1.0 - o, 3.0);
        float mid = (0.95 - (float(i) + 0.5) * room) * o;
        float v = clamp(at(va, vb, i), 0.0, 1.0);
        float a = fract((th - at(aa, ab, i)) / TAU);
        int kind = i % 4;
        float w = room * (kind == 0 ? 0.13 : kind == 1 ? 0.24 : kind == 2 ? 0.045 : 0.13);
        float d = abs(r - mid) - w;
        float band = 1.0 - smoothstep(-px, px, d);
        float lit = step(a, v), cells = 1.0;
        if (kind == 0) { // broken pieces
            float s = fract(a * 7.0);
            cells = step(0.06, s) * step(s, 0.94 - 0.35 * step(0.5, fract(floor(a * 7.0) * 0.381)));
            float inner = 1.0 - smoothstep(-px, px, abs(r - mid + w * 1.7) - px * 0.7);
            light += colA.rgb * inner * 0.28;
        } else if (kind == 1) { // fine marks
            cells = step(fract(a * 96.0), 0.38);
        } else if (kind == 2) { // a line, thick where it counts
            float thick = 1.0 - smoothstep(-px, px, abs(r - mid) - w * 2.4);
            light += mix(colA.rgb, warm.rgb, smoothstep(0.6, 0.8, a)) * thick * lit * (0.34 + 0.30 * v);
            cells = step(0.02, fract(a * 3.0));
            // A scale beside it, every tenth mark longer.
            float long_ = step(fract(a * 12.0 + 0.02), 0.04);
            light += colA.rgb * step(fract(a * 120.0), 0.22 + 0.5 * long_) * (1.0 - smoothstep(-px, px, abs(r - mid - room * 0.3) - room * (0.07 + 0.07 * long_))) * 0.3 * o;
        } else { // blocks
            cells = step(0.22, fract(a * 40.0));
        }
        // Fine lines between the rings.
        light += colA.rgb * (1.0 - smoothstep(0.0, px * 1.2, abs(r - mid + room * 0.46))) * 0.13 * o;
        vec3 tone = i % 3 == 2 ? colB.rgb : colA.rgb;
        if (kind == 3 || kind == 0) tone = mix(tone, warm.rgb, smoothstep(0.55, 0.75, a) * lit);
        if (mod(floor(alarms / exp2(float(i))), 2.0) > 0.5) tone = bad.rgb;
        float glow = exp(-max(d, 0.0) / (room * 0.35)) * (1.0 - band) * lit * (0.05 + 0.10 * v);
        light += tone * (band * cells * mix(0.14, 0.42 + 0.30 * v, lit) + glow) * o;
        // The end of the lit part is the brightest.
        float tip = exp(-pow((fract(a - v + 0.5) - 0.5) * TAU * mid / 0.02, 2.0)) * band * step(0.01, v);
        light += mix(tone, vec3(1.0), 0.8) * tip * o;
    }
    float beat = 0.55 + 0.45 * sound;
    float core = exp(-pow(r / (0.20 + 0.07 * sound), 2.0) * 2.2) * hot * beat * min(open * 4.0, 1.0);
    light += mix(colA.rgb, vec3(1.0), clamp(core * 1.4, 0.0, 1.0)) * core;
    light += colA.rgb * exp(-abs(r - 0.31 - 0.03 * sound) / 0.006) * 0.35 * hot * open;
    float a = clamp(max(light.r, max(light.g, light.b)), 0.0, 1.0);
    color = vec4(min(light, vec3(1.0)), a) * qt_Opacity;
}
