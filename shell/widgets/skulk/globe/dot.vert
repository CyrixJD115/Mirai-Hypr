#version 440
// Places: four columns of the mesh for each, one column of the picture `dots`.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec4 at_;  // from its middle (px), half its size, age
layout(location = 1) out vec4 look; // tone, form, strength, life (s)
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float lon0; float lat0; float radius; float open;
    float n; float t;
    vec2 size;
    vec4 c0; vec4 c1; vec4 c2; vec4 c3; vec4 c4; vec4 c5; vec4 c6; vec4 c7;
};
layout(binding = 1) uniform sampler2D dots;
const float PI = 3.14159265;
vec3 bytes(int x, int y) { return floor(texelFetch(dots, ivec2(x, y), 0).rgb * 255.0 + 0.5); }
float number(vec3 b) { return b.r * 65536.0 + b.g * 256.0 + b.b; }
void main() {
    float col = floor(qt_MultiTexCoord0.x * (n * 4.0 - 1.0) + 0.5);
    int i = int(col) / 4, k = int(col) % 4;
    float dl = number(bytes(i, 0)) / 16777215.0 * 2.0 * PI - PI - lon0, la = number(bytes(i, 1)) / 16777215.0 * PI - PI * 0.5;
    float h = sin(dl * 0.5), c = cos(la);
    vec3 p = vec3(c * sin(dl), sin(la - lat0) + c * sin(lat0) * 2.0 * h * h, sin(lat0) * sin(la) + cos(lat0) * c * cos(dl));
    vec3 l = bytes(i, 2), m = bytes(i, 4);
    float age = t - number(bytes(i, 3)) / 100.0, life = m.r / 10.0;
    bool show = p.z > 0.0 && (life <= 0.0 || (age >= 0.0 && age < life));
    float W = show ? l.g : 0.0;
    vec2 side = vec2(k < 2 ? -1.0 : 1.0, (k == 0 || k == 3) ? 0.0 : qt_MultiTexCoord0.y * 2.0 - 1.0);
    at_ = vec4(side * W, max(W, 0.001), age);
    look = vec4(l.r, m.g, l.b / 255.0 * smoothstep(0.0, 0.15, p.z), life);
    gl_Position = qt_Matrix * vec4(size * 0.5 + vec2(p.x, -p.y) * radius * open + side * W, 0.0, 1.0);
}
