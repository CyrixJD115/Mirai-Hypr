#version 440
// A picture that fills its place, with round corners. It comes in as it is
// written: in small blocks from the left, each with a moment of light.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float a;         // how much of it is there
    float written;   // 0 is a plain fade
    float radius;
    float cut;       // of the corner that a frame around it cuts as well
    float zoom;
    vec2 size;
    vec2 art;        // of the picture; only how wide it is for its height counts
    vec4 accent;
};
layout(binding = 1) uniform sampler2D picture;
void main() {
    vec2 p = qt_TexCoord0 * size, mid = size * 0.5;
    float fill = max(size.x / art.x, size.y / art.y) * zoom;
    vec3 c = texture(picture, (p - mid) / (art * fill) + 0.5).rgb;
    vec2 q = abs(p - mid) - mid + radius;
    float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    edge = max(edge, (p.x - p.y - size.x + cut) * 0.7071);
    float inside = radius > 0.0 || cut > 0.0 ? 1.0 - smoothstep(-0.8, 0.2, edge) : 1.0;
    vec2 block = floor(p / vec2(9.0, 6.0));
    float own = fract(sin(dot(block, vec2(12.9898, 78.233))) * 43758.5453);
    float since = a * 1.3 - 0.72 * p.x / size.x - 0.28 * own;
    float there = mix(a, smoothstep(0.0, 0.1, since), written);
    float light = written * there * (1.0 - smoothstep(0.02, 0.3, since)) * (1.0 - a);
    color = vec4(c + accent.rgb * light * 0.6, 1.0) * there * inside * qt_Opacity;
}
