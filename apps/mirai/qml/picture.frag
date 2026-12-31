#version 440
// A picture that fills its place, with corners as round as the style has them.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;    // px
    vec2 size;
    vec2 part;       // how much of the picture is seen
};
layout(binding = 1) uniform sampler2D picture;
void main() {
    vec2 q = abs(qt_TexCoord0 - 0.5) * size - size * 0.5 + radius;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    color = texture(picture, (qt_TexCoord0 - 0.5) * part + 0.5) * (1.0 - smoothstep(-0.9, 0.1, d)) * qt_Opacity;
}
