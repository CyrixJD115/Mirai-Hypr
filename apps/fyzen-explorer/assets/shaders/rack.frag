#version 440
// One wall of a rack. Folders show a slot for every item inside, as wide as
// the item is big. Files show their own bytes. The values come in two
// matrices of sixteen, so no texture is needed.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec4 tone;
    vec4 light;
    mat4 low;
    mat4 high;
    float slots;   // slots of a folder, 0 for a file, -1 for nothing
    float lines;   // lines of cells that a file shows
    float rows;    // rows of bytes that were read
    float power;   // 0 is off, 1 is lit up to the roof
    float seed;
    float lit;
    float shade;
    float gaze;   // the pointer is on it
    vec2 pointer;
    vec2 origin;   // where the ring of a click began
    float ring;
    float front;   // stands before the others, so less shines through
};
float hash(vec2 p) {
    p = fract(p * vec2(0.12334, 0.45621) + 0.137);
    p += dot(p, p.yx + 19.19);
    return fract((p.x + p.y) * p.x * 7.31);
}
// Constant indices only, for old drivers.
float pick(float n) {
    float at = mod(n, 16.0), c = mod(at, 4.0), r = floor(at / 4.0);
    vec4 part = vec4(0.0);
    for (int i = 0; i < 4; i++)
        if (abs(c - float(i)) < 0.5) part = n < 15.5 ? low[i] : high[i];
    return r < 0.5 ? part.x : r < 1.5 ? part.y : r < 2.5 ? part.z : part.w;
}
void main() {
    vec2 px = qt_TexCoord0 * size;
    vec2 w = max(fwidth(px), vec2(0.0001));
    vec2 rim = min(px, size - px);
    float edge = 1.0 - min(smoothstep(0.6 * w.x, 1.8 * w.x, rim.x), smoothstep(0.6 * w.y, 1.8 * w.y, rim.y));
    float outside = min(smoothstep(0.0, w.x, rim.x), smoothstep(0.0, w.y, rim.y));
    float rise = 1.0 - qt_TexCoord0.y;
    float body = mix(0.08, 0.24, rise * rise);
    float sharp = 1.0 - smoothstep(1.0, 3.2, max(w.x, w.y));
    vec2 inner = px - vec2(7.0, 6.0);
    vec2 room = size - vec2(14.0, 12.0);
    bool within = inner.x > 0.0 && inner.y > 0.0 && inner.x < room.x && inner.y < room.y;
    float cells = 0.0, mixed = 0.35, hot = 0.0;
    // Lit from the floor up, with a bright line at the front of it.
    float on = smoothstep(0.0, 0.06, power * 1.1 - rise);
    float start = exp(-abs(power * 1.1 - rise) * 26.0) * step(0.001, power) * step(power, 0.999);
    // Mounting rails with holes, on both sides.
    if (rim.x < 6.0 && rim.x > 2.0) body += 0.20 * step(3.0, mod(px.y, 9.0)) * sharp * step(rim.x, 4.6);

    if (within && slots > 0.5) {
        float tall = room.y / slots, at = floor(inner.y / tall);
        float y = fract(inner.y / tall) * tall;
        float value = pick(at);
        float dir = step(0.95, value) * step(value, 1.95), more = step(2.5, value);
        float wide = more > 0.5 ? 1.0 : 0.26 + 0.70 * clamp(value - dir, 0.0, 0.9) / 0.9;
        float slab = step(y, max(1.0, tall * 0.64));
        // The empty part of a slot stays visible, so racks look like racks.
        cells = slab * mix(0.07, dir > 0.5 ? 0.62 : 0.40, step(inner.x, room.x * wide) * on);
        cells += slab * step(inner.x, 4.5) * 0.35 * on;
        float lamp = step(room.x - 5.0, inner.x) * step(inner.x, room.x - 1.5) * step(1.0, y) * step(y, 3.6);
        cells = max(cells, slab * lamp * on * (0.55 + 0.45 * step(0.4, hash(vec2(at, seed)))));
        if (more > 0.5) cells = slab * step(3.0, mod(inner.x, 6.0)) * 0.4 * on;
        mixed = dir > 0.5 ? 0.18 : 0.75;
    } else if (within && slots > -0.5 && lines > 0.5) {
        vec2 grid = vec2(room.x / 8.0, room.y / lines);
        vec2 id = floor(inner / grid), f = fract(inner / grid) * grid;
        float row = rows >= lines ? floor((id.y + 0.5) * rows / lines) : id.y;
        float value = 0.0;
        if (row < rows) value = mod(floor(pick(row) / pow(8.0, id.x) + 0.0001), 8.0);
        vec2 middle = (id + 0.5) * grid;
        float far = length(middle - (pointer - vec2(7.0, 6.0)));
        hot = gaze * exp(-far * far / 420.0);
        float gone = length(middle - (origin - vec2(7.0, 6.0)));
        hot += (1.0 - ring) * step(0.001, ring) * exp(-pow((gone - ring * 190.0) / 13.0, 2.0));
        float gap = mix(3.0, 1.2, clamp(hot, 0.0, 1.0));
        float open = step(f.x, grid.x - gap) * step(f.y, grid.y - gap - 0.4);
        cells = open * mix(0.07, 0.12 + 0.88 * value / 7.0, step(0.5, value) * on);
        cells = min(1.0, cells + open * hot * 0.55 * step(0.5, value));
        mixed = 0.30 + 0.5 * value / 7.0;
    }
    cells = min(1.0, cells + start * 0.5);
    cells *= mix(0.6, 1.0, sharp);
    float a = body + cells * (0.62 + 0.38 * rise);
    vec3 rgb = mix(tone.rgb, light.rgb, clamp(cells * mixed + 0.18 * rise, 0.0, 1.0));
    a = mix(a, max(a, 0.62 + 0.25 * rise), lit);
    a = max(a, edge * (0.55 + 0.45 * rise + 0.3 * lit));
    // Chosen racks are bright all over, so their lights turn dark.
    float dim = clamp(lit * 1.7 - 0.8, 0.0, 1.0);
    rgb = mix(rgb, tone.rgb * 0.22, dim * clamp(cells * 1.3 - hot * 0.8, 0.0, 0.85));
    // Glass hides most of what is behind it.
    float solid = mix(mix(0.66, 0.74, lit), 0.93, front);
    vec3 glass = tone.rgb * 0.07 * solid + rgb * a * shade;
    float alpha = clamp(solid + a * shade * (1.0 - solid), 0.0, 1.0);
    color = vec4(min(glass, vec3(1.0)), alpha) * clamp(outside, 0.0, 1.0) * qt_Opacity;
}
