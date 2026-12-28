#version 440
layout(location = 0) in vec4 look;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float lon0; float lat0; float radius; float open;
    float first; float count;
    float wide;
    float zoom;
    float behind;
    float t;
    vec2 size;
    vec4 acc; vec4 sec;
};
void main() {
    if (look.y > 0.995) discard; // from the end of one line to the start of the next
    float a = (1.0 - smoothstep(wide - 0.3, wide + 0.9, abs(look.x))) * look.w;
    a *= look.z > 0.0 ? smoothstep(0.0, 0.12, look.z) * 0.85 + 0.15 : behind;
    if (a < 0.004) discard;
    color = vec4(mix(sec.rgb, acc.rgb, look.w), 1.0) * a * qt_Opacity;
}
