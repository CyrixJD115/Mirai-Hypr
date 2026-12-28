#version 440
// Connections: each is a bow over the ball between two places. One column of
// the picture `arcs` for each, see Globe.qml.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec4 way;  // along, across (px), length (px), hidden
layout(location = 1) out vec4 look; // kind, strength, down, up
layout(location = 2) out vec4 when; // age (s), slowness, own number, chosen
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float lon0; float lat0; float radius; float open;
    float n; float steps;
    float zoom;
    float t;
    vec2 size;
    vec4 c0; vec4 c1; vec4 c2; vec4 c3; vec4 c4; vec4 c5; vec4 c6; vec4 c7;
};
layout(binding = 1) uniform sampler2D arcs;
const float PI = 3.14159265;
vec3 bytes(int x, int y) { return floor(texelFetch(arcs, ivec2(x, y), 0).rgb * 255.0 + 0.5); }
float number(vec3 b) { return b.r * 65536.0 + b.g * 256.0 + b.b; }
vec3 place(int x, int y) {
    float lo = number(bytes(x, y)) / 16777215.0 * 2.0 * PI - PI - lon0, la = number(bytes(x, y + 1)) / 16777215.0 * PI - PI * 0.5;
    float c = cos(la);
    return vec3(c * sin(lo), sin(la), c * cos(lo));
}
vec3 turned(vec3 p) { float c = cos(lat0), s = sin(lat0); return vec3(p.x, p.y * c - p.z * s, p.z * c + p.y * s); }
vec3 on(vec3 a, vec3 b, float w, float f, float lift) {
    vec3 p = w < 0.0005 ? mix(a, b, f) : (a * sin((1.0 - f) * w) + b * sin(f * w)) / sin(w);
    return turned(p) * (1.0 + lift * sin(f * PI));
}
void main() {
    float col = floor(qt_MultiTexCoord0.x * (n * (steps + 1.0) - 1.0) + 0.5);
    int i = int(col / (steps + 1.0) + 0.0001);
    float k = col - float(i) * (steps + 1.0), f = clamp((k - 1.0) / (steps - 2.0), 0.0, 1.0);
    vec3 a = place(i, 0), b = place(i, 2), l = bytes(i, 4), r = bytes(i, 5), w = bytes(i, 7);
    float bow = acos(clamp(dot(a, b), -0.99999, 1.0));
    float lift = clamp(0.03 + bow * 0.17, 0.03, 0.42) / pow(max(zoom, 1.0), 0.75);
    vec3 p = on(a, b, bow, f, lift), q = on(a, b, bow, f + 0.01, lift), o = on(a, b, bow, f - 0.01, lift);
    vec2 v = q.xy - o.xy;
    float len = max(length(v), 1e-6);
    // The first and last column have no width: that ties the bows together unseen.
    float side = (l.g < 0.5 || k < 0.5 || k > steps - 0.5) ? 0.0 : qt_MultiTexCoord0.y * 2.0 - 1.0;
    const float W = 5.0;
    way = vec4(f, side * W, bow * radius, p.z < 0.0 && dot(p.xy, p.xy) < 1.0 ? 1.0 : 0.0);
    look = vec4(l.r, l.g / 255.0, r.r / 255.0, r.g / 255.0);
    when = vec4(t - number(bytes(i, 6)) / 100.0, w.r / 10.0, r.b / 255.0, l.b / 255.0);
    vec2 at = size * 0.5 + vec2(p.x, -p.y) * radius * open + vec2(-v.y, -v.x) / len * side * W;
    gl_Position = qt_Matrix * vec4(at, 0.0, 1.0);
}
