#version 440
// Thin polarised rim, reflected light and a fine raster on large emblems.
// Samples are premultiplied. Preserve the source's silhouette and colour cues.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 face;
    vec4 accent;
    vec4 second;
    vec4 tint;
    float mono;
    float circle;
    float line;
    float glow;
    float grid;
    float rim;
    float lit;
    float amount;    // 0 to 1: how much of all this there is, from plain to projected
};
layout(binding = 1) uniform sampler2D artwork;

float mask(vec2 uv) {
    vec2 edge = min(uv, 1.0 - uv);
    if (circle > 0.5) {
        float r = length(uv - 0.5);
        return 1.0 - smoothstep(0.5 - 1.0 / min(face.x, face.y), 0.5, r);
    }
    return step(0.0, min(edge.x, edge.y));
}
float density(vec2 uv, vec2 step_) {
    vec2 a = uv + vec2(step_.x, 0.0), b = uv - vec2(step_.x, 0.0);
    vec2 c = uv + vec2(0.0, step_.y), d = uv - vec2(0.0, step_.y);
    return 0.25 * (texture(artwork, a, 1.0).a * mask(a) + texture(artwork, b, 1.0).a * mask(b)
                 + texture(artwork, c, 1.0).a * mask(c) + texture(artwork, d, 1.0).a * mask(d));
}
void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * size;
    vec2 uv = p / face + 0.5;
    vec4 tex = texture(artwork, uv) * mask(uv);
    if (mono > 0.0) {
        float value = dot(tex.rgb, vec3(0.2126, 0.7152, 0.0722));
        tex.rgb = mix(tex.rgb, tint.rgb * (0.36 * tex.a + 0.64 * value), mono);
    }
    if (line <= 0.0 || amount <= 0.0) {
        color = tex * qt_Opacity;
        return;
    }
    float near_ = density(uv, rim / face);
    float far_ = density(uv, 2.7 / face);
    vec3 light = mix(second.rgb, accent.rgb, clamp(1.0 - uv.y, 0.0, 1.0));
    float scan = 0.5 + 0.5 * cos(p.y * 2.094395);
    float strength = smoothstep(18.0, 48.0, min(face.x, face.y));
    vec3 faceColor = mix(tex.rgb, light * tex.a, (0.13 + 0.08 * lit) * amount);
    faceColor *= 1.0 - 0.12 * scan * grid * strength * amount;
    vec3 white = mix(light, vec3(1.0), 0.42);
    faceColor += white * max(0.0, tex.a - near_) * line * amount * (0.72 + 0.36 * lit);
    float halo = min(0.85, (0.42 * near_ + 0.28 * far_) * glow * amount * (0.78 + 0.42 * lit)) * (1.0 - tex.a);
    color = vec4(min(faceColor, vec3(tex.a)) + light * halo, tex.a + halo) * qt_Opacity;
}
