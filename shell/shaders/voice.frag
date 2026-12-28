#version 440
// Wavy rings that move with what is heard.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;
    float level;
    float open;
    float px;
    vec4 colA; vec4 colB;
};
const float TAU = 6.2831853;
void main() {
    vec2 p = qt_TexCoord0 * 2.0 - 1.0;
    float r = length(p), th = atan(p.y, p.x);
    vec3 light = vec3(0.0);
    for (int i = 0; i < 5; ++i) {
        float f = float(i);
        float wave = sin(th * (5.0 + f) + t * (1.1 + f * 0.37)) * 0.5 + sin(th * (9.0 + f * 2.0) - t * (1.7 - f * 0.2)) * 0.3 + sin(th * 3.0 + t * 0.6 + f) * 0.2;
        float R = (0.76 + wave * (0.015 + 0.13 * level) * (1.0 - f * 0.12)) * open;
        float d = abs(r - R);
        light += mix(colA.rgb, colB.rgb, f / 5.0) * ((1.0 - smoothstep(px, px * 2.4, d)) * (0.9 - f * 0.13) + exp(-d / 0.035) * (0.10 + 0.16 * level));
    }
    float a = fract((th + t * 0.12) / TAU);
    float marks = step(fract(a * 120.0), 0.3) * (1.0 - smoothstep(-px, px, abs(r - 0.955 * open) - 0.018)) * 0.45;
    float arc = (step(a, 0.17) + step(0.5, a) * step(a, 0.62)) * (1.0 - smoothstep(-px, px, abs(r - 0.955 * open) - 0.03));
    light += colA.rgb * (marks + arc * 0.9);
    light += colA.rgb * (1.0 - smoothstep(0.0, px * 1.5, abs(r - 0.56 * open))) * 0.35;
    float al = clamp(max(light.r, max(light.g, light.b)), 0.0, 1.0);
    color = vec4(min(light, vec3(1.0)), al) * qt_Opacity;
}
