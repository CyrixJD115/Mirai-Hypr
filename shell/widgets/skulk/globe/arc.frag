#version 440
layout(location = 0) in vec4 way;
layout(location = 1) in vec4 look;
layout(location = 2) in vec4 when;
layout(location = 0) out vec4 color;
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
vec3 tone(float k) {
    int i = int(k + 0.5);
    return i == 0 ? c0.rgb : i == 1 ? c1.rgb : i == 2 ? c2.rgb : i == 3 ? c3.rgb : i == 4 ? c4.rgb : i == 5 ? c5.rgb : i == 6 ? c6.rgb : c7.rgb;
}
// Points of light with a tail, `gap` pixels apart, that run towards f = 1.
float run(float f, float len, float gap, float speed, float own) {
    float many = max(1.0, floor(len / gap)), at = fract(f * many - t * speed / gap + own);
    float d = (1.0 - at) * len / many; // behind the head
    return exp(-d / 13.0) * smoothstep(0.0, 1.5, d);
}
void main() {
    float d = abs(way.y), len = max(way.z, 1.0), f = way.x;
    float hair = 1.0 - smoothstep(0.35, 1.25, d), glow = exp(-d * 0.95);
    vec3 c = tone(look.x);
    float a, hot = 0.0;
    if (when.y > 0.0) {
        // A single ping: it takes as long as it really took, twenty times slower.
        float head = when.x / when.y, gone = max(0.0, when.x - when.y);
        if (head < 0.0 || gone > 1.2) discard;
        float back = (head - f) * len;
        a = back < 0.0 ? 0.0 : (0.05 + 0.6 * exp(-back / 60.0)) * hair + 0.35 * exp(-back / 16.0) * glow;
        hot = back < 0.0 ? 0.0 : exp(-back / 5.0) * hair;
        a *= exp(-gone * 3.0) * look.y;
    } else {
        float base = 0.10 + 0.32 * look.y;
        a = base * hair + base * 0.3 * glow;
        // Down runs home (home is at f = 0), up runs away; more bytes, more and faster lights.
        float down = look.z > 0.0 ? run(1.0 - f, len, mix(190.0, 34.0, look.z), mix(45.0, 210.0, look.z), when.z) * (0.45 + look.z) : 0.0;
        float up = look.w > 0.0 ? run(f, len, mix(190.0, 34.0, look.w), mix(45.0, 210.0, look.w), when.z + 0.37) * (0.45 + look.w) : 0.0;
        hot = min(1.0, down + up) * (hair + 0.45 * glow);
        a += when.w * (0.45 * hair + 0.3 * glow);
    }
    // Soft where it dips behind the ball.
    float seen = 1.0 - smoothstep(0.0, 0.6, way.w);
    vec3 rgb = c * a + mix(c, vec3(1.0), 0.65) * hot;
    float all = clamp(a + hot, 0.0, 1.0) * seen * qt_Opacity;
    if (all < 0.004) discard;
    color = vec4(min(rgb, vec3(1.0)) * seen * qt_Opacity, all);
}
