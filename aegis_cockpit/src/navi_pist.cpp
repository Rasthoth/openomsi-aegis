// AEGIS Navi, design "Pist": the road at night seen from above like a runway, everything is made of lamps
#include "navi.h"
#include "format.h"
#include "nav_map_view.h"
#include <algorithm>

namespace {
constexpr float PI = 3.14159265f, FR = 6;
constexpr Col kInk = rgb(0xFFFFFF), kSoft = rgb(0xD2D8E0);
float soft(float t) { t = 1 - sat(t); return 1 - t * t * t; }
float hill(float v) { return std::exp(-v * v); }
}

// the edge of the picture and the place of the numbers stay free. a side without numbers belongs to the road
float Navi::fade(const Q& q) const {
    const float dx = std::fabs(q.x - cam_.cx), dy = q.y - cam_.by;
    const bool used = q.x < cam_.cx ? has(SPEED) || has(LIMIT) : has(LATE);
    return (1 - smooth(0.6f, 1, std::hypot(dx / 238, dy / (dy > 0 ? 74.f : 228.f)))) * (used ? 1 - smooth(70, 98, dx) * smooth(-72, -46, dy) : 1);
}

void Navi::pist(Gfx& g, const CockpitFrame& f) {
    const int hx = pos_ % 3 - 1, vy = pos_ < 3 ? -1 : 1;
    const float inn = soft(e_ / 1.25f) * smooth(0, 1, slide_), off = (1 - inn) * 250;
    const float cx0 = hx ? (hx > 0 ? U_ - 262 : 262) : U_ / 2, by0 = vy > 0 ? V_ - 62 : 262, cx = cx0 + hx * off, by = by0 + (hx ? 0 : vy * off);
    camera(cx, by, -hx * 0.26f - (1 - soft(e_ / 1.7f)) * hx * 0.7f, 425, 1);
    const float A = smooth(0, 0.5f, inn), warn = sat(std::max(f.lit.fcw, f.lit.brake)), dim = 1 - 0.8f * smooth(0.2f, 0.9f, warn);
    const float lane = std::max(f.lit.lane[0], f.lit.lane[1]), risk = std::max(f.lit.risk[0], f.lit.risk[1]), cal = 1 - 0.55f * std::max(lane, risk * 0.6f), T = now_;
    const NaviPal pal = tone(0);
    auto lit = [&](float d) { return e_ > 20 ? 1.f : smooth(0, 0.28f, e_ - 0.3f - d / 125); };       // lamps come on one after the other
    auto flash = [&](float d) { return e_ > 20 ? 0.f : 1.2f * hill((e_ - 0.42f - d / 125) * 7); };
    constexpr float kReach = 235;

    // ---- road edges: a thin line, lamps every 8 m where we drive
    struct Bucket { Com<ID2D1PathGeometry> p; Com<ID2D1GeometrySink> s; } bk[7];
    std::vector<NaviPt> close;
    for (float d = -20; d < std::min(way_.back().d, kReach); d += 6) close.push_back(P(d));
    roads(f, kReach, [&](const NaviPt& a, const NaviPt& b, bool) {
        const float L = b.d - a.d;
        if (L < 0.01f) return;
        ++lines;
        if (!g.light) {
            const int n = std::max(1, (int)std::ceil(L / 14));
            Q p = at(a.x, a.y);
            for (int i = 1; i <= n; ++i) {
                const float t = (float)i / n;
                const NaviPt w{a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t};
                const Q q = at(w.x, w.y);
                const float k = std::min(fade(p), fade(q)) * dim * lit(std::hypot(w.x, w.y));
                const int z = (int)(k * 6.99f);
                if (z > 0) {
                    if (!bk[z].p && (FAILED(g.fac->CreatePathGeometry(&bk[z].p)) || FAILED(bk[z].p->Open(&bk[z].s)))) return;
                    bk[z].s->BeginFigure({p.x, p.y}, D2D1_FIGURE_BEGIN_HOLLOW); bk[z].s->AddLine({q.x, q.y}); bk[z].s->EndFigure(D2D1_FIGURE_END_OPEN);
                }
                p = q;
            }
        }
        for (float d = std::ceil(a.d / 8) * 8; d <= b.d; d += 8) {
            const float t = (d - a.d) / L, x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t, r = std::hypot(x, y);
            const Q q = at(x, y);
            if (q.z < 1.1f && std::fmod(d, 16.f) > 1) continue;                                      // far away every second one is enough
            const float k = fade(q) * A * dim * lit(r);
            if (k < 0.05f) continue;
            float m = 1e9f;
            for (auto& c : close) m = std::min(m, std::hypot(c.x - x, c.y - y));
            const float in = route_ ? 1 - smooth(9, 22, m) : 1 - smooth(40, 90, r);
            if (in < 0.05f) continue;
            led(g, q.x, q.y, std::clamp(q.z * 0.17f, 0.8f, 2.f), tone(r).edge, k * in * 0.85f, 0.45f + flash(r));
        }
    });
    for (int i = 1; i < 7; ++i) if (bk[i].s && SUCCEEDED(bk[i].s->Close())) g.stroke(bk[i].p.Get(), op(pal.edge, A * 0.62f * (i + 0.5f) / 7), 1.1f);
    // the lane line we cross
    for (int i = 0; i < 2; ++i) if (f.lit.lane[i] > 0.02f) for (float d = -14; d < 46; d += 3) {
        const Q p[2] = {on(d, i ? 1.8f : -1.8f), on(d + 2, i ? 1.8f : -1.8f)};
        bar(g, p, 2, std::clamp(p[0].z * 0.34f, 1.6f, 3.f), pal.warn, fade(p[0]) * A * f.lit.lane[i] * (0.55f + 0.45f * std::sin(T * 9 - d * 0.35f)), 1);
    }

    // ---- stops: a lit bay at the kerb and a line where the front of the bus should be
    const float kerb = f.nav.w.map && f.nav.w.map->lht ? -1.f : 1.f;
    for (auto& s : stops_) {
        const float d = s.d - FR, k = A * dim * cal * lit(s.d);
        if (s.d < -8 || s.d > std::min(kReach, reach_)) continue;
        const NaviPal t = tone(s.d);
        const Q c[4] = {on(s.d - 15, 2.3f * kerb), on(s.d + 1, 2.3f * kerb), on(s.d + 1, 5 * kerb), on(s.d - 15, 5 * kerb)};
        const float a = fade(c[1]) * k;
        if (a < 0.02f) continue;
        g.emit = 0.12f; shape(g, c, 4, op(t.main, a * (s.next ? 0.34f : 0.16f))); g.emit = 0;
        const float near_ = s.next ? 1 - smooth(20, 75, d) : 0;
        for (int i = 0; i < 6; ++i) {
            const Q p[2] = {on(s.d - 14 + i * 2.7f, 2.45f * kerb), on(s.d - 12.4f + i * 2.7f, 2.45f * kerb)};
            const float w = 0.5f + 0.5f * std::sin(T * 6 - i * 1.05f), q = near_ * w * w;
            bar(g, p, 2, std::clamp(p[0].z * 0.3f, 1.f, 2.4f), mix(t.main, t.hi, q), a * (s.next ? 0.8f + 0.2f * q : 0.5f), s.next ? 0.5f + q : 0.2f);
        }
        if (s.next && d < 95) { const Q p[2] = {on(s.d, -1.35f), on(s.d, 1.7f)}; bar(g, p, 2, std::clamp(p[0].z * 0.42f, 1.6f, 3.4f), mix(t.main, t.hi, held_), fade(p[0]) * k * (1 - smooth(45, 95, d)), 1.1f); }
    }

    // ---- the way: bars in the road, a pulse runs ahead. it is dark behind a closed light
    const bool red = closed();
    const float wave = FR + std::fmod(T * 62, 210.f), since = light_ == 1 ? goT_ : 9, block = warn > 0.1f && f.warn && f.warnKind ? danger(f) : 1e9f;
    if (route_) {
        const double phase = std::fmod(from_ - leadLen_, 5.0);            // bars stay where they are while we drive over them
        for (float d = FR + 1 + (float)(5 - std::fmod(phase + FR + 1 + 5, 5.0)); d < std::min(kReach, reach_); d += 5) {
            if (d < FR + 0.5f) continue;
            const NaviPt m = P(d);
            if (m.brk) continue;
            const bool hold = red && d > lightD_ - 1;
            bool bend = false;
            for (auto& b : bends_) bend = bend || (d > b.a && d < b.b);
            const float on1 = run_ < 0 ? lit(d + 70) * 0.26f : run_ > 20 ? 1 : lerp(0.26f * (1 - smooth(0, 0.4f, run_)), 1, smooth(0, 0.25f, run_ - 0.75f - d / 170));
            const float rl = since < 2.2f ? hill((d - lightD_ - since * 85) / 16) : 0, p = hold || (run_ >= 0 && run_ < 2) || run_ < 0 || !sure_ ? 0 : hill((d - wave) / 11);
            const Q a = at(m.x, m.y);
            const float k = fade(a) * A * on1 * (d < block && block < 1e8f ? 1 - warn : dim) * cal * (hold ? 0.3f : lerp(0.78f, 1, std::max(p, rl))) * (sure_ ? 1 : 0.5f);
            if (k < 0.02f) continue;
            const Col c = mix(mix(tone(d).white, tone(d).main, 0.22f), pal.go, rl);
            const float w = std::clamp(a.z * lerp(0.46f, 0.58f, p), 1.4f, 5.6f);
            if (bend) { const Q q[3] = {on(d - 0.7f, -1.25f), on(d + 1.5f), on(d - 0.7f, 1.25f)}; bar(g, q, 3, w * 0.8f, c, k, (hold ? 0.1f : 0.45f) + p); }
            else { const Q q[2] = {a, on(d + 2.5f)}; bar(g, q, 2, w, c, k, (hold ? 0.1f : 0.42f) + p * 1.1f + rl); }
        }
    }

    // ---- others on the road: body, white lamps in front, red ones behind
    const float h = f.hdg * PI / 180, sh = std::sin(h), ch = std::cos(h);
    for (auto& v : f.cars) {
        const float x = v.rx * ch + v.ry * sh, y = -v.rx * sh + v.ry * ch;
        float fv;
        if (!front(x, y, fv) || std::hypot(x, y) > 190) continue;
        const float th = h + v.rh, ts = std::sin(th), tc = std::cos(th), l = std::max(v.l, 3.6f) / 2, w = std::max(v.w, 1.7f) / 2, hi = v.bus ? 2.9f : 1.4f;
        auto q = [&](float u, float s, float z) { return at(x + ts * u + tc * s, y + tc * u - ts * s, z); };
        const Q m = q(0, 0, 0);
        const int side = v.rx < 0 ? 0 : 1;
        const bool beside = std::fabs(v.rx) > 1.4f && std::fabs(v.rx) < 5.6f && v.ry > -16 && v.ry < 5 && f.lit.risk[side] + f.lit.near_[side] > 0.3f;
        if (!beside && !has(CARS) && !(warn > 0.05f && f.warnKind == 1 && v.ry > FR && std::fabs(v.rx) < 2.6f)) continue;       // the one we are warned of always shows
        const float a = fade(m) * A * v.a * (beside ? 1 : lerp(0.35f, 1, dim)) * lit(std::hypot(x, y));
        if (a < 0.02f) continue;
        const Col hot = f.lit.risk[side] > 0.3f ? pal.red : pal.warn;
        const bool away = std::cos(v.rh) > 0;                                                         // we see its back
        const float bkx = away ? -l : l;
        const Q g0[4] = {q(l, -w, 0), q(l, w, 0), q(-l, w, 0), q(-l, -w, 0)}, g1[4] = {q(bkx, -w, 0), q(bkx, w, 0), q(bkx, w, hi), q(bkx, -w, hi)}, g2[4] = {q(l * 0.92f, -w * 0.86f, hi), q(l * 0.92f, w * 0.86f, hi), q(-l * 0.92f, w * 0.86f, hi), q(-l * 0.92f, -w * 0.86f, hi)};
        shape(g, g0, 4, rgb(0x080B11, a * 0.42f));
        shape(g, g1, 4, rgb(0x788292, a * 0.8f));
        if (beside) { glow(g, m.x, m.y, m.z * 4, hot, a * 0.6f); g.emit = 0.35f; }
        shape(g, g2, 4, beside ? op(hot, a * 0.85f) : rgb(0xDAE0EA, a * 0.8f));
        g.emit = 0;
        const float r = std::clamp(m.z * 0.19f, 0.65f, 1.5f);
        for (float b : {-w * 0.8f, w * 0.8f}) { const Q u = q(bkx, b, 0.7f); led(g, u.x, u.y, r * (v.brake ? 1.35f : 1), away ? pal.red : rgb(0xFFFAEE), a * (away && !v.brake ? 0.75f : 1), v.brake ? 1.5f : 0.6f); }
    }
    if (warn > 0.05f && f.warnKind == 2) {
        const NaviPt w = P(block < 1e8f ? block : 15.f);
        const Q b = at(w.x, w.y), t = at(w.x, w.y, 1.9f);
        const float k = std::max(b.y - t.y, 9.f), a = A * warn, st = std::sin(T * 8) * k * 0.16f;
        glow(g, b.x, b.y - k * 0.5f, k * 1.6f, pal.red, a * 0.55f);
        g.emit = 0.3f;
        g.line(b.x, b.y - k * 0.72f, b.x, b.y - k * 0.4f, op(kInk, a), k * 0.2f); g.line(b.x - st, b.y, b.x, b.y - k * 0.4f, op(kInk, a), k * 0.2f); g.line(b.x + st, b.y, b.x, b.y - k * 0.4f, op(kInk, a), k * 0.2f);
        g.disc(b.x, b.y - k, k * 0.15f, op(kInk, a));
        g.emit = 0;
    }
    // the distance in front of us: rungs that run towards the bus
    if (warn > 0.03f && block < 1e8f) for (float d = 1.2f; d < std::min(block - FR, 40.f) - 0.4f; d += 2.1f) {
        const Q p[2] = {on(FR + d, -1.45f), on(FR + d, 1.45f)};
        const float s = 0.5f + 0.5f * std::sin(T * 8 + d * 0.9f);
        bar(g, p, 2, std::clamp(p[0].z * 0.42f, 1.8f, 3.8f), f.warn > 1 ? pal.red : pal.warn, A * warn * (0.45f + 0.55f * s * s) * fade(p[0]), 1.2f);
    }
    pistBus(g, f, A);
    // light: a row of lamps across our lane
    if (light_ && lightA_ > 0.02f && lightD_ > 1 && lightD_ < kReach) {
        const Col c = light_ == 1 ? pal.go : light_ == 2 || light_ == 6 ? pal.warn : light_ == 5 ? kInk : pal.red;
        const float a = fade(on(lightD_)) * A * dim * cal * lightA_ * (run_ < 0 ? 0.5f : 1) * (light_ == 1 && goT_ > 1.6f ? 0.75f : 1);
        for (int i = 0; i < 7; ++i) { const Q p = on(lightD_, -1.62f + i * 0.54f, 0.9f); led(g, p.x, p.y, std::clamp(p.z * 0.21f, 0.95f, 2.3f), c, a, red ? 1.25f : 0.8f); }
        if (red && lightSec_ > 0 && lightD_ < 80) { const Q p = on(lightD_, -2.2f, 0.9f); txt(g, num(lightSec_), p.x - 7, p.y + 7, 21, 600, mix(c, kInk, 0.3f), a, RIGHT, 0, 0.25f); }
    }
    pistRing(g, f, cx, by, A);
    const float pan = g_ < 0 ? 0 : smooth(0.5f, 1.2f, g_);
    pistStops(g, f, cx, by, A * pan * cal * (1 - smooth(0.05f, 0.4f, warn)));
    pistDeck(g, f, cx, by, A * pan, dim * cal);
    // the warning over everything
    const float wa = A * smooth(0.15f, 0.8f, warn);
    if (wa > 0.02f && f.warn) {
        const Say w = warning(f);
        const Col c = f.warn > 1 ? pal.red : pal.warn;
        const float y = by - 150, k = std::min(1.f, 380 / std::max(1.f, wid(g, w.big, 27, 700))), tw = wid(g, w.big, 27 * k, 700), x = cx - tw / 2 + 16;
        triangle(g, x - 24, y - 9, 29 * (1 + 0.04f * std::sin(T * (f.warn > 1 ? 14.f : 6.f))), c, wa);
        txt(g, w.big, x, y, 27 * k, 700, kInk, wa, LEFT, 0, 0.12f);
        txt(g, w.small, cx, y + 21, 15, 500, mix(c, kInk, 0.86f), wa, CENTER, 440);
    }
    const float s = A * std::max(lane, risk) * (1 - warn);
    if (s > 0.02f) {
        const bool r = f.lit.risk[1] + f.lit.lane[1] > f.lit.risk[0] + f.lit.lane[0];
        txt(g, sides(f), cx + (r ? 34 : -34), by - 78, 17, 600, mix(risk > 0.3f ? pal.red : pal.warn, kInk, 0.45f), s, r ? LEFT : RIGHT, 0, 0.2f);
    }
    if (g_ < 2.6f) pistStart(g, f, cx0, by0);
}

// ---- our bus
void Navi::pistBus(Gfx& g, const CockpitFrame& f, float A) {
    const float h = f.hdg * PI / 180, c = std::cos(h), s = std::sin(h), w = 1.27f, H = 3, warn = sat(std::max(f.lit.fcw, f.lit.brake));
    const NaviPal pal = tone(0);
    auto q = [&](float u, float l, float z) { return at(s * u + c * l, c * u - s * l, z); };
    if (run_ >= 0 || e_ > 1.2f) {
        const Q a = q(6, 0, 0), b = q(30, 0, 0);
        const D2D1_POINT_2F p[4] = {{q(6, -1.1f, 0).x, q(6, -1.1f, 0).y}, {q(6, 1.1f, 0).x, q(6, 1.1f, 0).y}, {q(30, 4.4f, 0).x, q(30, 4.4f, 0).y}, {q(30, -4.4f, 0).x, q(30, -4.4f, 0).y}};
        Com<ID2D1PathGeometry> path; Com<ID2D1GeometrySink> k;
        if (!g.light && SUCCEEDED(g.fac->CreatePathGeometry(&path)) && SUCCEEDED(path->Open(&k))) {
            k->BeginFigure(p[0], D2D1_FIGURE_BEGIN_FILLED); k->AddLines(p + 1, 3); k->EndFigure(D2D1_FIGURE_END_CLOSED); k->Close();
            const Col l = rgb(0xFFF7E2);
            g.fill(path.Get(), g.lin(a.x, a.y, b.x, b.y, {{0, op(l, 0.26f * A * (run_ >= 0 ? 1 : 0.35f) * (1 - warn))}, {1, op(l, 0)}}));
        }
    }
    const Q under[4] = {q(6.7f, -1.9f, 0), q(6.7f, 1.9f, 0), q(-6.7f, 1.9f, 0), q(-6.7f, -1.9f, 0)}, left[4] = {q(6, -w, 0), q(-6, -w, 0), q(-6, -w, H), q(6, -w, H)}, right[4] = {q(6, w, 0), q(-6, w, 0), q(-6, w, H), q(6, w, H)};
    const Q back[4] = {q(-6, -w, 0), q(-6, w, 0), q(-6, w, H), q(-6, -w, H)}, glass[4] = {q(-6, -w * 0.8f, 1.5f), q(-6, w * 0.8f, 1.5f), q(-6, w * 0.8f, 2.6f), q(-6, -w * 0.8f, 2.6f)}, roof[6] = {q(6, -w * 0.9f, H), q(5.6f, -w, H), q(-6, -w, H), q(-6, w, H), q(5.6f, w, H), q(6, w * 0.9f, H)};
    shape(g, under, 4, rgb(0x04070C, 0.38f * A));
    shape(g, left, 4, rgb(0x606A7C, A)); shape(g, right, 4, rgb(0x4A5363, A)); shape(g, back, 4, rgb(0x3A4250, A)); shape(g, glass, 4, rgb(0x121720, A));
    g.emit = 0.16f; shape(g, roof, 6, rgb(0xE8ECF2, A)); g.emit = 0;
    for (float a : {3.6f, -3.4f}) { const Q p[4] = {q(a + 1.1f, -0.7f, H + 0.15f), q(a + 1.1f, 0.7f, H + 0.15f), q(a - 1.1f, 0.7f, H + 0.15f), q(a - 1.1f, -0.7f, H + 0.15f)}; shape(g, p, 4, rgb(0x96A0B0, A * 0.75f)); }
    const float z = q(0, 0, 0).z, brk = f.lamp[L_SB];
    for (float l : {-w * 0.82f, w * 0.82f}) { const Q u = q(-6, l, 0.75f); led(g, u.x, u.y, std::clamp(z * 0.2f, 1.f, 1.7f) * (1 + 0.35f * brk), pal.red, A * (e_ > 1.4f ? lerp(0.6f, 1, brk) : 0.15f), 0.4f + 1.3f * brk); }
    for (int i = 0; i < 2; ++i) if (f.lamp[i ? L_RIGHT : L_LEFT] > 0.05f) for (float u : {5.7f, -5.8f}) { const Q p = q(u, (i ? w : -w) * 1.03f, 1); led(g, p.x, p.y, 1.7f, pal.warn, A * f.lamp[i ? L_RIGHT : L_LEFT], 1.7f); }
}

// ---- lamps around the bus. before the engine runs they are the big ring around the whole navigation
void Navi::pistRing(Gfx& g, const CockpitFrame& f, float cx, float by, float A) {
    const float warn = sat(std::max(f.lit.fcw, f.lit.brake)), T = now_;
    if (g_ > 1.2f && alertLevel(f) < 0.02f && f.lit.near_[0] + f.lit.near_[1] < 0.02f) return;
    const float big = g_ < 0 ? soft((c_ - 0.45f) / 1.1f) : 1 - smooth(0, 1, g_), tw = std::fmod(e_ * 0.9f, 1.f), h = f.hdg * PI / 180;
    const NaviPal pal = tone(0);
    constexpr int N = 56;
    (void)tw;
    for (int i = 0; i < N; ++i) {
        const float a = (float)i / N * 2 * PI, wx = 5.2f * std::sin(a), wy = 9.6f * std::cos(a);
        const Q q = at(std::sin(h) * wy + std::cos(h) * wx, std::cos(h) * wy - std::sin(h) * wx);
        const float x = lerp(q.x, cx + std::sin(a) * 250, big), y = lerp(q.y, by - std::cos(a) * 54 + 6, big);
        Col c = mix(pal.white, pal.main, 0.35f);
        float al = 0, gl = 0.4f;
        if (g_ < 1.2f) {
            float d = (c_ - 1.1f) / 1.35f - std::fmod(a + PI, 2 * PI) / (2 * PI);
            const bool calm = g_ >= 0 || c_ > 2.7f;
            if (calm) { d = std::fmod(T * 0.22f - a / (2 * PI), 1.f); if (d < 0) d += 1; }
            const float tr = d < 0 ? 0 : std::exp(-d * (calm ? 6.f : 9.f));
            al = (0.2f * smooth(0.5f, 1.3f, c_) + tr * 0.95f) * (g_ >= 0 ? 1 - smooth(0.7f, 1.15f, g_) : 1); gl = 0.2f + tr * 1.5f;
        }
        const float deg = std::fmod(a * 180 / PI + 180, 360.f) - 180, F = std::fabs(deg);
        if (warn > 0.02f && f.warn) { const float k = warn * (1 - smooth(f.warn > 2 ? 75.f : 38.f, f.warn > 2 ? 110.f : 62.f, F)); if (k > al) { al = k * (0.7f + 0.3f * std::sin(T * (f.warn > 1 ? 15.f : 8.f))); c = f.warn > 1 ? pal.red : pal.warn; gl = 1.2f; } }
        const int s = deg < 0 ? 0 : 1;
        const float rk = f.lit.risk[s], b = std::max(rk, f.lit.near_[s] * 0.85f) * (1 - smooth(32, 58, std::fabs(F - 100))), l = f.lit.lane[s] * (1 - smooth(26, 52, std::fabs(F - 72)));
        if (b > al) { al = b; c = rk > 0.3f ? pal.red : pal.warn; gl = 1.1f; }
        if (l > al) { al = l; c = pal.warn; gl = 1; }
        led(g, x, y, lerp(1.55f, 1.7f, big), c, A * al, gl);
    }
}

// ---- stops with their names on a little flag
void Navi::pistStops(Gfx& g, const CockpitFrame& f, float cx, float by, float A) {
    if (A < 0.02f || !has(STOP) || !f.slow.duty || f.slow.done) return;
    const float kerb = f.nav.w.map && f.nav.w.map->lht ? -4.4f : 4.4f, py0 = 1e9f, end = std::min(190.f, way_.back().d);
    const float side = pos_ % 3 == 0 ? 420 : pos_ % 3 == 1 ? 330 : 252;                               // room on the right
    float py = py0;
    const int n = std::max(1, std::min((int)stops_.size(), 3));
    for (int i = 0; i < n; ++i) {
        const bool nx = !i, have = i < (int)stops_.size();
        const std::string& name = nx ? nextName_ : stops_[i].name;
        const bool lost = !have && !route_;                 // no way to it known: the flag stands on its own, without a pole
        if (name.empty() || (lost && !nx)) continue;
        const float d = have ? stops_[i].d : 1e9f;
        const NaviPal t = tone(d);
        Q b = on(std::min(d, end), kerb);
        const bool hid = d > end || fade(b) < 0.22f;
        if (!nx && hid) continue;
        if (lost) b = {cx + 40, by - 78, 1};
        float a = nx ? A * flagA_ : A;
        if (a < 0.02f) continue;
        if (hid && !lost) for (float u = end; u > 8; u -= 6) { b = on(u); if (fade(b) > 0.3f) break; }          // too far: the flag stands where the road leaves the picture
        if (!nx) a *= smooth(0.1f, 0.4f, fade(b)) * 0.9f;
        const float s = nx ? 18 : 11, tw = nx ? wid(g, name, 17.5f, 600, 250) : wid(g, name, 13, 400, 170);
        float lx = std::clamp(b.x + (nx ? 6 : 4), cx - 58, std::max(cx - 57, cx + side - tw - s * 1.4f)), ly = std::max(std::min({b.y - (nx ? 30 : 20), by - 92, py - (nx ? 0 : 25)}), by - 212);
        if (ly > py - 20) break;
        if (std::fabs(lx - cx) < 30 && nx && d < 60) lx = std::max(lx, cx + 24);
        if (flagN_[i] != name) { flagN_[i] = name; flagX_[i] = lx; flagY_[i] = ly; }
        else if (!g.light) { const float k = 1 - std::exp(-dt_ * 9); flagX_[i] += (lx - flagX_[i]) * k; flagY_[i] += (ly - flagY_[i]) * k; }
        lx = flagX_[i]; ly = flagY_[i];
        py = ly - (nx ? 14 : 0);
        g.emit = 0.3f;
        if (lost) {}
        else if (b.x > lx + 34) g.line(b.x, b.y, std::min(b.x, lx + s * 1.4f + tw), ly + (nx ? 19 : 5), op(t.hi, a * 0.95f), 1.25f);
        else g.line(b.x, b.y, lx - 1, ly, op(t.hi, a * 0.95f), 1.25f);
        g.emit = 0;
        if (!hid) led(g, b.x, b.y, nx ? 2.f : 1.3f, t.main, a, nx ? 1.f : 0.4f);
        if (nx) glow(g, lx + 10, ly - 9, 26, t.main, a * 0.5f);
        // the flag, a bus on it
        g.push(D2D1::Matrix3x2F(1, 0, -0.2f, 1, 0, 0) * D2D1::Matrix3x2F::Translation(lx, ly));
        g.emit = nx ? 0.2f : 0;
        g.rect(0, -s, s * 1.15f, 0, op(nx ? t.main : mix(t.main, t.dim, 0.45f), a));
        g.emit = 0;
        auto R = [&](float x, float y, float w, float h, float k, Col c) { g.rect(x * k, -s + y * k, (x + w) * k, -s + (y + h) * k, op(c, a)); };
        if (nx) { const float k = s / 18; R(4.4f, 3, 11.8f, 10.8f, k, kInk); R(5.8f, 4.7f, 9, 4.6f, k, t.core); R(6, 11, 2, 1.5f, k, t.core); R(12.6f, 11, 2, 1.5f, k, t.core); R(5.4f, 13.8f, 2.4f, 1.6f, k, kInk); R(12.8f, 13.8f, 2.4f, 1.6f, k, kInk); }
        else R(3.6f, 4, 5.4f, 3, s / 11, kInk);
        g.pop();
        if (nx) {
            const float x = lx + s * 1.4f + 4, w = txt(g, stopText(f), x, ly + 11.5f, 13.5f, 500, t.hi, a, LEFT, 0, 0.12f);
            txt(g, name, x, ly - 4.5f, 17.5f, 600, kInk, a, LEFT, 250);
            if (ask_ > 0.02f) { led(g, x + w + 13, ly + 7, 2.5f, t.red, a * ask_, 1 + 0.5f * std::sin(now_ * 5)); txt(g, say("stop requested"), x + w + 20, ly + 11.5f, 13.5f, 600, mix(t.red, kInk, 0.62f), a * ask_); }
        } else txt(g, name, lx + s * 1.4f + 2, ly - 1.5f, 13, 400, kSoft, a, LEFT, 170);
    }
}

// ---- speed, limit, delay, next turn
void Navi::pistDeck(Gfx& g, const CockpitFrame& f, float cx, float by, float A, float dk) {
    if (A < 0.01f) return;
    const NaviPal pal = tone(0);
    const Col c = f.over > 1 ? mix(pal.warn, mix(pal.red, kInk, 0.15f), sat(f.over - 1)) : kInk;
    if (has(SPEED)) {
        txt(g, num(f.spd), cx - 128, by + 6, 46, 600, c, A, CENTER, 0, 0.08f + 0.4f * sat(f.over - 1));
        txt(g, "km/h", cx - 128, by + 23, 12.5f, 400, kSoft, A * 0.95f, CENTER);
    }
    const float lx = cx - (has(SPEED) ? 198 : 128);
    if (lim_ > 0) {
        const float pop = sat(limT_ / 0.9f) + (limT_ > 0.9f ? 1 : 0), a = A * lerp(0.5f, 1, dk), hot = sat(f.over - 1);
        for (int i = 0; i < 26; ++i) {
            const float q = i / 26.f * 2 * PI;
            led(g, lx + std::sin(q) * 18, by - 9 - std::cos(q) * 18, 1.45f, pal.red, a * smooth(0, 0.02f, pop * 1.25f - i / 26.f), 0.5f + hot * (0.6f + 0.6f * std::sin(now_ * 9)) + 0.9f * (1 - smooth(0.2f, 1, pop - i / 26.f)));
        }
        txt(g, num(lim_), lx, by - 2.6f, lim_ > 99 ? 15.f : 18.f, 600, kInk, a * smooth(0.2f, 0.7f, pop), CENTER);
    }
    if (const Late l = late(f); l.on) { txt(g, l.t, cx + 106, by + 1, 22, 600, l.c, A * dk, LEFT, 0, 0.12f); txt(g, l.word, cx + 107, by + 18, 12.5f, 400, kSoft, A * dk); }
    const Turn t = turn(f);
    if (!t.on) return;
    const float a = A * dk * t.a, x = cx - 222, y = by - 176, side = f.nav.angle < 0 ? -1.f : 1.f;
    g.emit = 0.25f; NavMapView::arrow(g, f.nav, x + 16, y, 34, op(kInk, a)); g.emit = 0;
    const float w = txt(g, t.dist, x + 42, y + 8, t.now ? 24.f : 27.f, 600, kInk, a);
    txt(g, t.unit, x + 45 + w, y + 8, 14, 500, kSoft, a);
    if (!t.sub.empty()) txt(g, t.sub, x + 42, y + 25, 13, 400, kSoft, a);
    if (f.nav.onRoute && f.nav.kind == omsi::Turn::Turn) for (int i = 0; i < 6; ++i) {                 // the arrows go out one by one
        const int ix = side > 0 ? i : 5 - i;
        const float on1 = t.now ? 1 : smooth(ix * 30 - 8.f, ix * 30 + 6.f, t.d), X = x + 4 + i * 13, Y = y + 38;
        const Q p[3] = {{X - 2.4f * side + 2, Y - 4, 1}, {X + 2.4f * side + 2, Y, 1}, {X - 2.4f * side + 2, Y + 4, 1}};
        bar(g, p, 3, 2, pal.white, a * lerp(0.16f, 1, on1), t.now ? 0.8f : 0.35f);
    }
}

// ---- the sign of the bus as lamps: the text is drawn small once, every pixel is a lamp
void Navi::sign(const std::string& line, const std::string& dest) {
    const std::string key = line + "|" + dest;
    if (sign_.ok && sign_.text == key) return;
    sign_ = {}; sign_.ok = true; sign_.text = key;
    constexpr int W = 460, H = 22;
    BITMAPINFO bi{};
    bi.bmiHeader = {sizeof(BITMAPINFOHEADER), W, -H, 1, 32, BI_RGB, 0, 0, 0, 0, 0};
    void* bits = nullptr;
    HDC dc = CreateCompatibleDC(nullptr);
    HBITMAP bm = CreateDIBSection(dc, &bi, DIB_RGB_COLORS, &bits, nullptr, 0);
    if (dc && bm) {
        HGDIOBJ was = SelectObject(dc, bm);
        SetBkMode(dc, TRANSPARENT); SetTextColor(dc, RGB(255, 255, 255));
        auto put = [&](const std::string& s, int weight, const wchar_t* face, int x) {
            HFONT fo = CreateFontW(-17, 0, 0, 0, weight, 0, 0, 0, DEFAULT_CHARSET, 0, 0, ANTIALIASED_QUALITY, 0, face);
            HGDIOBJ old = SelectObject(dc, fo);
            const std::wstring w = toWide(s);
            RECT r{x, 0, W, H};
            DrawTextW(dc, w.c_str(), (int)w.size(), &r, DT_SINGLELINE | DT_VCENTER | DT_NOPREFIX | DT_END_ELLIPSIS);
            SIZE sz{};
            GetTextExtentPoint32W(dc, w.c_str(), (int)w.size(), &sz);
            SelectObject(dc, old); DeleteObject(fo);
            return std::min(W, x + (int)sz.cx);
        };
        const int a = line.empty() ? 1 : put(line, 400, L"Bahnschrift SemiCondensed", 1) + 10, e = put(dest, 400, L"Bahnschrift SemiCondensed", a);
        GdiFlush();
        const uint32_t* p = (const uint32_t*)bits;
        for (int y = 0; y < H; ++y) for (int x = 0; x < e; ++x) if ((p[y * W + x] >> 8 & 255) > 105) sign_.dot.push_back({(float)x, (float)y - 11, (float)((x * 7 + y * 13) % 17) / 17});
        sign_.cut = line.empty() ? 0.f : (float)a - 6;
        sign_.w = (float)std::max(e, 1);
        SelectObject(dc, was);
    }
    if (bm) DeleteObject(bm);
    if (dc) DeleteDC(dc);
}

// ---- before the engine runs: sign and ibis fields around the navigation. with the engine the lamps of the sign fly down and become the route
void Navi::pistStart(Gfx& g, const CockpitFrame& f, float cx, float by) {
    const int hx = pos_ % 3 - 1, vy = pos_ < 3 ? -1 : 1;
    const NaviPal pal = tone(0);
    size_t half = 0;
    std::vector<IbisCell> cells = ibisCells(f, half);
    std::string line, dest;
    for (auto& c : cells) { if (c.kind == 'L') line = c.v; if (c.kind == 'D') dest = c.v; if (c.kind == 'N') dest = c.v; }
    const std::string name = naviDest(f);
    if (!name.empty() && !line.empty()) dest = name;
    sign(line, dest);
    std::erase_if(cells, [](const IbisCell& c) { return c.kind == 'W' || c.kind == 'N'; });
    const float in = c_ - 1.5f, room = hx ? 560 : 640, pt = std::min(3.1f, room / sign_.w), W = sign_.w * pt, T = now_, fadeAll = smooth(0, 1, slide_);
    const float ym = hx ? by - 168 : vy > 0 ? by - 262 : by + 112, x0 = hx ? (hx > 0 ? cx - 272 - W : cx + 272) : cx - W / 2;
    const int n = (int)sign_.dot.size();
    for (int i = 0; i < n; ++i) {
        const auto& d = sign_.dot[i];
        const float px = x0 + d.x * pt, py = ym + d.y * pt, u = d.x / sign_.w, on1 = smooth(0, 0.12f, in - (hx > 0 ? 1 - u : hx < 0 ? u : std::fabs(u - 0.5f) * 2) * 0.95f - d.r * 0.1f);
        if (on1 < 0.01f) continue;
        const float fl = 1 + 0.9f * hill((in - 1.9f - u * 1.1f) * 5), fly = g_ < 0 ? 0 : sat((g_ - 0.1f - d.r * 0.28f - u * 0.42f) / 0.78f), q = fly * fly * (3 - 2 * fly);
        float X = px, Y = py, a = on1 * fadeAll, r = pt * 0.45f;
        if (q > 0) {
            const Q t = on(FR + 4 + (float)(i * 37 % n) / n * std::min(175.f, std::max(20.f, reach_ - 10)), ((i * 13) % 7 - 3) * 0.1f);
            const float mx = lerp(px, t.x, 0.45f), my = std::min(py, t.y) - (vy > 0 ? 38 : -10) * (1 - d.r), v = 1 - q;
            X = v * v * px + 2 * q * v * mx + q * q * t.x; Y = v * v * py + 2 * q * v * my + q * q * t.y;
            a *= 1 - smooth(0.9f, 1, fly); r = lerp(r, 1, q);
        }
        if (a < 0.02f || (g.light && i % 2)) continue;
        g.emit = std::min(1.f, 0.35f * fl + (q > 0 && q < 1 ? 0.3f : 0.f));
        g.disc(X, Y, g.light ? r * 1.5f : r, op(mix(mix(pal.white, pal.main, d.x < sign_.cut ? 0.85f : 0.1f), kInk, sat(fl - 1)), a));
        g.emit = 0;
    }
    // fields, each with its own lamp. what you type into the ibis has the colour of the route
    for (int i = 0; i < std::min((int)cells.size(), 8); ++i) {
        const auto& c = cells[i];
        float x, y; int ord;
        if (!hx) { const int col = i % 2, r = (i % 4) / 2; x = i < 4 ? cx - 590 + col * 146 : cx + 290 + col * 146; y = by - (vy > 0 ? 56 : 150) + r * 52; ord = i < 4 ? 3 - i % 4 : i % 4; }
        else { const int col = i % 4, r = i / 4; x = (hx > 0 ? cx - 272 - 560 : cx + 272) + col * 142; y = by - 86 + r * 52; ord = hx > 0 ? 3 - col + r : col + r; }
        const float on1 = soft((c_ - 2.05f - ord * 0.17f) / 0.55f), of = g_ < 0 ? 0 : smooth(0, 0.4f, g_ - (3 - std::min(ord, 3)) * 0.09f), a = on1 * (1 - of) * fadeAll;
        if (a < 0.01f) continue;
        const float dy = (1 - on1) * 9 - of * 8 * vy, wave = 4 * on1 * (1 - on1), size = 23 * std::min(1.f, 126 / std::max(1.f, wid(g, c.v, 23, 600)));
        const bool typed = c.kind == 'I';
        led(g, x, y - 7 + dy, 2.4f, typed ? pal.main : pal.white, a, typed ? 0.7f + 0.6f * std::sin(T * 4) : 0.35f + wave * 1.6f);
        if (size < 13) {                                          // too long for one line: two small ones, cut where both are shortest
            size_t cut = 0;
            float best = 1e9f;
            for (size_t k = c.v.find(' '); k != std::string::npos; k = c.v.find(' ', k + 1)) {
                const float w = std::max(wid(g, c.v.substr(0, k), 13, 600), wid(g, c.v.substr(k + 1), 13, 600));
                if (w < best) { best = w; cut = k; }
            }
            if (cut) {
                const float s2 = std::clamp(13 * 130 / best, 11.f, 13.f);
                txt(g, c.v.substr(0, cut), x + 11, y - 11 + dy, s2, 600, kInk, a, LEFT, 131);
                txt(g, c.v.substr(cut + 1), x + 11, y + 2.5f + dy, s2, 600, kInk, a, LEFT, 131);
            } else txt(g, c.v, x + 11, y + dy, 13, 600, kInk, a, LEFT, 128);
        } else txt(g, c.v, x + 11, y + dy, size, 600, kInk, a, LEFT, 128);
        txt(g, c.l, x + 11, y + 17 + dy, 13.5f, 400, kSoft, a, LEFT, 128);
    }
}
