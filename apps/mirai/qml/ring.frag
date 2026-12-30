#version 440
// A ring of segments that fill up. The last one lights little by little, so
// that the ring moves smoothly.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float value;
    float across;    // px
    float thick;
    float parts;
    float fine;
    vec4 tone;
    vec4 line;
};
const float TAU = 6.2831853;
void main() {
    vec2 q = (qt_TexCoord0 - 0.5) * across;
    float r = across * 0.5 - thick * 2.2, d = abs(length(q) - r), px = 0.6 / fine;
    float at = fract(atan(q.x, -q.y) / TAU + 1.0) * parts;
    float lit = clamp(value * parts - floor(at), 0.0, 1.0);
    float within = (0.35 - abs(fract(at) - 0.5)) / parts * TAU * r; // px inside of its segment
    float seg = smoothstep(-px, px, within);
    float band = seg * (1.0 - smoothstep(thick * 0.5 - px, thick * 0.5 + px, d));
    float glow = lit * smoothstep(-thick, thick, within) * 0.34 * exp(-d * d / (thick * thick * 2.2));
    vec4 c = mix(vec4(line.rgb, 1.0) * line.a, vec4(tone.rgb, 1.0) * tone.a, lit) * band;
    color = (c + vec4(tone.rgb, 0.4) * tone.a * glow * (1.0 - band)) * qt_Opacity;
}
