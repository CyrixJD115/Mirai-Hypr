#version 440
// The hall that the racks stand in: a tiled floor in perspective, haze, lamps
// on the ceiling, the far rows, and one wave of light when something arrives.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec4 accent;
    vec4 second;
    float horizon;
    float eye;
    float near;
    float street;
    float block;
    float travel;
    float side;
    float wave;
    float depth;
};

float hash(float n) { return fract(sin(n * 127.1 + 3.7) * 4375.853); }
float line(float x, float width) {
    float w = max(fwidth(x), 0.00001);
    float d = abs(fract(x - 0.5) - 0.5);
    // Lines closer than a pixel melt into the haze instead of flickering.
    return (1.0 - smoothstep(width * w, (width + 1.0) * w, d)) * (1.0 - smoothstep(0.25, 0.6, w));
}
void main() {
    vec2 px = qt_TexCoord0 * size;
    float down = px.y - horizon;
    vec3 rgb = vec3(0.0);
    float a = 0.0;
    float s = max(down, 0.5) / eye;
    float z = near / s;
    float row = (z - near) / street + travel;
    float x = (px.x - size.x * 0.5) / s + side;
    float ahead = row - travel;
    float haze = exp(-max(0.0, ahead) / (depth * 0.42));

    float across = line(row + 0.30, 0.55);
    float along = line(x / (block * 0.5), 0.55);
    float fine = max(line(row * 4.0 + 1.2, 0.1), line(x / (block * 0.125), 0.1));
    float grid = max(across, along) * 0.42 + fine * 0.10;
    // Crossings carry a light.
    grid += across * along * 0.6;
    float front = travel - 0.8 + wave * (depth + 1.5);
    float pulse = exp(-abs(row - front) * 3.2) * (1.0 - wave) * step(0.0001, wave);
    float ground = step(0.0, down);
    float lit = ground * haze * (grid * (1.0 + 2.6 * pulse) + pulse * 0.16);
    rgb += mix(accent.rgb, second.rgb, clamp(0.25 + pulse, 0.0, 1.0)) * lit;
    a += lit;

    // Glow on both sides of the horizon.
    float far = exp(-abs(down) / (down > 0.0 ? 46.0 : 20.0));
    float level = far * 0.20 + (1.0 - smoothstep(0.4, 1.4, abs(down))) * 0.5;
    float middle = 1.0 - 0.6 * pow(abs(qt_TexCoord0.x * 2.0 - 1.0), 1.6);
    rgb += mix(accent.rgb, second.rgb, 0.35) * level * middle;
    a += level * middle;

    // The far rows, a little slower than the floor. All racks are as tall.
    float slide = px.x + side * 0.06;
    float cabinet = floor(slide / 13.0), across13 = mod(slide, 13.0);
    float tall = min(25.0, horizon * 0.42);
    if (down < 0.0 && -down < tall && mod(cabinet, 9.0) > 0.5) {
        float up = -down;
        float frame = step(across13, 1.0) + step(tall - 1.2, up);
        float slab = step(2.0, mod(up, 4.0)) * step(2.0, across13) * step(across13, 3.0 + 9.0 * hash(cabinet * 3.1 + floor(up / 4.0)));
        float lamp = step(10.0, across13) * step(across13, 12.0) * step(2.0, mod(up, 4.0)) * step(0.55, hash(cabinet * 1.7 + floor(up / 4.0) * 13.1));
        float shade = (0.07 + 0.16 * min(1.0, frame) + 0.13 * slab + 0.30 * lamp) * middle;
        rgb += mix(accent.rgb, second.rgb, hash(cabinet + 9.0)) * shade;
        a += shade;
    } else if (down < -tall) {
        // Rows of lamps under the ceiling lead to the same point.
        float over = -down / (horizon * 1.25);
        float depth2 = near / over, line2 = (depth2 - near) / street + travel;
        float cx = (px.x - size.x * 0.5) / over + side;
        float strip = 1.0 - smoothstep(0.05, 0.05 + 2.0 * max(fwidth(cx / (block * 2.0)), 0.0005), abs(fract(cx / (block * 2.0)) - 0.5));
        float piece = step(fract(line2 * 1.0), 0.62);
        float glow = strip * piece * exp(-max(0.0, line2 - travel) / (depth * 0.6)) * 0.34 * middle;
        rgb += mix(accent.rgb, second.rgb, 0.4) * glow;
        a += glow;
    }
    a = clamp(a, 0.0, 1.0);
    color = vec4(min(rgb, vec3(a)), a) * qt_Opacity;
}
