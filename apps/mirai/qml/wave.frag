#version 440
// What the window looked like, outside of a circle that grows, and the light at
// its edge. Just before it goes, the old is drawn towards the edge.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float edge;      // how bright
    float pull;      // px
    vec2 size;
    vec2 origin;
    vec4 accent;
};
layout(binding = 1) uniform sampler2D before;
void main() {
    vec2 p = qt_TexCoord0 * size, d = p - origin;
    float from = length(d), far = from - radius, off = abs(far);
    float still = smoothstep(-0.7, 0.7, far);
    vec4 was = texture(before, (p + d / max(from, 1.0) * pull * exp(-off / 16.0)) / size);
    vec3 glow = accent.rgb * edge * (exp(-off / 5.0) + 0.35 * exp(-off / 60.0));
    color = vec4(was.rgb * still + glow, was.a * still) * qt_Opacity;
}
