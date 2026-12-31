#version 440
// The hologram in kitty, for the sample on its page: the same light and the same
// measures as den-core/assets/kitty-holo.slang, for one made-up command.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    vec2 size;
    vec2 cell;       // one letter
    vec4 look;       // frame, dots, light, glow
    vec4 moves;      // seconds to open, writing, pace, light behind the cursor
    vec4 when;       // typed from, then it runs, then it has written, letters of the prompt
    vec4 cursor;     // where the command ends and where the next one begins, in letters
    float at;        // seconds since the window opened
    float bell;      // 1 to 0
    float pad;       // around the text
    float kind;      // how text is written, as in the shader of kitty
    float behind;    // the pattern, also
    float rate;      // how fast it cools down
    float gone;      // 1 to 0 while the text is erased
    float erase;     // how strongly it breaks up
    float corner_;   // how large the cut corners are, px
    vec4 accent; vec4 second; vec4 danger; vec4 back;
};
layout(binding = 1) uniform sampler2D words;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float box(vec2 p, vec2 h, float c) {
    vec2 q = abs(p) - h;
    float s = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
    return max(s, (abs(p.x + p.y) - (h.x + h.y - c)) * 0.7071);
}
float around(vec2 p, vec2 h) {
    vec2 q = h - abs(p);
    if (q.y < q.x) return p.y > 0.0 ? p.x + h.x : 2.0 * h.x + 2.0 * h.y + (h.x - p.x);
    return p.x > 0.0 ? 2.0 * h.x + (h.y - p.y) : 4.0 * h.x + 2.0 * h.y + (p.y + h.y);
}
float specks(vec2 p, float room, float r) {
    vec2 id = floor(p / room);
    float a = hash(id), b = hash(id + 17.3);
    if (a > 0.42) return 0.0;
    vec2 c = 0.5 + 0.32 * vec2(sin(time * (0.3 + b * 0.4) + a * 40.0), cos(time * (0.24 + a * 0.5) + b * 40.0));
    return (1.0 - smoothstep(0.0, r, length(fract(p / room) - c) * room)) * (0.5 + 0.5 * sin(time * (0.6 + b) + b * 30.0));
}
float band(vec2 px) {
    float x = (fract((px.x + px.y * 0.6) / (size.x + size.y * 0.6) * 0.72 - time * 0.085) - 0.5) * 9.0;
    return exp(-x * x);
}
vec3 pattern(vec2 px) {
    vec2 id = floor(px / 26.0), in_ = (fract(px / 26.0) - 0.5) * 26.0;
    if (behind > 2.5) return vec3(0.34 * step(fract(px.y / 4.0), 0.26), 0.0, floor(px.y / 24.0));
    if (behind > 1.5) {
        vec2 s = vec2(34.0, 58.89), a = (fract(px / s) - 0.5) * s, b = (fract(px / s + 0.5) - 0.5) * s;
        bool first = dot(a, a) < dot(b, b);
        vec2 c = abs(first ? a : b);
        float to = 17.0 - max(c.x, dot(c, vec2(0.5, 0.8660254)));
        return vec3(0.50 * (1.0 - smoothstep(0.35, 1.1, to)), first ? floor(px / s) : floor(px / s + 0.5) + 91.0);
    }
    if (behind > 0.5) return vec3(0.42 * (1.0 - smoothstep(0.4, 1.0, 13.0 - max(abs(in_.x), abs(in_.y)))), id);
    return vec3(1.0 - smoothstep(0.45, 1.25, length(in_)), id);
}
// How hot the ink there still is: over 0.5 it waits, below it is written. 2 is not there yet.
float heat(vec2 at_) {
    vec2 id = floor((at_ - pad) / cell);
    float born = -9.0, start = kind > 3.5 ? 0.22 : kind > 1.5 && kind < 2.5 ? 0.3 : 0.5;
    if (id.y < 0.5) {
        if (id.x >= when.w) born = when.x + (id.x - when.w) * 0.07;
    } else {
        born = when.z;
        float by = hash(vec2(id.y, 3.0)), far = (at_.x - pad) / (size.x - 2.0 * pad), whole = id.x * cell.x / (size.x - 2.0 * pad), late = far * 0.85 + by * 0.15;
        if (kind > 3.5) late = by * 0.5;
        else if (kind > 2.5) late = whole * 0.5 + hash(id) * 0.5;
        else if (kind > 1.5) late = pow(clamp(far, 0.0, 1.0), 0.65);
        else if (kind > 0.5) late = pow(clamp(whole, 0.0, 1.0), 0.65) * 0.9 + by * 0.1;
        start = 0.5 + 0.5 * clamp(late, 0.0, 1.0);
    }
    return at < born ? 2.0 : max(0.0, start - (at - born) * rate);
}
vec2 corner(vec2 id) { return pad + id * cell; }
// Any ink in a letter's place, and its colour.
float full(vec2 id) { return textureLod(words, (corner(id) + cell * vec2(0.5, 0.45)) / size, 3.0).a; }
// The other ways to write it: what is there instead (its colour and how much), and the light on it.
vec4 written(vec2 see, vec4 ink, vec3 a1, vec3 a2, out float lit, out vec3 glow) {
    vec2 id = floor((see - pad) / cell), in_ = see - corner(id);
    vec3 text = ink.a > 0.001 ? lin(ink.rgb / ink.a) : a1, light = mix(a1, a2, hash(id) * 0.6), white = mix(light, vec3(1.0), 0.6);
    float m = heat(corner(id) + cell * 0.5), wide = size.x - 2.0 * pad, there = m > 1.0 ? 0.0 : ink.a;
    float wait = clamp(m * 2.0 - 1.0, 0.0, 1.0), k = 1.0 - clamp(m * 2.0, 0.0, 1.0);
    bool any_ = full(id) > 0.02 && m > 0.002 && m <= 1.0;
    lit = 0.0; glow = white;
    if (kind < 1.5) {
        if (!any_) return vec4(text, there);
        lit = step(1.0, in_.y) * step(in_.y, cell.y - 1.0) * (wait > 0.0 ? (1.0 - smoothstep(1.0, 1.6, wait * wide / (0.9 * 0.65 * pow((id.x + 1.0) * cell.x / wide, -0.35) * cell.x))) * 0.9 : pow(1.0 - k, 4.0) * 0.30);
        glow = wait > 0.0 ? white : light;
        return vec4(mix(text, white, pow(1.0 - k, 1.5)), wait > 0.0 ? 0.0 : ink.a);
    }
    if (kind < 2.5) {
        float mine = heat(see), cold = 1.0 - clamp(mine * 2.0, 0.0, 1.0), bar = pow(max(0.0, (at - when.z) * rate * 2.0), 1.0 / 0.65) * wide, off = see.x - pad - bar;
        // The bar goes only as far as there is something to write.
        float near = 0.0;
        for (int i = -16; i <= 16; i++) near = max(near, step(0.02, full(id + vec2(i, 0.0))) * (1.0 - smoothstep(13.0, 16.0, abs(bar / cell.x - id.x - float(i)))));
        if (id.y > 0.5 && at >= when.z && bar < wide) {
            float core = near * (1.0 - smoothstep(1.0, 2.2, abs(off)));
            lit = clamp(near * (off < 0.0 ? exp(off / 26.0) : exp(-off / 4.0)) * 0.22 + core, 0.0, 1.0);
            glow = mix(light, vec3(1.0), core * 0.7);
        }
        if (mine > 0.5 && mine <= 1.0) return vec4(light, ink.a * 0.10 * step(0.5, fract(see.y / 3.0)));
        return vec4(mix(text, white, mine > 1.0 ? 0.0 : pow(1.0 - cold, 2.0)), mine > 1.0 ? 0.0 : ink.a);
    }
    if (kind < 3.5) {
        if (!any_) return vec4(text, there);
        float turn = 6.0 * pow(m, 1.5), n = floor(turn), y = in_.y + smoothstep(0.3, 0.75, turn - n) * cell.y;
        if (y > cell.y) { y -= cell.y; n += 1.0; }
        vec2 from = id, x = vec2(in_.x, y);
        if (n > 0.5) {
            bool found = false;
            for (int i = 0; i < 3 && !found; i++) {
                vec2 other = id + vec2(floor((hash(id + vec2(n * 7.0, float(i) * 31.0)) - 0.5) * 24.0), -floor(hash(id + vec2(float(i) * 5.0, n * 13.0)) * 3.0));
                if (other.x >= 0.0 && other.y >= 0.0 && other.x != id.x && full(other) > 0.05) { from = other; found = true; }
            }
            if (!found) x.x = cell.x - x.x;
        }
        vec4 s = textureLod(words, (corner(from) + x) / size, 0.0);
        float is = s.a * mix(1.0, clamp(2.4 * sin(3.14159 * in_.y / cell.y), 0.0, 1.0), clamp(turn, 0.0, 1.0));
        vec3 own = s.a > 0.001 ? lin(s.rgb / s.a) : a1;
        return vec4(mix(own, mix(light, white, 0.35), n > 0.5 ? 1.0 : clamp(turn * 1.5, 0.0, 1.0)), is);
    }
    float slice = floor(see.y / max(2.0, floor(cell.y / 6.0 + 0.5))), beat = floor(at * 30.0), jump = (hash(vec2(slice, beat)) - 0.5) * cell.x * 9.0;
    if (m > 1.0 || m <= 0.002) return vec4(text, there);
    float much = clamp(m * 2.0, 0.0, 1.0), split = 2.5 * much;
    vec2 to = see + vec2(jump * much * much * step(0.35, hash(vec2(slice, beat + 9.0)) + 0.4 * much), 0.0);
    vec4 mid = textureLod(words, to / size, 0.0), l = textureLod(words, (to - vec2(split, 0.0)) / size, 0.0), r = textureLod(words, (to + vec2(split, 0.0)) / size, 0.0);
    float shown = max(mid.a, max(l.a, r.a)), left = m > 0.5 ? 1.0 - step(hash(vec2(slice, beat + 3.0)), 0.75 * wait + 0.25) : 1.0;
    return vec4(mix(shown > 0.001 ? lin(vec3(l.r, mid.g, r.b) / shown) : text, light, much * 0.35), shown * left);
}
void main() {
    vec2 down = qt_TexCoord0 * size;
    // A bell tears the lines.
    float k0 = pow(bell, 1.6), step_ = floor((1.0 - bell) * 9.0), torn = floor(down.y / 7.0), r0 = hash(vec2(torn, step_));
    vec2 see = down + vec2(step(0.72, r0) * (hash(vec2(step_, torn)) - 0.5) * 22.0 * k0, 0.0);
    vec2 px = vec2(down.x, size.y - down.y);
    vec3 a1 = lin(accent.rgb), a2 = lin(second.rgb), c = lin(back.rgb);

    // The letters, and what they give off.
    vec4 ink = texture(words, see / size);
    float m = heat(see), there = ink.a;
    if (m > 1.0) there = 0.0;
    vec3 text = ink.a > 0.001 ? lin(ink.rgb / ink.a) : a1;
    vec3 light = mix(a1, a2, hash(floor(down / vec2(9.0, 18.0))) * 0.8);
    float lit = 0.0;
    vec3 glow = a1;
    if (kind > 0.5 && moves.y > 0.0) {
        vec4 w = written(see, ink, a1, a2, lit, glow);
        text = mix(text, w.rgb, moves.y);
        there = mix(there, w.a, moves.y);
        lit *= moves.y;
    } else if (m > 0.002 && m <= 1.0 && moves.y > 0.0) {
        float wait = clamp(m * 2.0 - 1.0, 0.0, 1.0), k = 1.0 - clamp(m * 2.0, 0.0, 1.0);
        vec2 id = floor(down / 3.0);
        float r = hash(id), on = smoothstep(r - 0.18, r + 0.18, k * 1.36 - 0.18);
        float spark = step(0.86, hash(id + floor(at * 24.0) * 7.0)) * step(wait, 0.3);
        float plan = ink.a * (0.20 * (0.35 + 0.65 * step(0.5, fract(px.y / 3.0))) + 0.75 * spark) * (1.0 - 0.6 * wait);
        vec3 here = mix(text, mix(light, vec3(1.0), 0.55), pow(1.0 - k, 1.4) * 0.9);
        text = mix(text, mix(light, here, on), moves.y);
        there = mix(there, mix(plan, ink.a, on), moves.y);
    }
    // Erased text breaks up, or is just gone.
    if (gone > 0.0 && see.y > pad + cell.y) {
        float bits = step(hash(floor(down / 3.0)) * 0.95, gone) * (0.35 + 0.65 * step(0.4, hash(floor(down / 3.0) + floor(time * 24.0))));
        text = light;
        there = ink.a * bits * gone * 0.62 * erase;
    }
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 8; i++) {
        float a = float(i) * 2.399963, far = 2.3 * sqrt(float(i) + 0.5);
        vec2 p = see + far * vec2(cos(a), sin(a));
        vec4 s = textureLod(words, p / size, 1.0); // soft, as at half the size
        if (s.a < 0.01) continue;
        float h = heat(p), hot = h * moves.y, part = h > 1.0 ? 0.0 : hot > 0.0 ? smoothstep(kind < 0.5 ? 0.72 : 0.53, 0.5, hot) * (1.0 + 2.6 * smoothstep(0.0, 0.42, hot)) : 1.0;
        sum += mix(lin(s.rgb / s.a), a1, 0.45 * clamp(part - 1.0, 0.0, 1.0)) * s.a * part * exp(-far * 0.24);
    }
    float clear = 1.0 - there;
    vec3 add = clamp(sum * 0.124 * look.w * (1.0 - step(0.001, gone)), 0.0, 1.0) * (0.35 + 0.65 * clear);

    // The slow light and the lattice.
    vec2 one = px - size * vec2(0.20 + 0.10 * sin(time * 0.11), 0.06 + 0.06 * cos(time * 0.13));
    vec2 two = px - size * vec2(0.86 + 0.07 * cos(time * 0.09), 0.92 + 0.08 * sin(time * 0.12));
    float reach = 0.46 * max(size.x, size.y * 1.2);
    add += look.z * (a2 * 0.046 * exp(-dot(one, one) / (reach * reach) * 3.0) + a1 * 0.036 * exp(-dot(two, two) / (reach * reach) * 3.4));
    vec3 behind_ = pattern(px);
    vec2 id = behind_.yz;
    float spot = behind_.x;
    float twinkle = pow(max(0.0, sin(time * (0.4 + hash(id)) + hash(id + 3.0) * 60.0)), 24.0);
    add += clear * look.y * (spot * (a2 * 0.030 + a1 * (0.17 * band(px) + 0.20 * twinkle))
        + a1 * specks(px + vec2(time * 5.0, time * 4.0), 170.0, 2.4) * 0.16 + a2 * specks(px + vec2(-time * 3.0, time * 2.5) + 400.0, 110.0, 1.7) * 0.13);

    // The frame, how it opens, and what runs around it.
    float open = moves.x > 0.0 ? clamp(at / moves.x, 0.0, 1.0) : 1.0;
    float span = smoothstep(0.0, 0.40, open), wide = smoothstep(0.36, 1.0, open);
    wide = 1.0 - pow(1.0 - wide, 2.0);
    vec2 full = size * 0.5 - 1.0, p = px - size * 0.5, h = vec2(max(2.0, full.x * span), mix(1.2, full.y, wide));
    float cut = corner_ * wide, s = box(p, h, cut);
    vec2 q = h - abs(p);
    float edge = 1.0 - smoothstep(0.0, 1.0, abs(s + 0.5) - 0.1);
    float corner = step(q.x + q.y, min(30.0, min(h.x, h.y) * 0.5) + cut * 0.6), side = step(abs(p.y), min(22.0, h.y * 0.2)) * step(q.x, 7.0);
    float thick = (1.0 - smoothstep(0.0, 1.0, abs(s + 1.2) - 0.9)) * max(corner, side) * wide;
    float length_ = 4.0 * (h.x + h.y), way = around(p, h), near = exp(-abs(s + 0.5) * 0.30), hot = 0.0;
    float run = clamp((at - when.y) * 2.8, 0.0, 1.0) * clamp(1.0 - (at - when.z) * 1.8, 0.0, 1.0);
    if (run > 0.003) {
        float tail = fract((time * 0.24 - way / length_) * 2.0) * length_ * 0.5;
        hot += run * (exp(-tail / 150.0) * max(edge, thick) + near * exp(-tail / 34.0) * 0.55);
    }
    float done = at - when.z;
    if (done >= 0.0 && done < 1.1) {
        float from = abs(fract((way - 3.0 * h.x - 2.0 * h.y) / length_ + 0.5) - 0.5) * 2.0;
        float gone = from - smoothstep(0.0, 1.0, done / 0.75) * 1.15;
        hot += (1.0 - smoothstep(0.65, 1.1, done)) * (gone < 0.0 ? exp(gone * 5.0) : exp(-gone * 60.0)) * (max(edge, thick) * 0.85 + near * 0.22);
    }
    add += mix(a1, a2, clamp(0.5 - p.y / size.y, 0.0, 1.0)) * ((s < 0.0 ? exp(s * 0.10) * 0.045 * (1.0 + 1.6 * run) : 0.0) + (s > 0.0 ? exp(-s * 0.42) * 0.10 : 0.0)) * wide * clear * look.x * (0.55 + 0.45 * hash(floor(px)));
    float beam = clamp(max(edge * 0.30, thick * 0.80) * (0.85 + 0.5 * band(px)) * look.x, 0.0, 1.0);
    hot *= min(look.x, 1.0);

    // The cursor, and the blade of light it leaves when it jumps.
    float letters = clamp(floor((at - when.x) / 0.07), 0.0, cursor.x - when.w);
    bool over = at >= when.z;
    vec2 spot_ = over ? cursor.zw : vec2(when.w + letters, cursor.y);
    vec2 in_ = (down - pad) / cell - spot_;
    float block = step(0.0, in_.x) * step(in_.x, 1.0) * step(0.0, in_.y) * step(in_.y, 0.88);
    if (over && done < 0.24 && moves.w > 0.0) {
        vec2 a = pad + (cursor.xy + 0.5) * cell, b = pad + (cursor.zw + 0.5) * cell;
        vec2 back_ = mix(a, b, smoothstep(0.03, 0.24, done)), tip = mix(a, b, 1.0 - pow(1.0 - clamp(done / 0.12, 0.0, 1.0), 3.0)), e = tip - back_;
        float u = clamp(dot(down - back_, e) / max(dot(e, e), 0.01), 0.0, 1.0), off = length(down - back_ - e * u), tall = cell.y * mix(0.05, 0.30, u * u);
        hot += moves.w * u * u * (1.0 - smoothstep(0.10, 0.24, done)) * ((1.0 - smoothstep(tall - 1.0, tall + 0.6, off)) * 0.62 + exp(-off * 0.22) * 0.20);
    }

    c = mix(mix(mix(c, text, there), glow, lit), mix(a1, vec3(1.0), 0.8), block * 0.92);
    float inside = 1.0 - smoothstep(-1.0, 1.0, s), shown = 0.86 * inside;
    if (open < 1.0) {
        float tips = (1.0 - smoothstep(0.34, 0.5, open)) * exp(-abs(length(p * vec2(1.0, 1.6)) - h.x) * 0.10) * exp(-abs(p.y) * 0.22);
        hot += pow(1.0 - wide, 4.0) * (1.0 - smoothstep(0.0, 1.6, s)) * step(0.001, open) + tips + exp(-abs(q.y) * 0.16) * step(s, 0.0) * wide * (1.0 - smoothstep(0.80, 1.0, wide)) * 0.55;
        add *= inside;
    }
    c = mix(c, a1, beam);
    c = mix(c, mix(a1, vec3(1.0), 0.65 * clamp(hot, 0.0, 1.0)), clamp(hot, 0.0, 1.0));
    shown = max(shown, max(beam, clamp(hot, 0.0, 1.0)));
    c += add;
    shown = max(shown, 2.0 * max(add.r, max(add.g, add.b)) * (1.0 - inside));
    float rim = exp(-min(min(px.x, size.x - px.x), min(px.y, size.y - px.y)) * 0.075);
    c = mix(c, lin(danger.rgb), clamp(k0 * (rim * 0.26 + step(0.92, r0) * 0.05), 0.0, 1.0));
    c = pow(max(c, 0.0), vec3(1.0 / 2.2)) + (hash(px) - 0.5) / 255.0;
    color = vec4(c * shown, shown) * qt_Opacity;
}
