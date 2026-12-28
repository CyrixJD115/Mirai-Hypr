#version 440
// One strip of quads: two columns of the mesh for each line of the figure.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec4 way;    // along (0 to 1), across (px), length (px), column
layout(location = 1) out vec4 look;   // strength, front or back, number, drawn part
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float edges;
    float built;    // how much of it has been drawn
    float t;
    float turn;
    float lean;
    float level;    // lit from below up to here; under 0: each part by its own
    float sparks;   // part of the lines with a point on its way
    vec2 size;
    mat4 parts;
    vec4 tone; vec4 weak;
};
layout(binding = 1) uniform sampler2D figure;
vec3 point(int i, int row) {
    vec3 hi = texelFetch(figure, ivec2(i, row), 0).rgb, lo = texelFetch(figure, ivec2(i, row + 1), 0).rgb;
    return (hi * 65280.0 + lo * 255.0) / 65535.0 * 3.0 - 1.5;
}
vec3 flat_(vec3 p) {
    float c = cos(turn), s = sin(turn), k = min(size.x / 2.7, size.y / 2.5);
    p = vec3(p.x * c + p.z * s, p.y, p.z * c - p.x * s);
    c = cos(lean); s = sin(lean);
    p = vec3(p.x, p.y * c - p.z * s, p.z * c + p.y * s);
    k *= 3.6 / (3.6 - p.z);
    return vec3(size.x * 0.5 + p.x * k, size.y * 0.52 - p.y * k, p.z);
}
void main() {
    float col = floor(qt_MultiTexCoord0.x * (edges * 2.0 - 1.0) + 0.5);
    int i = int(col) / 2;
    float end = mod(col, 2.0), side = qt_MultiTexCoord0.y * 2.0 - 1.0;
    float o = clamp((built - float(i) / edges * 0.72) / 0.28, 0.0, 1.0);
    vec3 pa = point(i, 0), pb = point(i, 2);
    vec3 a = flat_(pa), b = flat_(pb);
    b = mix(a, b, max(o, 0.0001));
    vec2 v = b.xy - a.xy;
    float len = max(length(v), 0.001);
    vec2 u = v / len, n = vec2(-u.y, u.x);
    const float W = 6.0;
    vec2 at = (end < 0.5 ? a.xy - u * W : b.xy + u * W) + n * side * W;
    way = vec4(end < 0.5 ? -W / len : 1.0 + W / len, side * W, len, col);
    int part = int(texelFetch(figure, ivec2(i, 4), 0).r * 255.0 + 0.5);
    float lit = level >= 0.0 ? ((pa.y + pb.y) * 0.5 + 1.12) / 2.32 <= level ? 0.9 : 0.16 : parts[part / 4][part % 4];
    look = vec4(lit, a.z + b.z > -0.5 ? 1.0 : 0.55, float(i), o);
    gl_Position = qt_Matrix * vec4(at, 0.0, 1.0);
}
