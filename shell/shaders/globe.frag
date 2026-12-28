#version 440
// The earth as points of light, brighter where it is day right now.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float turn;     // the longitude in the middle, radians
    float tip;      // and the latitude
    float open;
    float px;
    vec2 sun;       // where it stands overhead: longitude, latitude
    vec4 colA; vec4 colB;
};
layout(binding = 1) uniform sampler2D land;
const float PI = 3.14159265;
// Longitude and latitude of a point of the ball.
vec2 place(vec3 q) {
    float c = cos(tip), s = sin(tip);
    q = vec3(q.x, q.y * c + q.z * s, q.z * c - q.y * s);
    return vec2(atan(q.x, q.z) + turn, asin(clamp(q.y, -1.0, 1.0)));
}
float dots(vec2 at, float bow, out vec2 mid) {
    float step_ = PI / 72.0;
    float row = (floor(at.y / step_) + 0.5) * step_;
    float n = max(4.0, floor(144.0 * cos(row)));
    float lon = (floor(fract(at.x / (2.0 * PI)) * n) + 0.5) / n;
    mid = vec2(lon * 2.0 * PI, row);
    float there = texture(land, vec2(fract(lon + 0.5), 0.5 - row / PI)).r;
    vec2 d = vec2((fract(at.x / (2.0 * PI)) - lon) * 2.0 * PI * cos(row), at.y - row);
    return step(0.45, there) * (1.0 - smoothstep(0.009, 0.009 + px * 1.6 / max(bow, 0.25), length(d)));
}
float day(vec2 at) { return smoothstep(-0.12, 0.2, sin(at.y) * sin(sun.y) + cos(at.y) * cos(sun.y) * cos(at.x - sun.x)); }
void main() {
    vec2 p = (qt_TexCoord0 * 2.0 - 1.0) * vec2(1.0, -1.0) / (0.86 * max(open, 0.001));
    float r = length(p);
    vec3 light = vec3(0.0);
    if (r < 1.0) {
        float z = sqrt(1.0 - r * r);
        vec2 mid;
        vec2 here = place(vec3(p, z));
        float f = dots(here, z, mid) ;
        float d = day(mid);
        light += mix(colB.rgb * 0.55, mix(colA.rgb, vec3(1.0), 0.35 * d), 0.25 + 0.75 * d) * f;
        vec2 there = place(vec3(p, -z));
        light += colB.rgb * dots(there, z, mid) * 0.16; // seen through
        vec2 g = abs(fract(here / (PI / 6.0)) - 0.5);
        float w = px / max(z, 0.2);
        float net = 1.0 - min(smoothstep(0.0, w * 3.0, 0.5 - g.x) + step(1.45, abs(here.y)), smoothstep(0.0, w * 3.0, 0.5 - g.y));
        light += colA.rgb * clamp(net, 0.0, 1.0) * 0.13;
        light += colA.rgb * pow(1.0 - z, 3.0) * 0.28;
        light += colA.rgb * day(here) * 0.035;
    }
    light += colA.rgb * (1.0 - smoothstep(0.0, px * 2.0, abs(r - 1.0))) * 0.8;
    light += colA.rgb * exp(-max(r - 1.0, 0.0) / 0.035) * step(1.0, r) * 0.25;
    float a = clamp(max(light.r, max(light.g, light.b)), 0.0, 1.0);
    if (r < 1.0) a = max(a, 0.25 * open);
    color = vec4(min(light, vec3(1.0)), a) * qt_Opacity;
}
