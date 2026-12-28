#version 440
layout(location = 0) in vec4 way;
layout(location = 1) in vec4 look;
layout(location = 0) out vec4 color;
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
float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
void main() {
    // Between two lines the strip goes on; that is not part of the drawing.
    if (mod(floor(way.w), 2.0) > 0.5 || look.w <= 0.0) discard;
    float s = clamp(way.x, 0.0, 1.0), len = way.z;
    float d = length(vec2((way.x - s) * len, way.y));
    vec3 c = mix(weak.rgb, tone.rgb, smoothstep(0.2, 0.5, look.x));
    float a = ((1.0 - smoothstep(0.4, 1.3, d)) * 0.9 + exp(-d * 0.75) * 0.22) * look.x * look.y;
    // The knots.
    float knot = min(s, 1.0 - s) * len;
    a = max(a, (1.0 - smoothstep(1.2, 2.2, length(vec2(knot, d)))) * 0.7 * look.y * max(look.x, 0.35));
    // The point that draws it; later, points that wander about.
    float run = t * (0.5 + 0.3 * hash(look.z)) + hash(look.z + 0.5);
    float on = look.w < 1.0 ? 1.0 : step(hash(look.z + floor(run) * 7.3), sparks);
    float at = look.w < 1.0 ? 1.0 : fract(run);
    float r = length(vec2((way.x - at) * len, way.y));
    float light = on * (exp(-r * r / 3.0) + 0.45 * exp(-r * 0.7));
    vec3 rgb = c * a + mix(tone.rgb, vec3(1.0), 0.8) * light;
    color = vec4(min(rgb, vec3(1.0)), clamp(a + light, 0.0, 1.0)) * qt_Opacity;
}
