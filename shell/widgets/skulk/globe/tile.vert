#version 440
// A piece of a flat map, laid on the ball. Its edges come as distances from
// the middle of the view, so that it stays sharp down to the streets.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec3 at_;
layout(location = 1) out vec2 far_; // from the middle of the view, px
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
void main() {
    vec2 u = qt_MultiTexCoord0;
    float dl = mix(across.x, across.y, u.x);
    // Mercator's rows are not even: a curve through three of them is near enough.
    float dp = down.x * (1.0 - u.y) * (1.0 - 2.0 * u.y) + down.y * 4.0 * u.y * (1.0 - u.y) + down.z * u.y * (2.0 * u.y - 1.0);
    float la = lat0 + dp, h = sin(dl * 0.5), c = cos(la);
    vec3 p = vec3(c * sin(dl), sin(dp) + c * sin(lat0) * 2.0 * h * h, sin(lat0) * sin(la) + cos(lat0) * c * cos(dl));
    at_ = vec3(u, p.z);
    far_ = vec2(p.x, -p.y) * radius;
    gl_Position = qt_Matrix * vec4(size * 0.5 + vec2(p.x, -p.y) * radius * open, 0.0, 1.0);
}
