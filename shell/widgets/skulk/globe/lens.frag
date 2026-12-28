#version 440
// Zoomed in, the widget stays round: a lens with a rim of light.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float close; // 0: the whole ball is in view, no lens yet
    vec2 size;
    vec4 acc;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * size;
    float R = min(size.x, size.y) * 0.5 - 10.0, r = length(p) - R;
    // A wide widget gives a wide lens.
    vec2 q = abs(p) - max(size * 0.5 - 10.0 - R, 0.0);
    r = length(max(q, 0.0)) - R;
    float inside = 1.0 - smoothstep(-1.0, 1.0, r);
    vec4 c = texture(source, qt_TexCoord0);
    float shade = 1.0 - 0.55 * smoothstep(-60.0, 0.0, r);
    vec4 lens = vec4(c.rgb * shade, c.a) * inside;
    float rim = (1.0 - smoothstep(0.4, 1.8, abs(r))) * 0.8 + exp(-abs(r) * 0.28) * 0.28;
    lens = lens * (1.0 - rim * 0.5) + vec4(acc.rgb, 1.0) * rim;
    color = mix(c, lens, close) * qt_Opacity;
}
