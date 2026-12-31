#language slang 2026
// Mirai's hologram for kitty. New text writes itself in and erased text breaks
// up, inside the frame and the living backdrop of the desktop.
//
// kitty redraws only when something changes, so everything that has to be
// remembered lives in the `persist` texture:
//   every pixel        how much ink it had, how fresh that ink is, how often it changes
//   first row, x 0..5  size, the gliding frame, the clock, what is going on, how wide a letter is
// Those passes rest while nothing changes; the glow is made at half the size.
// The clock advances only while kitty is drawing. When it rests the light
// stands still, and it goes on from there: nothing jumps and nothing restarts.
//
// Needs `cursor_trail 1` (tells how high a line is) and shell integration.

import kitty_custom_shader_types;

// Den sets these in the pipeline file. Colours are ordinary sRGB, 0 to 1.
static const float3 ACCENT = float3(0.482, 0.957, 0.859);
static const float3 SECOND = float3(0.573, 0.725, 1.0);
static const float3 ALARM = float3(1.0, 0.506, 0.573);
static const float3 MARKED = float3(0.125, 0.251, 0.333); // behind marked text
static const float FRAME = 1.0;   // brightness of the frame, 0 hides it
static const float INSET = 5.0;   // px from the edge of the pane
static const float CUT = 16.0;    // size of the cut corners, px
static const float LATTICE = 1.0; // dots behind the text
static const float LIGHT = 1.0;   // drifting light behind the text
static const float GLOW = 1.0;    // glow of the text
static const float WRITE = 1.0;   // how strongly new text is written in, 0 to 1
static const float SPEED = 1.0;   // of erasing
static const float RATE = 2.4;    // of writing: new ink cools from 1 (waits), 0.5 (is written) to 0
static const float LIFE = 0.72;   // seconds it looks for changes after the last one
static const float ERASE = 0.0;   // how strongly erased text breaks up, 0 to 1
static const int STYLE = 0;       // how text is written: 0 light, 1 typewriter, 2 bar, 3 cipher, 4 glitch
static const int BACK = 0;        // behind it: 0 dots, 1 grid, 2 hexagons, 3 lines
static const float UNFOLD = 0.8;  // seconds the window takes to open, 0 for none
static const float TRAIL = 1.0;   // light behind the cursor, 0 when another shader draws it
static const float GLITCH = 1.0;  // on a bell
static const float MOTION = 1.0;  // 0: everything stands still

static const int STAGE = 0; // which pass this is, set by the pipeline

static const float TAU = 6.2831853;
static const float EASE = 0.65; // most text is on the left: what sweeps begins slowly there

float3 lin(float3 c) { return pow(c, float3(2.2)); }
float hash(float2 p) {
    float3 q = frac(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return frac((q.x + q.y) * q.z);
}
float4 plain(float4 c) { return c.a > 0.001 ? float4(c.rgb / c.a, c.a) : float4(0.0); }
float inkOf(float4 c, KittyCustomShaderData d) {
    float3 e = abs(sqrt(max(c.rgb, float3(0.0))) - sqrt(d.active_window_background.rgb));
    // Marking text writes nothing new.
    float3 m = abs(sqrt(max(c.rgb, float3(0.0))) - sqrt(lin(MARKED)));
    return smoothstep(0.08, 0.34, max(e.x, max(e.y, e.z))) * step(0.001, c.a) * smoothstep(0.015, 0.05, max(m.x, max(m.y, m.z)));
}
float2 view(KittyCustomShaderData d) { return max(float2(d.viewport_size_pixels), float2(1.0)); }
float2 texel(int i, KittyCustomShaderData d) { return float2(float(i) + 0.5, 0.5) / view(d); }
// The pane with its padding, in px: lower left corner and size.
float4 pane(KittyCustomShaderData d) {
    float4 g = d.active_window_geometry, e = d.active_window_padding;
    if (g.z <= 0.0) g = d.central_area;
    return float4(g.xy - e.xy, g.zw + e.xy + e.zw) * view(d).xyxy;
}
float lineHeight(KittyCustomShaderData d) {
    float h = (d.cursor_trail_history_to[0].z - d.cursor_trail_history_to[0].w) * view(d).y;
    return h >= 8.0 && h < 120.0 ? round(h) : 0.0;
}
// How wide a letter is. kitty does not say it: a block cursor is that wide, and
// otherwise it is what the window and the places of the cursor can be divided by.
float letterWidth(KittyCustomShaderData d) {
    float2 v = view(d);
    float h = lineHeight(d);
    if (h == 0.0) return 0.0;
    for (int i = 0; i < 8; i++) {
        float w = (d.cursor_trail_history_to[i].y - d.cursor_trail_history_to[i].x) * v.x;
        if (d.cursor_trail_history_age[i / 4][i % 4] >= 0.0 && w > 0.3 * h && w < 0.8 * h) return round(w);
    }
    float whole = round(d.active_window_geometry.z * v.x), best = 1e9, found = round(h * 0.46);
    for (float c = ceil(h * 0.35); c < h * 0.75; c += 1.0) {
        if (abs(whole - round(whole / c) * c) > 0.1) continue;
        float off = abs(c / h - 0.46);
        for (int i = 0; i < 8; i++) {
            float x = (d.cursor_trail_history_to[i].x - d.active_window_geometry.x) * v.x;
            if (d.cursor_trail_history_age[i / 4][i % 4] >= 0.0 && abs(x - round(x / c) * c) > 1.0) off += 1.0;
        }
        if (off < best) {
            best = off;
            found = c;
        }
    }
    return found;
}
// The letters of the pane: size of one, and where the first one's upper left corner is.
struct Cells {
    float2 size, from;
    float2 of(float2 px) { return floor(float2(px.x - from.x, from.y - px.y) / size); }
    // The lower left corner of one.
    float2 at(float2 id) { return float2(from.x + id.x * size.x, from.y - (id.y + 1.0) * size.y); }
};
Cells cells(KittyTextures t, KittyCustomShaderData d) {
    float4 g = d.active_window_geometry * view(d).xyxy;
    Cells c;
    c.size = max(float2(round(t.persist.Sample(texel(5, d)).x * 256.0), lineHeight(d)), float2(4.0));
    c.from = float2(g.x, g.y + g.w);
    return c;
}
// What the ticks said: 1 while one runs, back to 0 when it stops.
static const float2 QUICK = float2(0.25, 0.2);
static const float2 SLOW = float2(0.40, 0.2);
float tick(float2 at, KittyTextures t, KittyCustomShaderData d) {
    float3 c = t.a.Sample(at + 1.0 / view(d)).rgb;
    return min(c.y, c.z) > 0.99 ? c.x : 0.0; // otherwise text was written over it
}
float clock(KittyTexture m, KittyCustomShaderData d) {
    float3 c = m.Sample(texel(3, d)).rgb;
    return round(c.x * 4096.0) + c.y;
}

// ---- 6: how well does the last frame fit when moved by some lines? Every
// pixel tries another distance, so the GPU does them side by side.
int lines(int k) { return (k + 1) / 2 * ((k & 1) == 1 ? 1 : -1); } // 0, 1, -1, 2, ...
float4 compared(KittyTextures t, KittyCustomShaderData d) {
    float2 v = view(d), px = floor(t.pos * v * t.viewport.zw);
    float h = lineHeight(d);
    if (px.y > 0.5 || px.x > 60.5 || h == 0.0) return float4(0.0, 0.0, 0.0, 1.0);
    float4 g = d.active_window_geometry * v.xyxy;
    int n = lines(int(px.x)), rows = int(clamp(floor(g.w / h), 1.0, 60.0));
    float same = 0.0, any_ = 0.0;
    for (int r = max(0, -n); r < min(rows, rows - n); r++) {
        for (int i = 0; i < 6; i++) {
            float2 at = float2(g.x + g.z * 0.42 * pow((float(i) + hash(float2(r, i))) / 6.0, 1.4),
                               g.y + g.w - (float(r) + 0.35 + 0.35 * hash(float2(i, r + 70))) * h);
            at = floor(at) + 0.5;
            float now = inkOf(plain(t.backbuffer.Sample(at / v)), d);
            float then = t.persist.Sample((at - float2(0.0, float(n) * h)) / v).r;
            same += min(now, then);
            any_ += max(now, then);
        }
    }
    return float4(any_ > 1.5 ? same / any_ : 0.0, any_ > 1.5 ? 1.0 : 0.0, 0.0, 1.0);
}
// x: lines moved, y: whether anything changed.
float2 scrolled(KittyTextures t, KittyCustomShaderData d) {
    float2 still = t.a.Sample(texel(0, d)).xy;
    if (still.y < 0.5 || still.x > 0.985) return float2(0.5, 0.0);
    float best = still.x + 0.12;
    int by = 0;
    if (still.x < 0.9) {
        for (int k = 1; k <= 60; k++) {
            float s = t.a.Sample(texel(k, d)).x;
            if (s > best) {
                best = s;
                by = lines(k);
            }
        }
    }
    return float2(best > 0.45 ? 0.5 + float(by) / 256.0 : 0.5, 1.0);
}

// ---- 0: one pixel answers for all: the scroll, how much is going on, and
// whether there is work (0.5) or everything has to start afresh (0.75). A little
// more than that (up to 0.08) says that the slow tick runs.
float4 ask(KittyTextures t, KittyCustomShaderData d) {
    float2 v = view(d), px = floor(t.pos * v * t.viewport.zw);
    if (px.x + px.y > 0.5) return float4(0.5, 0.0, 0.25, 1.0);
    float live = tick(SLOW, t, d) * 0.08;
    float4 head = t.persist.Sample(texel(0, d));
    if (head.a < 0.5 || abs(head.z - 0.75) > 0.01 || any(abs(head.xy * 16384.0 - v) > 0.9)) return float4(0.5, 0.0, 0.75 + live, 1.0);
    float2 by = scrolled(t, d);
    float before = t.persist.Sample(texel(4, d)).y, moved = d.cursor_trail_history_age[0][0];
    bool stirred = by.y > 0.5 || tick(QUICK, t, d) > 0.5 || (moved >= 0.0 && moved < 0.12);
    float stir = stirred ? 1.0 : max(0.0, before - clamp(d.time_since_last_render, 0.0, 1.0) / LIFE);
    // Now and then it looks anyway, without any effect.
    return float4(by.x, max(stir, before > 0.0 ? 0.001 : 0.0), stir > 0.0 || before > 0.0 || d.frame_counter % 16 == 0 ? 0.5 + live : 0.25 + live, 1.0);
}

// ---- 1: what this frame leaves behind for the next one.
float4 remember(float4 color, KittyTextures t, KittyCustomShaderData d) {
    float2 v = view(d), px = t.pos * v;
    float3 plan = t.b.Sample(texel(0, d)).rgb;
    bool ours = px.y < 1.0 && px.x < 6.0, same = plan.z < 0.6;
    if (!ours && plan.z < 0.4) discard;
    float dt = clamp(d.time_since_last_render, 0.0, 1.0);
    if (ours) {
        float4 head = t.persist.Sample(texel(0, d));
        bool fresh = head.a < 0.5 || abs(head.z - 0.75) > 0.01;
        int i = int(px.x);
        float3 old = t.persist.Sample(texel(i, d)).rgb;
        float4 to = pane(d) / v.xyxy;
        if (i == 0) return float4(v / 16384.0, 0.75, 1.0);
        if (i == 1 || i == 2) {
            // The frame glides from pane to pane.
            float2 want = i == 1 ? to.xy : to.zw;
            float2 next = lerp(old.xy, want, 1.0 - exp(-dt * 13.0));
            return float4(MOTION > 0.0 && same && any(abs(next - want) * v > 0.6) ? next : want, 0.0, 1.0);
        }
        if (i == 3) {
            // A window that has been there for longer does not open again.
            float at = fresh ? (d.timestamp < 6.0 && UNFOLD > 0.0 ? 0.0 : 100.0) : clock(t.persist, d) + min(dt, 0.05) * MOTION;
            if (at >= 4000.0) at -= 3900.0;
            return float4(floor(at) / 4096.0, frac(at), 0.0, 1.0);
        }
        if (i == 5) return float4(letterWidth(d) / 256.0, 0.0, 0.0, 1.0);
        float live = saturate((plan.z - (plan.z < 0.4 ? 0.25 : same ? 0.5 : 0.75)) / 0.08);
        float run = d.active_window_command_running * (1.0 - d.active_window_alternate_screen) * step(0.95, live);
        return float4(fresh ? 0.0 : saturate(old.x + clamp(run - old.x, -dt * 1.8, dt * 2.8)), plan.y > 0.002 ? plan.y : 0.0, live, 1.0);
    }
    float now = inkOf(color, d);
    if (!same || plan.y <= 0.0) return float4(now, 0.0, 0.0, 1.0);

    float h = lineHeight(d);
    float by = round((plan.x - 0.5) * 256.0) * h;
    float4 g = d.active_window_geometry * v.xyxy;
    bool in_ = all(px >= g.xy) && all(px < g.xy + g.zw);
    float3 here = t.persist.Sample(t.pos).rgb, old = here;
    if (by != 0.0 && in_) old = t.persist.Sample((px - float2(0.0, by)) / v).rgb;

    float ink = max(now, old.r - dt * 3.4 * SPEED); // erased ink fades
    float heat = max(0.0, old.g - dt * RATE) * step(0.02, now);
    float churn = max(0.0, old.b - dt * 0.8);
    // The blinking cursor is not text.
    float4 c = d.cursor_trail_history_to[0] * v.xxyy;
    bool cursor = px.x > c.x - 1.0 && px.x < c.y + 1.0 && px.y > c.w - 1.0 && px.y < c.z + 1.0;
    if (in_ && !cursor && now - max(old.r, here.r) > max(0.05, 0.45 * now)) {
        // A lone letter was typed: at once. A line is written from left to right.
        float start = STYLE == 2 ? 0.3 : STYLE == 4 ? 0.22 : 0.5; // no bar comes for one letter, and it hardly jumps
        if (h > 0.0) {
            float w = cells(t, d).size.x, row = g.y + g.w - (floor((g.y + g.w - px.y) / h) + 0.5) * h;
            float cell = floor((px.x - g.x) / w), more = 0.0;
            for (int i = 0; i < (STYLE == 0 ? 20 : 40); i++) {
                float side = float(i / 2 % 10) * 0.7 + 1.8;
                float2 at = float2(g.x + (cell + 0.5 + ((i & 1) == 1 ? side : -side)) * w, row + (hash(float2(cell, i)) - 0.6) * h * 0.4);
                at = (floor(at) + 0.5) / v;
                more += step(0.3, inkOf(plain(t.backbuffer.Sample(at)), d) - t.persist.Sample(at).r);
            }
            if (more > 1.5) {
                float by_ = hash(float2(row, 3.0)), far = (px.x - g.x) / max(g.z, 1.0), whole = cell * w / max(g.z, 1.0);
                float late = far * 0.85 + by_ * 0.15;
                if (STYLE == 1) late = pow(saturate(whole), EASE) * 0.9 + by_ * 0.1;
                if (STYLE == 2) late = pow(saturate(far), EASE);
                if (STYLE == 3) late = whole * 0.5 + hash(float2(cell, row)) * 0.5;
                if (STYLE == 4) late = by_ * 0.5;
                start = 0.5 + 0.5 * saturate(late);
            }
        }
        // What changes all the time stays calm and readable.
        heat = start * saturate(1.15 - 1.7 * churn);
        churn = min(1.0, churn + 0.36);
    }
    return float4(ink, heat, churn, 1.0);
}

float4 keep(KittyTextures t, KittyCustomShaderData d) {
    float2 px = t.pos * view(d);
    if (!(px.y < 1.0 && px.x < 6.0) && t.b.Sample(texel(0, d)).z < 0.4) discard;
    return float4(t.a.Sample(t.pos).rgb, 1.0);
}

// ---- 7: one pixel for every letter: the hottest ink in it, where the bar that
// writes it is now (0 to 1 across the pane), and whether there is any ink.
float4 letters(KittyTextures t, KittyCustomShaderData d) {
    float2 v = view(d), id = floor(t.pos * v * t.viewport.zw);
    float3 state = t.persist.Sample(texel(4, d)).rgb;
    Cells c = cells(t, d);
    float4 g = d.active_window_geometry * v.xyxy;
    float2 at = c.at(id);
    if (STYLE == 0 || state.y <= 0.0 || at.x >= g.x + g.z || at.y < g.y - 1.0) return float4(0.0, 0.0, 0.0, 1.0);
    float3 most = float3(0.0);
    for (int y = 0; y < 10; y++) {
        for (int x = 0; x < 6; x++) {
            float2 p = at + (float2(x, y) + 0.5) / float2(6.0, 10.0) * c.size;
            float2 s = t.persist.Sample(p / v).rg;
            if (s.g > most.x) most.xy = float2(s.g, pow(max(0.0, pow(saturate((p.x - g.x) / max(g.z, 1.0)), EASE) + 1.0 - 2.0 * s.g), 1.0 / EASE));
            most.z = max(most.z, s.r);
        }
    }
    return float4(most, 1.0);
}
float3 letter(float2 id, KittyTextures t, KittyCustomShaderData d) {
    return id.x < 0.0 || id.y < 0.0 ? float3(0.0) : t.a.Sample((id + 0.5) / view(d)).rgb;
}

// ---- 3: the light of the letters, at half the size.
float4 glowing(KittyTextures t, KittyCustomShaderData d) {
    float2 v = view(d), px = t.pos * v;
    float3 sum = float3(0.0), state = t.persist.Sample(texel(4, d)).rgb;
    float writing = step(0.001, state.y) * step(0.01, state.z) * WRITE;
    Cells all_ = cells(t, d);
    for (int i = 0; i < 8; i++) {
        float a = float(i) * 2.399963, far = 2.3 * sqrt(float(i) + 0.5);
        float2 at = (px + far * float2(cos(a), sin(a))) / v;
        float4 s = plain(t.backbuffer.Sample(at));
        float heat = writing > 0.0 ? t.persist.Sample(at).g * writing : 0.0;
        // No light from a letter that is still to come, not even from its soft edges.
        if (STYLE > 0 && writing > 0.0) heat = max(heat, letter(all_.of(at * v), t, d).x * writing);
        // Not before the letter is there, and much more while it is hot.
        float part = heat > 0.0 ? smoothstep(STYLE == 0 ? 0.72 : 0.53, 0.5, heat) * (1.0 + 2.6 * smoothstep(0.0, 0.42, heat)) : 1.0;
        sum += lerp(s.rgb, lin(ACCENT), 0.45 * saturate(part - 1.0)) * inkOf(s, d) * part * exp(-far * 0.24);
    }
    // And the slow light behind everything, smooth enough for this size too.
    float time = clock(t.persist, d);
    float3 a1 = lin(ACCENT), a2 = lin(SECOND);
    float2 one = px - v * float2(0.20 + 0.10 * sin(time * 0.11), 0.06 + 0.06 * cos(time * 0.13));
    float2 two = px - v * float2(0.86 + 0.07 * cos(time * 0.09), 0.92 + 0.08 * sin(time * 0.12));
    float reach = 0.46 * max(v.x, v.y * 1.2);
    float3 mist = a2 * 0.046 * exp(-dot(one, one) / (reach * reach) * 3.0) + a1 * 0.036 * exp(-dot(two, two) / (reach * reach) * 3.4);
    return float4(saturate(sum * 0.124 * GLOW + mist * LIGHT), 1.0);
}

// ---- 4: new text condenses out of light, erased text breaks up.
float4 written(float4 color, KittyTextures t, KittyCustomShaderData d) {
    float2 v = view(d), px = t.pos * v;
    float3 state = t.persist.Sample(texel(4, d)).rgb;
    if (px.y < 1.0 || state.y <= 0.0 || state.z < 0.01) return color;
    float3 a1 = lin(ACCENT), a2 = lin(SECOND);
    float3 m = t.persist.Sample(t.pos).rgb;
    float now = inkOf(color, d), tick = floor(clock(t.persist, d) * 24.0);
    float2 id = floor(px / 3.0);
    float r = hash(id);
    float3 light = lerp(a1, a2, hash(floor(px / float2(9.0, 18.0))) * 0.8);
    float4 outc = color;
    if (STYLE > 0) {
        Cells c = cells(t, d);
        float2 cell = c.of(px), in_ = px - c.at(cell);
        float3 l = letter(cell, t, d);
        float4 g = d.active_window_geometry * v.xyxy, p = pane(d);
        float4 empty = plain(t.backbuffer.Sample((p.xy + 3.0) / v));
        light = lerp(a1, a2, hash(cell) * 0.6);
        float3 white = lerp(light, float3(1.0), 0.6);
        float wait = saturate(l.x * 2.0 - 1.0), k = 1.0 - saturate(l.x * 2.0);
        bool inside = all(px >= g.xy) && all(px < g.xy + g.zw);
        if (inside && STYLE == 1 && l.x > 0.002) {
            // A block of light types. Where it was, the letter cools down.
            float head = 1.0 - smoothstep(1.0, 1.6, wait * g.z / (0.9 * EASE * pow((cell.x + 1.0) * c.size.x / g.z, EASE - 1.0) * c.size.x));
            float block = wait > 0.0 ? head * 0.9 : pow(1.0 - k, 4.0) * 0.30;
            float4 here = wait > 0.0 ? empty : float4(lerp(color.rgb, white, pow(1.0 - k, 1.5) * now), color.a);
            block *= step(1.0, in_.y) * step(in_.y, c.size.y - 1.0);
            outc = lerp(color, float4(lerp(here.rgb, wait > 0.0 ? white : light, block), max(here.a, block)), WRITE);
        } else if (inside && STYLE == 2) {
            // One straight bar goes over all new lines and leaves the text behind.
            float x = (px.x - g.x) / g.z, bar = 0.0, tail = 0.0;
            for (int i = -16; i <= 16; i++) {
                float3 n = letter(cell + float2(i, 0.0), t, d);
                if (n.x <= 0.002) continue;
                float off = (x - n.y) * g.z, near = 1.0 - smoothstep(13.0, 16.0, abs((n.y * g.z + g.x - c.at(cell + float2(i, 0.0)).x) / c.size.x));
                bar = max(bar, near * (1.0 - smoothstep(1.0, 2.2, abs(off))));
                tail = max(tail, near * (off < 0.0 ? exp(off / 26.0) : exp(-off / 4.0)));
            }
            float ahead = saturate(m.g * 2.0 - 1.0), cold = 1.0 - saturate(m.g * 2.0);
            if (m.g > 0.002 && now > 0.0) {
                float dim = now * 0.10 * step(0.5, frac(px.y / 3.0));
                outc = ahead > 0.0 ? float4(lerp(empty.rgb, light, dim), lerp(empty.a, 1.0, dim)) : float4(lerp(color.rgb, white, pow(1.0 - cold, 2.0) * now), color.a);
            }
            float lit = saturate(tail * 0.22 + bar);
            outc = lerp(color, float4(lerp(outc.rgb, lerp(light, float3(1.0), bar * 0.7), lit), max(outc.a, lit)), WRITE);
        } else if (inside && STYLE == 3 && l.x > 0.002 && l.z > 0.1) {
            // A drum of letters turns until the right one is there. The others
            // are letters from around it, or the same one mirrored.
            float turn = 6.0 * pow(l.x, 1.5), n = floor(turn), y = in_.y - smoothstep(0.3, 0.75, turn - n) * c.size.y;
            if (y < 0.0) {
                y += c.size.y;
                n += 1.0;
            }
            float2 from = cell, x = float2(in_.x, y);
            if (n > 0.5) {
                bool found = false;
                for (int i = 0; i < 3 && !found; i++) {
                    float2 other = cell + float2(floor((hash(cell + float2(n * 7.0, i * 31.0)) - 0.5) * 24.0), -floor(hash(cell + float2(i * 5.0, n * 13.0)) * 3.0));
                    if (letter(other, t, d).z > 0.5 && other.x != cell.x) {
                        from = other;
                        found = true;
                    }
                }
                if (!found) x.x = c.size.x - x.x;
            }
            float4 s = plain(t.backbuffer.Sample((c.at(from) + x) / v));
            float ink = inkOf(s, d) * lerp(1.0, saturate(2.4 * sin(3.14159 * in_.y / c.size.y)), saturate(turn));
            float4 there = float4(lerp(empty.rgb, lerp(light, white, 0.35), ink * 0.85), lerp(empty.a, 1.0, ink));
            outc = lerp(color, lerp(n > 0.5 ? there : lerp(empty, s, ink), there, saturate(turn * 1.5)), WRITE * smoothstep(0.0, 0.03, turn));
        } else if (inside && STYLE == 4) {
            // Slices of the line jump and snap into their place.
            float slice = floor(px.y / max(2.0, round(c.size.y / 6.0))), beat = floor(clock(t.persist, d) * 30.0);
            float jump = (hash(float2(slice, beat)) - 0.5) * c.size.x * 9.0;
            float3 n = letter(c.of(px + float2(jump, 0.0)), t, d);
            float hot = max(l.x, n.x);
            if (hot > 0.002) {
                float still = 1.0 - saturate(hot * 2.0), much = 1.0 - still;
                float2 to = px + float2(jump * much * much * step(0.35, hash(float2(slice, beat + 9.0)) + 0.4 * much), 0.0);
                float split = 2.5 * much;
                float3 a = plain(t.backbuffer.Sample((to - float2(split, 0.0)) / v)).rgb, b = plain(t.backbuffer.Sample((to + float2(split, 0.0)) / v)).rgb;
                float4 mid = plain(t.backbuffer.Sample(to / v));
                float gone = hot > 0.5 ? step(hash(float2(slice, beat + 3.0)), 0.75 * wait + 0.25) : 0.0;
                float4 cut = float4(a.r, mid.g, b.b, max(mid.a, empty.a));
                cut.rgb = lerp(cut.rgb, light, much * 0.35 * inkOf(mid, d));
                outc = lerp(color, lerp(cut, empty, gone), WRITE);
            }
        }
    } else if (m.g > 0.002 && now > 0.0) {
        float wait = saturate(m.g * 2.0 - 1.0), k = 1.0 - saturate(m.g * 2.0);
        float4 p = pane(d);
        float4 empty = plain(t.backbuffer.Sample((p.xy + 3.0) / v));
        float on = smoothstep(r - 0.18, r + 0.18, k * 1.36 - 0.18);
        float raster = 0.35 + 0.65 * step(0.5, frac(px.y / 3.0));
        float spark = step(0.86, hash(id + tick * 7.0)) * step(wait, 0.3);
        float plan = now * (0.20 * raster + 0.75 * spark) * (1.0 - 0.6 * wait);
        float4 ahead = float4(lerp(empty.rgb, light, plan), lerp(empty.a, 1.0, plan));
        float hot = pow(1.0 - k, 1.4) * 0.9;
        float4 here = float4(lerp(color.rgb, lerp(light, float3(1.0), 0.55), hot * now), color.a);
        outc = lerp(color, lerp(ahead, here, on), WRITE);
    }
    if (ERASE > 0.0 && m.g <= 0.002 && m.r - now > 0.02) {
        // Torn into bits that go out one by one.
        float left = m.r - now;
        float there = step(r * 0.95, left) * (0.35 + 0.65 * step(0.4, hash(id + tick)));
        float k = there * left * 0.62 * ERASE;
        outc = float4(lerp(outc.rgb, light, k), lerp(outc.a, 1.0, k));
    }
    return outc;
}

// ---- and with it the frame, the lattice, the light.
// Distance to the frame. The upper right and the lower left corner are cut.
float box(float2 p, float2 h, float c) {
    float2 q = abs(p) - h;
    float s = length(max(q, float2(0.0))) + min(max(q.x, q.y), 0.0);
    return max(s, (abs(p.x + p.y) - (h.x + h.y - c)) * 0.7071);
}
// Where on the way around the frame, in px, clockwise from the upper left.
float around(float2 p, float2 h) {
    float2 q = h - abs(p);
    if (q.y < q.x) return p.y > 0.0 ? p.x + h.x : 2.0 * h.x + 2.0 * h.y + (h.x - p.x);
    return p.x > 0.0 ? 2.0 * h.x + (h.y - p.y) : 4.0 * h.x + 2.0 * h.y + (p.y + h.y);
}
// The pattern behind the text: how much of it is here, and which part it is.
float3 pattern(float2 px) {
    float2 id = floor(px / 26.0), in_ = (frac(px / 26.0) - 0.5) * 26.0;
    if (BACK == 1) return float3(0.42 * (1.0 - smoothstep(0.4, 1.0, 13.0 - max(abs(in_.x), abs(in_.y)))), id);
    if (BACK == 2) {
        float2 s = float2(34.0, 58.89), a = (frac(px / s) - 0.5) * s, b = (frac(px / s + 0.5) - 0.5) * s;
        bool first = dot(a, a) < dot(b, b);
        float2 c = abs(first ? a : b);
        float to = 17.0 - max(c.x, dot(c, float2(0.5, 0.8660254)));
        return float3(0.50 * (1.0 - smoothstep(0.35, 1.1, to)), first ? floor(px / s) : floor(px / s + 0.5) + 91.0);
    }
    if (BACK == 3) return float3(0.34 * step(frac(px.y / 4.0), 0.26), 0.0, floor(px.y / 24.0));
    return float3(1.0 - smoothstep(0.45, 1.25, length(in_)), id);
}
float specks(float2 p, float cell, float r, float t) {
    float2 id = floor(p / cell);
    float a = hash(id), b = hash(id + 17.3);
    if (a > 0.42) return 0.0;
    float2 c = 0.5 + 0.32 * float2(sin(t * (0.3 + b * 0.4) + a * 40.0), cos(t * (0.24 + a * 0.5) + b * 40.0));
    return (1.0 - smoothstep(0.0, r, length(frac(p / cell) - c) * cell)) * (0.5 + 0.5 * sin(t * (0.6 + b) + b * 30.0));
}
// A wide band of light that passes over the window.
float band(float2 px, float2 v, float time) {
    float x = (frac((px.x + px.y * 0.6) / (v.x + v.y * 0.6) * 0.72 - time * 0.085) - 0.5) * 9.0;
    return exp(-x * x);
}
float4 hologram(float4 color, KittyTextures t, KittyCustomShaderData d) {
    float2 v = view(d), px = t.pos * v;
    float3 a1 = lin(ACCENT), a2 = lin(SECOND);
    float time = clock(t.persist, d), run = t.persist.Sample(texel(4, d)).r;
    float ink = inkOf(color, d), clear = 1.0 - ink;
    float3 add = float3(0.0);

    // What the letters give off, and the slow light.
    add += t.b.Sample(max(0.5 + t.pos * 0.5, float2(0.5) + 1.0 / v)).rgb * (0.35 + 0.65 * clear);

    // A lattice that a passing band and the pointer light up.
    if (LATTICE > 0.0 && clear > 0.0) {
        float3 there = pattern(px);
        float spot = there.x;
        float2 id = there.yz;
        if (spot > 0.0) {
            float2 to = px - d.mouse_pos.xy * v;
            float by = (1.0 - d.mouse_pointer_hidden) * exp(-dot(to, to) / 15000.0);
            float twinkle = pow(max(0.0, sin(time * (0.4 + hash(id)) + hash(id + 3.0) * 60.0)), 24.0);
            add += spot * clear * LATTICE * (a2 * 0.030 + a1 * (0.17 * band(px, v, time) + 0.42 * by + 0.20 * twinkle));
        }
        add += clear * LATTICE * (a1 * specks(px + float2(time * 5.0, time * 4.0), 170.0, 2.4, time) * 0.16
                                + a2 * specks(px + float2(-time * 3.0, time * 2.5) + 400.0, 110.0, 1.7, time) * 0.13);
    }

    // The frame, with the measures of holo.frag.
    float hot = 0.0, beam = 0.0;
    float4 at = float4(t.persist.Sample(texel(1, d)).xy, t.persist.Sample(texel(2, d)).xy) * v.xyxy;
    float open = UNFOLD > 0.0 ? saturate(time / UNFOLD) : 1.0;
    float span = smoothstep(0.0, 0.40, open), wide = smoothstep(0.36, 1.0, open);
    wide = 1.0 - pow(1.0 - wide, 2.0);
    float2 full = at.zw * 0.5 - INSET, p = px - at.xy - at.zw * 0.5;
    float2 h = float2(max(2.0, full.x * span), lerp(1.2, full.y, wide));
    float cut = CUT * wide, s = box(p, h, cut);
    float2 q = h - abs(p);
    if (s > -64.0) {
    float edge = 1.0 - smoothstep(0.0, 1.0, abs(s + 0.5) - 0.1);
    float corner = step(q.x + q.y, min(30.0, min(h.x, h.y) * 0.5) + cut * 0.6);
    float side = step(abs(p.y), min(22.0, h.y * 0.2)) * step(q.x, 7.0);
    float thick = (1.0 - smoothstep(0.0, 1.0, abs(s + 1.2) - 0.9)) * max(corner, side) * wide;
    float line_ = max(edge * 0.30, thick * 0.80);

    // While a command runs, two lights run around the frame. When it is done,
    // light goes from the lower middle both ways up and meets at the top.
    float length_ = 4.0 * (h.x + h.y), way = around(p, h), near = exp(-abs(s + 0.5) * 0.30);
    if (run > 0.003) {
        float tail = frac((time * 0.24 - way / length_) * 2.0) * length_ * 0.5;
        hot += run * (exp(-tail / 150.0) * max(edge, thick) + near * exp(-tail / 34.0) * 0.55);
    }
    float done = d.active_window_command_state_age;
    if (MOTION > 0.0 && d.active_window_command_running < 0.5 && done >= 0.0 && done < 1.1 && d.active_window_alternate_screen < 0.5) {
        float from = abs(frac((way - 3.0 * h.x - 2.0 * h.y) / length_ + 0.5) - 0.5) * 2.0;
        float gone = from - smoothstep(0.0, 1.0, done / 0.75) * 1.15;
        float fade = 1.0 - smoothstep(0.65, 1.1, done);
        hot += fade * (gone < 0.0 ? exp(gone * 5.0) : exp(-gone * 60.0)) * (max(edge, thick) * 0.85 + near * 0.22);
    }
    float alone = 0.55 + 0.45 * hash(floor(px));
    float inner = s < 0.0 ? exp(s * 0.10) * 0.045 * (1.0 + 1.6 * run) : 0.0;
    float outer = s > 0.0 ? exp(-s * 0.42) * 0.10 : 0.0;
    beam = saturate(line_ * (0.85 + 0.5 * band(px, v, time))) * FRAME;
    add += lerp(a1, a2, saturate(0.5 - p.y / max(at.w, 1.0))) * (inner + outer) * wide * clear * FRAME * alone;
    }

    // The cursor leaves a blade of light where it went.
    [ForceUnroll]
    for (int i = 0; i < 3; i++) {
        float age = d.cursor_trail_history_age[0][i];
        if (TRAIL <= 0.0 || open < 1.0 || age < 0.0 || age > 0.24) continue;
        float4 f = d.cursor_trail_history_from[i] * v.xxyy, g = d.cursor_trail_history_to[i] * v.xxyy;
        float2 a = float2(f.x + f.y, f.z + f.w) * 0.5, b = float2(g.x + g.y, g.z + g.w) * 0.5;
        float2 back = lerp(a, b, smoothstep(0.03, 0.24, age)), tip = lerp(a, b, 1.0 - pow(1.0 - saturate(age / 0.12), 3.0));
        float2 e = tip - back;
        float u = saturate(dot(px - back, e) / max(dot(e, e), 0.01));
        float off = length(px - back - e * u), tall = abs(g.z - g.w) * lerp(0.05, 0.30, u * u);
        float core = 1.0 - smoothstep(tall - 1.0, tall + 0.6, off);
        hot += TRAIL * u * u * (1.0 - smoothstep(0.10, 0.24, age)) * (core * 0.62 + exp(-off * 0.22) * 0.20) * (1.0 - 0.45 * ink);
    }
    float4 c = color;
    // The window itself opens with the frame.
    if (open < 1.0) {
        float seen = 1.0 - smoothstep(-1.0, 1.0, s);
        bool mine = all(px >= at.xy) && all(px < at.xy + at.zw);
        if (mine) {
            c *= float4(float3(1.0), lerp(seen, 1.0, smoothstep(0.9, 1.0, open)));
            float line2 = 1.0 - smoothstep(0.0, 1.6, s);
            float white = pow(1.0 - wide, 4.0) * line2 * step(0.001, open);
            float tips = (1.0 - smoothstep(0.34, 0.5, open)) * exp(-abs(length(p * float2(1.0, 1.6)) - h.x) * 0.10) * exp(-abs(p.y) * 0.22);
            // A scan head on both opening edges.
            float scan = exp(-abs(q.y) * 0.16) * step(s, 0.0) * wide * (1.0 - smoothstep(0.80, 1.0, wide));
            hot += white + tips + scan * 0.55;
        } else {
            c.a *= smoothstep(0.5, 1.0, open);
        }
    }
    float grain = (hash(px + frac(time) * 61.0) - 0.5) / 255.0; // hides steps in the dark light
    float strong = saturate(beam);
    c = float4(lerp(c.rgb, a1, strong), max(c.a, strong));
    float lit = saturate(hot) * (FRAME > 0.0 ? 1.0 : 0.0);
    c = float4(lerp(c.rgb, lerp(a1, float3(1.0), 0.65 * lit), lit), max(c.a, lit));
    // Light adds to what is behind the window too.
    float more = max(add.x, max(add.y, add.z));
    float alpha = saturate(c.a + more * 0.35 * step(0.001, c.a));
    c.rgb = (c.rgb * c.a + add * step(0.001, c.a)) / max(alpha, 0.001);
    return float4(max(c.rgb + grain * step(0.001, alpha) * clear, float3(0.0)), alpha);
}

// ---- 5: a bell tears the picture for a moment.
float4 torn(float4 color, KittyTextures t, KittyCustomShaderData d) {
    float2 v = view(d), px = t.pos * v;
    float4 w = d.bell_window_geometry * v.xyxy;
    if (any(px < w.xy - 14.0) || any(px > w.xy + w.zw + 14.0)) return color;
    float k = pow(1.0 - t.animation_progress, 1.6) * GLITCH, tick = floor(t.animation_progress * 9.0);
    float row = floor(px.y / 7.0), r = hash(float2(row, tick));
    float shift = step(0.72, r) * (hash(float2(tick, row)) - 0.5) * 22.0 * k;
    float split = (1.0 + 2.0 * step(0.72, r)) * 1.6 * k;
    float4 mid = plain(t.backbuffer.Sample((px + float2(shift, 0.0)) / v));
    float4 l = plain(t.backbuffer.Sample((px + float2(shift - split, 0.0)) / v));
    float4 o = plain(t.backbuffer.Sample((px + float2(shift + split, 0.0)) / v));
    float4 c = float4(l.r, mid.g, o.b, max(mid.a, max(l.a, o.a)));
    float rim = exp(-min(min(px.x - w.x + 14.0, w.x + w.z + 14.0 - px.x), min(px.y - w.y + 14.0, w.y + w.w + 14.0 - px.y)) * 0.075);
    float bar = step(0.92, r) * 0.05;
    float add = k * (rim * 0.26 + bar);
    return float4(lerp(c.rgb, lin(ALARM), saturate(add)), max(c.a, saturate(add)));
}

public float4
fragment_main(float4 color, KittyTextures t, KittyCustomShaderData d) {
    color = color.a > 0.001 ? color : float4(0.0);
    if (STAGE == 0) return ask(t, d);
    if (STAGE == 1) return remember(color, t, d);
    if (STAGE == 2) return keep(t, d);
    if (STAGE == 3) return glowing(t, d);
    if (STAGE == 4) return hologram(written(color, t, d), t, d);
    if (STAGE == 5) return torn(color, t, d);
    if (STAGE == 6) return compared(t, d);
    if (STAGE == 7) return letters(t, d);
    // A tick asks for the next frame, and says that it runs. It starts at 0.
    return float4(t.animation_progress <= 0.0 ? 1.0 : t.animation_progress, 1.0, 1.0, 1.0);
}
