#version 440
// Coasts, borders and cables: a ribbon through points that a picture holds
// (apps/crates/skulk-core/data/make.py). Two rows of the mesh, one column for
// each point. Between two lines the ribbon goes on; line.frag leaves that out.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec4 look; // across (px), end of a line, in front, strength
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float lon0; float lat0; float radius; float open;
    float first; float count; // which points
    float wide;               // half the width, px
    float zoom;
    float behind;             // how much shines through the ball
    float t;
    vec2 size;
    vec4 acc; vec4 sec;
};
layout(binding = 1) uniform sampler2D points;
const float PI = 3.14159265;
float number(vec3 c) { return (floor(c.r * 255.0 + 0.5) * 65536.0 + floor(c.g * 255.0 + 0.5) * 256.0 + floor(c.b * 255.0 + 0.5)) / 16777215.0; }
vec3 seen(int i) {
    ivec2 at = ivec2(i % 4096, i / 4096 * 3);
    float dl = number(texelFetch(points, at, 0).rgb) * 2.0 * PI - PI - lon0;
    float la = number(texelFetch(points, at + ivec2(0, 1), 0).rgb) * PI - PI * 0.5;
    float h = sin(dl * 0.5), c = cos(la);
    // This form stays exact when the two places are close: needed far zoomed in.
    return vec3(c * sin(dl), sin(la - lat0) + c * sin(lat0) * 2.0 * h * h, sin(lat0) * sin(la) + cos(lat0) * c * cos(dl));
}
void main() {
    int i = int(first) + int(floor(qt_MultiTexCoord0.x * (count - 1.0) + 0.5)), last = int(first + count) - 1;
    float side = qt_MultiTexCoord0.y * 2.0 - 1.0;
    vec3 kind = texelFetch(points, ivec2(i % 4096, i / 4096 * 3 + 2), 0).rgb;
    vec3 p = seen(i), a = seen(max(i - 1, int(first))), b = seen(min(i + 1, last));
    vec2 v = b.xy - a.xy;
    float len = length(v);
    vec2 n = len > 1e-9 ? vec2(-v.y, v.x) / len : vec2(0.0, 1.0);
    float k = floor(kind.g * 255.0 + 0.5), R = radius * open;
    float strong = k < 0.5 ? 0.75 : k < 1.5 ? 0.42 : k < 2.5 ? 0.24 * smoothstep(1.5, 2.6, zoom) : 0.5;
    look = vec4(side * (wide + 1.0), kind.r, p.z, strong);
    vec2 at = size * 0.5 + vec2(p.x, -p.y) * R + vec2(n.x, -n.y) * side * (wide + 1.0);
    gl_Position = qt_Matrix * vec4(at, 0.0, 1.0);
}
