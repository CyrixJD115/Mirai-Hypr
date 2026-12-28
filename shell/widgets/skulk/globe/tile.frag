#version 440
// The map as a hologram. What is a road, water or a house comes from
// OpenStreetMap (apps/crates/skulk-core/src/chart.rs); all colour is the theme's.
layout(location = 0) in vec3 at_;
layout(location = 1) in vec2 far_;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float lat0; float radius; float open;
    float natural;    // a photograph from space, or our map of light
    float t; float glow;
    vec2 size;
    vec2 across;      // left and right edge, radians east of the middle
    vec3 down;        // top, middle and bottom, radians north of the middle
    vec4 acc; vec4 sec; vec4 warm; vec4 ink;
};
layout(binding = 1) uniform sampler2D map;
void main() {
    if (at_.z < 0.0) discard;
    vec3 c;
    if (natural > 0.5) {
        c = texture(map, at_.xy).rgb * 0.92;
    } else {
        // Two halves in one picture: keep off the line between them.
        vec2 u = vec2(clamp(at_.x, 0.001, 0.999) * 0.5, clamp(at_.y, 0.001, 0.999));
        vec3 way = texture(map, u).rgb, rest = texture(map, u + vec2(0.5, 0.0)).rgb;
        float water = rest.r, house = rest.g, halo = rest.b;
        float shore = clamp(length(vec2(dFdx(water), dFdy(water))) * 1.6, 0.0, 1.0);
        vec3 deep = mix(acc.rgb, sec.rgb, 0.65);
        c = ink.rgb * 0.85 + acc.rgb * 0.030;
        // Water: a darker, cooler sheet with fine lines, and a bright shore.
        float wave = 0.5 + 0.5 * sin((gl_FragCoord.y + 3.0 * sin(gl_FragCoord.x * 0.012 + t * 0.35)) * 1.05);
        c = mix(c, ink.rgb * 0.7 + deep * (0.10 + 0.05 * wave), water);
        c += deep * shore * 0.55;
        // A slow ring of light runs out over the ground and wakes the streets.
        float ring = fract(t * 0.09) * 1.25 * length(size) * 0.5, d = length(far_) - ring;
        float wake = exp(-d * d / 3200.0) * (1.0 - smoothstep(0.6, 1.0, ring / (length(size) * 0.62)));
        c += mix(acc.rgb, sec.rgb, 0.25) * halo * (0.34 + 0.5 * wake) * glow;
        c += sec.rgb * way.g * (0.62 + 0.6 * wake);
        c += mix(acc.rgb, vec3(1.0), 0.30 * way.r * way.r) * way.r * (0.95 + 0.4 * wake);
        c += warm.rgb * way.b * 0.55;
        // Houses are glass: faint walls, bright edges, warmer where the edges meet.
        c = mix(c, c * 0.55, smoothstep(0.08, 0.25, house) * 0.6);
        c += mix(sec.rgb, acc.rgb, smoothstep(0.2, 0.9, house)) * house * (0.55 + 0.35 * wake);
        c *= 0.965 + 0.035 * sin(gl_FragCoord.y * 2.1); // the lines of the projector
    }
    color = vec4(min(c, vec3(1.0)), 1.0) * qt_Opacity * smoothstep(0.0, 0.1, at_.z);
}
