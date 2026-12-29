#version 440
// Write an item out of data, or break it up again. Cells switch on behind a
// scan line, coarse at first and then sharp, with loose bits ahead of it.
// Samples are premultiplied. progress is how much of the item exists.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec4 accent;
    vec4 second;
    float progress;
    float time;
    float cell;
    float seed;
    float along;
    float erase;
};
layout(binding = 1) uniform sampler2D source;

float hash(vec2 p) {
    p = fract(p * vec2(0.12334, 0.45621) + 0.137);
    p += dot(p, p.yx + 19.19);
    return fract((p.x + p.y) * p.x * 7.31);
}
void main() {
    vec2 px = qt_TexCoord0 * size;
    vec2 id = floor(px / cell);
    vec2 middle = (id + 0.5) * cell / size;
    vec2 inside = fract(px / cell);
    float tick = floor(time / 55.0);
    float h = hash(id + seed);
    float when = (along > 0.5 ? middle.x : 1.0 - middle.y) * 0.66 + h * 0.2;
    float k = clamp((progress - when) / 0.14, 0.0, 1.0);
    float hot = 4.0 * k * (1.0 - k);
    float begun = smoothstep(0.0, 0.05, progress);

    // Cells sharpen as they settle. Erasing also tears them sideways.
    float grain = max(1.0, cell * (1.0 - k));
    vec2 at = k < 1.0 ? (floor(px / grain) + 0.5) * grain : px;
    float tear = step(0.55, hash(vec2(id.y + seed, tick))) * (hash(vec2(tick, id.y)) - 0.5);
    at.x += tear * (1.0 - k) * step(0.001, k) * cell * mix(1.2, 5.0, erase);
    vec4 tex = texture(source, clamp(at / size, 0.0, 1.0));
    vec4 here = texture(source, middle);
    float solid = max(tex.a, here.a);

    vec3 light = mix(accent.rgb, second.rgb, h);
    vec4 result = tex * smoothstep(0.0, 0.65, k);
    // A gap between cells while they are still being placed.
    float gap = step(1.2 / cell, inside.x) * step(1.2 / cell, inside.y);
    float flash = hot * (0.16 + 0.69 * solid) * gap;
    result = mix(result, vec4(mix(light, vec3(1.0), 0.35 * hot), 1.0), flash);

    // The plan of what is coming, in raster lines.
    float raster = 0.45 + 0.55 * step(0.5, fract(px.y / 3.0));
    vec4 plan = texture(source, qt_TexCoord0);
    result += vec4(light * plan.a, plan.a) * 0.16 * raster * (1.0 - k) * begun * (1.0 - result.a);

    // Zeros and ones waiting ahead of the line.
    float ahead = when - progress;
    if (ahead > -0.02 && ahead < 0.34) {
        float draw = hash(id * 1.7 + tick + seed);
        vec2 c = abs(inside - 0.5);
        float one = step(c.x, 0.11) * step(c.y, 0.34);
        float ring = max(c.x * 1.35, c.y);
        float zero = step(ring, 0.36) * step(0.20, ring);
        float bit = mix(one, zero, step(0.86, draw)) * step(0.72, draw);
        float a = bit * (1.0 - max(0.0, ahead) / 0.34) * 0.8 * begun * (0.35 + 0.65 * step(0.01, solid));
        result = mix(result, vec4(light, 1.0), a);
    }

    // The line itself, with a soft trail.
    float extent = along > 0.5 ? size.x : size.y;
    float place = along > 0.5 ? qt_TexCoord0.x : 1.0 - qt_TexCoord0.y;
    float away = (progress * 1.22 - 0.06 - place) * extent;
    float line = exp(-away * away / 2.2) + (away > 0.0 ? 0.22 * exp(-away / 11.0) : 0.0);
    float shine = line * begun * (1.0 - smoothstep(0.86, 0.98, progress)) * 0.85;
    result = mix(result, vec4(mix(light, vec3(1.0), 0.45 * line), 1.0), clamp(shine, 0.0, 1.0));
    color = result * qt_Opacity;
}
