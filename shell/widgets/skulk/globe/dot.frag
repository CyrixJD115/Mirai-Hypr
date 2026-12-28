#version 440
layout(location = 0) in vec4 at_;
layout(location = 1) in vec4 look;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float lon0; float lat0; float radius; float open;
    float n; float t;
    vec2 size;
    vec4 c0; vec4 c1; vec4 c2; vec4 c3; vec4 c4; vec4 c5; vec4 c6; vec4 c7;
};
vec3 tone(float k) {
    int i = int(k + 0.5);
    return i == 0 ? c0.rgb : i == 1 ? c1.rgb : i == 2 ? c2.rgb : i == 3 ? c3.rgb : i == 4 ? c4.rgb : i == 5 ? c5.rgb : i == 6 ? c6.rgb : c7.rgb;
}
float line(float d, float w) { return 1.0 - smoothstep(w, w + 1.1, abs(d)); }
void main() {
    float r = length(at_.xy), W = at_.z, a = 0.0, hot = 0.0;
    float edge = 1.0 - smoothstep(W * 0.82, W, r); // nothing is cut off square
    int form = int(look.y + 0.5);
    if (form == 0) {        // a light
        a = exp(-r * r / (W * W) * 7.0) * 0.55;
        hot = 1.0 - smoothstep(W * 0.14, W * 0.14 + 1.2, r);
    } else if (form == 1) { // a diamond with a light in it
        float d = abs(at_.x) + abs(at_.y);
        a = line(d - W * 0.6, 0.5) * 0.95 + exp(-r * r / (W * W) * 6.0) * 0.3;
        hot = 1.0 - smoothstep(W * 0.16, W * 0.16 + 1.3, d);
    } else if (form == 2) { // a ring that opens once: something happened here
        float f = clamp(at_.w / max(look.w, 0.01), 0.0, 1.0), g = 1.0 - (1.0 - f) * (1.0 - f);
        a = line(r - W * 0.8 * g, 0.4) * (1.0 - f) + exp(-r * r * 0.25) * (1.0 - f) * 0.9;
    } else if (form == 3) { // rings that go on opening: still going on
        for (int i = 0; i < 2; ++i) { float f = fract(t * 0.45 + float(i) * 0.5); a += line(r - W * 0.85 * f, 0.4) * (1.0 - f); }
        hot = 1.0 - smoothstep(2.0, 3.2, r);
    } else if (form == 4) { // a square: a building of the net
        float d = max(abs(at_.x), abs(at_.y));
        a = line(d - W * 0.5, 0.5) * 0.9 + (1.0 - smoothstep(W * 0.5, W * 0.5 + 1.0, d)) * 0.2;
    } else if (form == 5) { // aim: this one is chosen
        float turn = atan(at_.y, at_.x) + t * 0.6;
        a = line(r - W * 0.72, 0.6) * smoothstep(0.1, 0.2, abs(sin(turn * 2.0)) - 0.15);
    } else {                // home
        float d = abs(at_.x) + abs(at_.y);
        a = line(d - W * 0.55, 0.6) + line(d - W * 0.8, 0.4) * (0.35 + 0.25 * sin(t * 1.6)) + exp(-r * r / (W * W) * 5.0) * 0.35;
        hot = 1.0 - smoothstep(W * 0.2, W * 0.2 + 1.3, d);
    }
    vec3 c = tone(look.x);
    a *= edge; hot *= edge;
    float all = clamp(a + hot, 0.0, 1.0) * look.z * qt_Opacity;
    if (all < 0.004) discard;
    color = vec4(min(c * a + mix(c, vec3(1.0), 0.6) * hot, vec3(1.0)) * look.z * qt_Opacity, all);
}
