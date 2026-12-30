#version 440
// Den's backdrop at rest: two clouds of light and a lattice of dots, lit near
// the pointer. A new theme spreads from a corner. It has no clock of its own.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float wipe;      // how far the new theme has come, px
    float edge;      // how bright its edge is
    float near;      // how much the pointer lights
    vec2 size;
    vec2 pointer;
    vec4 oldInk; vec4 oldBg; vec4 oldAccent; vec4 oldSecond; vec4 oldLine;
    vec4 ink; vec4 bg; vec4 accent; vec4 second; vec4 line;
};
float hash(vec2 p) {
    vec2 q = fract(p * vec2(123.34, 456.21));
    q += dot(q, q + 45.32);
    return fract(q.x * q.y);
}
void main() {
    vec2 p = qt_TexCoord0 * size;
    float far = length(p) - wipe;
    float is = step(far, 0.0);
    vec3 a = mix(oldAccent.rgb, accent.rgb, is), s = mix(oldSecond.rgb, second.rgb, is), l = mix(oldLine.rgb, line.rgb, is);
    vec3 c = mix(mix(oldInk.rgb, ink.rgb, is), mix(oldBg.rgb, bg.rgb, is), smoothstep(0.0, 1.0, qt_TexCoord0.y));
    vec2 one = p - size * vec2(0.24, 0.98), two = p - size * vec2(0.93, 0.10);
    float reach = 0.42 * size.x;
    c += s * 0.085 * exp(-dot(one, one) / (reach * reach) * 3.0);
    c += a * 0.070 * exp(-dot(two, two) / (reach * reach) * 3.4);
    float dots = 1.0 - smoothstep(0.55, 1.25, length((fract(p / 26.0) - 0.5) * 26.0));
    vec2 to = p - pointer;
    float light = near * exp(-dot(to, to) / 16000.0);
    c += dots * (l * 0.42 + a * 0.75 * light) + a * 0.035 * light;
    c += accent.rgb * edge * (exp(-abs(far) / 5.0) + 0.35 * exp(-abs(far) / 60.0));
    c += (hash(p) - 0.5) / 160.0; // hides steps in the dark gradients
    color = vec4(c, 1.0) * qt_Opacity;
}
