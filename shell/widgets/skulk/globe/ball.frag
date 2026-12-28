#version 440
// The earth: land and sea, day and night, the lights of the cities, and the
// weather of this hour. Seen from far away, so that nothing is distorted.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float lon0; float lat0; // the place in the middle, radians
    float radius;           // of the ball, pixels
    float open;             // it grows out of nothing
    float t;
    float night; float clouds; float rain; float aurora; float dots;
    float covered;          // pieces of a real map lie on top
    vec2 size;
    vec2 sun;               // the place it stands above
    vec4 acc; vec4 sec; vec4 warm; vec4 bad; vec4 ink;
};
layout(binding = 1) uniform sampler2D base; // red: land, green: country, blue: lights
layout(binding = 2) uniform sampler2D sky;  // red: clouds, green: rain, blue: aurora
layout(binding = 3) uniform sampler2D tint; // for each country, red: cut off, green: how much we talk to it
const float PI = 3.14159265;

float lattice(vec2 at, float bow) {
    float cell = PI / 90.0, row = (floor(at.y / cell) + 0.5) * cell;
    float n = max(4.0, floor(180.0 * cos(row))), lon = fract(at.x / (2.0 * PI));
    float mid = (floor(lon * n) + 0.5) / n;
    float land = textureLod(base, vec2(fract(mid + 0.5), 0.5 - row / PI), 0.0).r;
    vec2 d = vec2((lon - mid) * 2.0 * PI * cos(row), at.y - row);
    float px = 1.0 / radius;
    return step(0.45, land) * (1.0 - smoothstep(0.0075, 0.0075 + px * 1.6 / max(bow, 0.25), length(d)));
}
void main() {
    float R = radius * max(open, 0.001);
    vec2 p = (qt_TexCoord0 - 0.5) * size * vec2(1.0, -1.0) / R;
    float r = length(p), px = 1.0 / R;
    vec3 c = vec3(0.0);
    float a = 0.0;
    if (r < 1.0) {
        float z = sqrt(1.0 - r * r), cl = cos(lat0), sl = sin(lat0);
        float up = p.y * cl + z * sl;
        vec2 at = vec2(lon0 + atan(p.x, z * cl - p.y * sl), asin(clamp(up, -1.0, 1.0)));
        vec2 uv = vec2(fract(at.x / (2.0 * PI) + 0.5), 0.5 - at.y / PI);
        vec3 b = textureLod(base, uv, 0.0).rgb;
        ivec2 full = textureSize(base, 0);
        int land = int(texelFetch(base, ivec2(uv * vec2(full)) % full, 0).g * 255.0 + 0.5);
        float high = sin(at.y) * sin(sun.y) + cos(at.y) * cos(sun.y) * cos(at.x - sun.x);
        float day = smoothstep(-0.12, 0.22, high);
        // Sea, then land; a little brighter where it is day.
        c = ink.rgb + acc.rgb * (0.018 + 0.03 * day);
        c = mix(c, ink.rgb * 0.7 + mix(sec.rgb, acc.rgb, 0.6) * (0.07 + 0.10 * day), b.r);
        if (dots > 0.0) c += mix(sec.rgb * 0.5, mix(acc.rgb, vec3(1.0), 0.15), day) * lattice(at, z) * dots * (0.26 + 0.10 * day);
        c += mix(warm.rgb, vec3(1.0, 0.95, 0.85), b.b * 0.5) * b.b * (1.0 - day) * night * 1.1 * (1.0 - 0.6 * covered);
        if (land > 0) {
            vec3 k = texelFetch(tint, ivec2(land, 0), 0).rgb;
            c += acc.rgb * k.g * 0.20 * b.r;
            float hatch = smoothstep(0.35, 0.65, abs(fract((p.x + p.y) * R / 9.0) - 0.5) * 2.0);
            c = mix(c, bad.rgb, k.r * b.r * (0.18 + 0.35 * hatch) * (0.75 + 0.25 * sin(t * 2.4)));
        }
        // Close up only the ground of the map is left: its pieces come on top.
        c = mix(c, ink.rgb * 0.85 + acc.rgb * 0.03, covered * smoothstep(1500.0, 4000.0, radius));
        vec2 g = abs(fract(at / (PI / 12.0)) - 0.5);
        float w = px / max(z, 0.2);
        float net = max((1.0 - smoothstep(0.0, w * 7.0 / max(cos(at.y), 0.05), 0.5 - g.x)) * step(abs(at.y), 1.32), 1.0 - smoothstep(0.0, w * 7.0, 0.5 - g.y));
        c += acc.rgb * net * 0.055 * (1.0 - covered);
        vec3 s = textureLod(sky, uv, 0.0).rgb;
        float cloud = smoothstep(0.18, 0.95, s.r) * clouds * (1.0 - covered);
        c = mix(c, mix(sec.rgb * 0.35, vec3(0.72, 0.80, 0.88), day) * (0.35 + 0.65 * day), cloud * 0.36);
        vec3 wet = s.g < 0.55 ? mix(acc.rgb, vec3(0.35, 0.65, 1.0), 0.6) : mix(vec3(1.0, 0.8, 0.3), vec3(1.0, 0.25, 0.3), smoothstep(0.65, 1.0, s.g));
        c = mix(c, wet, smoothstep(0.08, 0.3, s.g) * rain * 0.75);
        // Curtains that slowly drift; where they are and how strong is NOAA's.
        float veil = 0.75 + 0.25 * sin(at.x * 34.0 + t * 0.5 + 3.0 * sin(at.x * 9.0 - t * 0.21));
        c += mix(vec3(0.25, 1.0, 0.55), vec3(0.65, 0.35, 1.0), smoothstep(0.35, 0.9, s.b)) * smoothstep(0.02, 0.5, s.b) * veil * aurora * (1.0 - 0.75 * day) * 0.85;
        float edge = pow(1.0 - z, 3.0);
        c += acc.rgb * edge * (0.12 + 0.3 * day);
        a = 0.94;
    }
    float rim = (1.0 - smoothstep(0.0, px * 1.6, abs(r - 1.0))) * 0.55;
    float air = r >= 1.0 ? exp(-(r - 1.0) * max(28.0, 28.0 * radius / 900.0)) * 0.22 : 0.0;
    c += acc.rgb * (rim + air);
    a = max(a, clamp(rim + air, 0.0, 1.0));
    color = vec4(min(c, vec3(1.0)), a) * qt_Opacity * min(1.0, open * 3.0);
}
