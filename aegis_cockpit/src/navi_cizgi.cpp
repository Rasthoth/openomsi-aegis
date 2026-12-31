// AEGIS Navi, design "Cizgi": one thin line is everything. small map without a frame, plain lines, the texts stand next to it
#include "navi.h"
#include "format.h"
#include "nav_map_view.h"
#include <algorithm>
#include <functional>

namespace {
constexpr float PI = 3.14159265f, FR = 6;
constexpr Col kInk = rgb(0xFFFFFF), kSoft = rgb(0xD2D8E0);
float soft(float t) { t = 1 - sat(t); return 1 - t * t * t; }

// parts next to each other
struct Part { float w; std::function<void(float)> put; };
void row(float x, Align al, const std::vector<Part>& ps, float gap = 8) {
    float w = -gap;
    for (auto& p : ps) w += p.w + gap;
    x = al == RIGHT ? x - w : al == CENTER ? x - w / 2 : x;
    for (auto& p : ps) { p.put(x); x += p.w + gap; }
}
// piece of an ellipse around x, y. degrees, 0 up, + right
void arc(Gfx& g, float x, float y, float rx, float ry, float a0, float a1, Col c, float w) {
    const float s = a0 * PI / 180, e = a1 * PI / 180;
    auto p = g.build(sfmt("M %.2f %.2f A %.2f %.2f 0 0 1 %.2f %.2f", x + std::sin(s) * rx, y - std::cos(s) * ry, rx, ry, x + std::sin(e) * rx, y - std::cos(e) * ry));
    g.stroke(p.Get(), c, w);
}
}

void Navi::cizgi(Gfx& g, const CockpitFrame& f) {
    const int hx = pos_ % 3 - 1, vy = pos_ < 3 ? -1 : 1;
    const float inn = soft(e_ / 1.1f) * smooth(0, 1, slide_), off = (1 - inn) * 170, warn = sat(std::max(f.lit.fcw, f.lit.brake)), dim = 1 - 0.72f * smooth(0.2f, 0.9f, warn);
    const float cx = (hx ? (hx > 0 ? U_ - 108 : 108) : U_ / 2) + hx * off * 1.3f, by = (vy > 0 ? V_ - 28 : hx ? 124 : 146) + (hx ? 0 : vy * off), A = smooth(0, 0.5f, inn);
    camera(cx, by, -hx * 0.2f - (1 - soft(e_ / 1.5f)) * hx * 0.5f, 215, 1.15f);
    cizgiMap(g, f, cx, by, A, dim);
    cizgiArrow(g, f, cx, by, A);
    const float a = g_ < 0 ? 0 : smooth(0.55f, 1.15f, g_) * A;
    if (a > 0.01f) cizgiText(g, f, cx, by, a, dim);
    if (g_ < 1) cizgiStart(g, f, cx, by, A);
}

// ---- the map. it melts away to all sides
void Navi::cizgiMap(Gfx& g, const CockpitFrame& f, float cx, float by, float A, float dim) {
    const float far_ = e_ > 20 ? 190 : soft((e_ - 0.25f) / 1.5f) * 190, warn = sat(std::max(f.lit.fcw, f.lit.brake)), keep = g.alpha;
    const NaviPal pal = tone(0);
    Com<ID2D1GradientStopCollection> sc; Com<ID2D1RadialGradientBrush> melt;
    const D2D1_GRADIENT_STOP gs[] = {{0, {1, 1, 1, 1}}, {0.55f, {1, 1, 1, 1}}, {0.8f, {1, 1, 1, 0.42f}}, {1, {1, 1, 1, 0}}};
    ((ID2D1RenderTarget*)g.dc)->CreateGradientStopCollection(gs, 4, D2D1_GAMMA_2_2, D2D1_EXTEND_MODE_CLAMP, &sc);
    if (sc) g.dc->CreateRadialGradientBrush(D2D1::RadialGradientBrushProperties({cx, by - 44}, {0, 44}, 96, 66), sc.Get(), &melt);
    if (!melt) return;
    g.dc->PushLayer(D2D1::LayerParameters(D2D1::RectF(cx - 97, by - 111, cx + 97, by + 23), nullptr, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE, D2D1::IdentityMatrix(), 1, melt.Get()), nullptr);
    g.alpha = keep * A;

    // roads
    if (!g.light && far_ > 2) {
        Com<ID2D1PathGeometry> path; Com<ID2D1GeometrySink> s;
        if (SUCCEEDED(g.fac->CreatePathGeometry(&path)) && SUCCEEDED(path->Open(&s))) {
            bool open = false;
            roads(f, far_, [&](const NaviPt& a, const NaviPt& b, bool fresh) {
                const Q p = at(a.x, a.y), q = at(b.x, b.y);
                if (fresh || !open) { if (open) s->EndFigure(D2D1_FIGURE_END_OPEN); s->BeginFigure({p.x, p.y}, D2D1_FIGURE_BEGIN_HOLLOW); open = true; }
                s->AddLine({q.x, q.y});
                ++lines;
            });
            if (open) s->EndFigure(D2D1_FIGURE_END_OPEN);
            if (SUCCEEDED(s->Close())) g.stroke(path.Get(), op(kInk, 0.60f * dim), 1.05f);
        }
    }
    // the way, one ribbon. its colour can be different far away
    auto ribbon = [&](float d0, float d1, const Col* one, float a) {
        d1 = std::min(d1, way_.back().d);
        if (d1 - d0 < 0.6f || a < 0.02f) return;
        std::vector<Q> p;
        auto flush = [&] {
            if (p.size() > 1) {
                Com<ID2D1PathGeometry> path; Com<ID2D1GeometrySink> s;
                if (SUCCEEDED(g.fac->CreatePathGeometry(&path)) && SUCCEEDED(path->Open(&s))) {
                    s->SetFillMode(D2D1_FILL_MODE_WINDING);
                    std::vector<D2D1_POINT_2F> l, r;
                    for (size_t i = 0; i < p.size(); ++i) {
                        const Q &u = p[i ? i - 1 : 0], &v = p[std::min(i + 1, p.size() - 1)];
                        const float n = std::max(std::hypot(v.x - u.x, v.y - u.y), 1e-3f), w = std::clamp(p[i].z * 0.62f, 0.95f, 2.3f), ox = -(v.y - u.y) / n * w, oy = (v.x - u.x) / n * w;
                        l.push_back({p[i].x + ox, p[i].y + oy}); r.push_back({p[i].x - ox, p[i].y - oy});
                    }
                    std::reverse(r.begin(), r.end());
                    s->BeginFigure(l[0], D2D1_FIGURE_BEGIN_FILLED);
                    s->AddLines(l.data() + 1, (UINT32)l.size() - 1); s->AddLines(r.data(), (UINT32)r.size());
                    s->EndFigure(D2D1_FIGURE_END_CLOSED);
                    if (SUCCEEDED(s->Close())) {
                        g.emit = 0.42f;
                        if (one) g.fill(path.Get(), op(*one, a));
                        else {
                            auto c = [&](float k) { return op(tone(190 * std::pow(k, 1.8f)).main, a); };
                            g.fill(path.Get(), g.lin(0, by, 0, by - 104, {{0, c(0)}, {0.2f, c(0.2f)}, {0.4f, c(0.4f)}, {0.6f, c(0.6f)}, {0.8f, c(0.8f)}, {1, c(1)}}));
                        }
                        g.emit = 0;
                    }
                }
            }
            p.clear();
        };
        for (float d = d0;; d = std::min(d + 3, d1)) {
            const NaviPt w = P(d);
            if (w.brk) flush(); else p.push_back(at(w.x, w.y));
            if (d >= d1) break;
        }
        flush();
    };
    const float start = 2, end = route_ && run_ >= 0 ? std::min(reach_, run_ > 20 ? 190 : soft((run_ - 0.45f) / 1.3f) * 190) : 0, lit = sure_ ? 0.97f : 0.5f;
    const float light = closed() ? lightD_ : 1e9f, block = warn > 0.03f && f.warn ? danger(f) : 0;
    float from = start;
    if (block > 0) { const Col c = mix(pal.main, f.warn > 1 ? pal.red : pal.warn, smooth(0, 0.4f, warn)); ribbon(start, std::min(block, end), &c, 1); from = block; }
    const float cut = std::min(light, end);
    ribbon(from, cut, nullptr, lit * dim);
    if (light < end) { const Col c = rgb(0x9AA8C0); ribbon(cut, end, &c, 0.42f * dim); }
    // a light runs ahead
    const float stopD = stops_.empty() ? 1e9f : stops_[0].d;
    if (run_ > 1.6f && route_ && sure_ && block <= 0 && held_ < 0.5f) {
        const float len = std::min({light - FR, stopD > 8 ? stopD : 130.f, 130.f, end}), k = std::fmod(now_ * 0.42f, 1.f);
        if (len > 12) { const Q q = on(4 + k * (len - 4)); const float a = std::sin(k * PI) * dim; glow(g, q.x, q.y, 11, pal.hi, 0.9f * a); g.emit = 0.6f; g.disc(q.x, q.y, std::clamp(q.z * 0.4f, 0.8f, 1.6f), op(kInk, a)); g.emit = 0; }
    }
    // stops: a ring on the line, like on a plan of the network
    for (auto it = stops_.rbegin(); it != stops_.rend(); ++it) {
        if (it->d < 4 || it->d > std::min(far_, end)) continue;
        const NaviPal t = tone(it->d);
        const Q p = on(it->d);
        const float r = std::clamp(p.z * (it->next ? 1.7f : 1.15f), it->next ? 3.1f : 2.f, it->next ? 5.4f : 3.4f), a = dim * (it->next ? 1 : 0.8f);
        if (it->next && held_ < 0.5f) {
            const float k = std::fmod(now_ * 0.7f, 1.f);
            g.push(D2D1::Matrix3x2F::Scale(1, 0.72f, {p.x, p.y})); g.emit = 0.3f;
            g.ring(p.x, p.y, r * (1 + k * 1.5f), op(kInk, a * (1 - k) * 0.8f), 1.1f);
            g.emit = 0; g.pop();
        }
        g.emit = 0.25f;
        g.oval(p.x, p.y, r, r * 0.74f, op(kInk, a));
        g.emit = 0;
        g.oval(p.x, p.y, r * 0.5f, r * 0.37f, op(it->next ? t.core : t.dim, a));
    }
    // light: one line across our lane
    const Col lc = light_ == 1 ? pal.go : light_ == 2 || light_ == 6 ? pal.warn : light_ == 5 ? kInk : pal.red;
    const float la = lightA_ * dim * (light_ == 1 && goT_ > 1.4f ? 0.7f : 1.f);
    if (light_ && lightD_ > 1 && lightD_ < far_ && la > 0.02f && run_ >= 0) {
        const Q p[2] = {on(lightD_, -1.75f), on(lightD_, 1.75f)};
        glow(g, (p[0].x + p[1].x) / 2, (p[0].y + p[1].y) / 2, 15, lc, la * 0.7f);
        bar(g, p, 2, std::clamp(p[0].z * 0.62f, 1.7f, 2.8f), lc, la, 0.4f);
    }
    // the lane we leave
    for (int i = 0; i < 2; ++i) if (f.lit.lane[i] > 0.02f) {
        Q p[8];
        for (int j = 0; j < 8; ++j) p[j] = on(-6 + j * 6.f, i ? 1.8f : -1.8f);
        bar(g, p, 8, 2, pal.warn, f.lit.lane[i] * (0.75f + 0.25f * std::sin(now_ * 9)), 0.8f);
    }
    // others on the road
    const float h = f.hdg * PI / 180, sh = std::sin(h), ch = std::cos(h);
    const RoadCar* lead = nullptr;
    if (warn > 0.1f && f.warnKind == 1) for (auto& v : f.cars) if (v.ry > FR && std::fabs(v.rx) < 2.6f && (!lead || v.ry < lead->ry)) lead = &v;
    for (auto& v : f.cars) {
        const float x = v.rx * ch + v.ry * sh, y = -v.rx * sh + v.ry * ch, d = std::hypot(v.rx, v.ry);
        float fv;
        if (d > 150 || !front(x, y, fv)) continue;
        const int side = v.rx < 0 ? 0 : 1;
        const bool beside = std::fabs(v.rx) > 1.4f && std::fabs(v.rx) < 5.6f && v.ry > -16 && v.ry < 5 && f.lit.risk[side] + f.lit.near_[side] > 0.3f;
        const Col* hot = beside ? (f.lit.risk[side] > 0.3f ? &pal.red : &pal.warn) : &v == lead ? (f.warn > 1 ? &pal.red : &pal.warn) : nullptr;
        if (!hot && !has(CARS)) continue;             // the one we are warned of always shows
        const float a = v.a * (hot ? 1 : dim) * smooth(0, 30, far_ - d), th = h + v.rh, ts = std::sin(th), tc = std::cos(th), L = std::max(v.l, 3.6f) / 2, W = std::max(v.w, 1.8f) / 2;
        if (a < 0.02f) continue;
        auto q = [&](float u, float w) { return at(x + ts * u + tc * w, y + tc * u - ts * w); };
        const Q b[4] = {q(L, -W), q(L, W), q(-L, W), q(-L, -W)};
        if (hot) { glow(g, (b[0].x + b[2].x) / 2, (b[0].y + b[2].y) / 2, 17, *hot, 0.8f * a); g.emit = 0.4f; }
        shape(g, b, 4, hot ? op(*hot, a) : rgb(0xDEE4EE, a * 0.86f));
        g.emit = 0;
        if (v.brake) bar(g, b + 2, 2, 1.5f, pal.red, a, 0.5f);
    }
    if (warn > 0.05f && f.warnKind == 2) {             // somebody in front of us
        const Q b = on(danger(f));
        glow(g, b.x, b.y - 4, 15, warn > 0.3f ? pal.red : kInk, warn);
        g.emit = 0.4f;
        g.line(b.x, b.y, b.x, b.y - 5, op(kInk, warn), 2.6f); g.disc(b.x, b.y - 9, 2, op(kInk, warn));
        g.emit = 0;
    }
    g.alpha = keep;
    g.dc->PopLayer();
    if (closed() && lightSec_ > 0 && lightD_ < 80 && run_ > 1) {
        const Q q = on(lightD_, -2.6f);
        txt(g, num(lightSec_), std::max(q.x - 5, cx - 70), q.y + 5, 14.5f, 600, mix(lc, kInk, 0.35f), A * la, RIGHT, 0, 0.2f);
    }
}

// ---- our arrow with the lights of the assistants around it
void Navi::cizgiArrow(Gfx& g, const CockpitFrame& f, float cx, float by, float A) {
    const NaviPal pal = tone(0);
    const float w = sat(std::max(f.lit.fcw, f.lit.brake));
    auto curve = [&](float a0, float a1, Col c, float a, float r) {
        if (a < 0.02f) return;
        const float m = (a0 + a1) / 2 * PI / 180;
        glow(g, cx + std::sin(m) * r, by - 1 - std::cos(m) * r * 0.86f, 24, c, a * 0.6f);
        g.emit = 0.6f;
        arc(g, cx, by - 1, r, r * 0.86f, a0, a1, op(c, a), 2.7f);
        g.emit = 0;
    };
    if (w > 0.03f && f.warn) {
        const Col c = f.warn > 1 ? pal.red : pal.warn;
        const float k = A * w * (0.8f + 0.2f * std::sin(now_ * (f.warn > 1 ? 14.f : 7.f)));
        curve(-48, 48, c, k, 19);
        if (f.warn > 1) curve(-36, 36, c, k * 0.75f, 25);
    }
    for (int i = 0; i < 2; ++i) {
        const float s = i ? 1.f : -1.f, risk = f.lit.risk[i], nr = f.lit.near_[i], lane = f.lit.lane[i] * (1 - risk);
        auto side = [&](float a0, float a1, Col c, float a) { if (i) curve(a0, a1, c, a, 19); else curve(-a1, -a0, c, a, 19); };
        side(62, 140, mix(pal.warn, pal.red, smooth(0.2f, 0.7f, risk)), A * std::max(nr * 0.85f, risk));
        side(58, 118, pal.warn, A * lane);
        const float bl = f.lamp[i ? L_RIGHT : L_LEFT];
        if (bl > 0.05f) {
            const float x = cx + s * (std::max({nr, risk, lane}) > 0.05f ? 30 : 19);
            const Q p[3] = {{x - 1.7f * s, by - 5, 1}, {x + 1.7f * s, by - 1, 1}, {x - 1.7f * s, by + 3, 1}};
            bar(g, p, 3, 2, pal.warn, A * bl, 0.8f);
        }
    }
    const float h = std::remainder(f.hdg * PI / 180 - hd_, 2 * PI) + std::clamp(f.yawRate * 0.008f, -0.3f, 0.3f);
    g.push(D2D1::Matrix3x2F(1, 0, -roll_ * 1.6f, 1, 0, 0) * D2D1::Matrix3x2F::Rotation(h * 180 / PI) * D2D1::Matrix3x2F::Translation(cx, by));
    const Q a[4] = {{0, -11.5f, 1}, {8, 7.5f, 1}, {0, 3.4f, 1}, {-8, 7.5f, 1}};
    g.emit = 0.3f; shape(g, a, 4, op(kInk, A)); g.emit = 0;
    shape(g, a, 3, rgb(0xC4CDDC, A));
    const Q b[3] = {{-7.2f, 8.6f, 1}, {0, 4.8f, 1}, {7.2f, 8.6f, 1}};
    bar(g, b, 3, 1.8f, pal.red, A * f.lamp[L_SB], 0.8f);
    g.pop();
}

// ---- texts
void Navi::cizgiText(Gfx& g, const CockpitFrame& f, float cx, float by, float a, float dim) {
    const int hx = pos_ % 3 - 1;
    const NaviPal pal = tone(0);
    const float warn = sat(std::max(f.lit.fcw, f.lit.brake)), ms = f.spd / 3.6f;
    auto word = [&](const std::string& s, float y, float size, int w, Col c, float al, float maxW = 0, float em = 0) -> Part {
        return {wid(g, s, size, w, maxW), [=, this, &g](float x) { txt(g, s, x, y, size, w, c, al, LEFT, maxW, em); }};
    };
    // on top: the delay, or what the assistants say
    auto top = [&](float x, float y, Align al, float y2, float yLate) {
        const float k = a * smooth(0.22f, 0.6f, warn), s = std::max({f.lit.lane[0], f.lit.lane[1], f.lit.risk[0], f.lit.risk[1]}) * (1 - warn);
        if (warn > 0.05f && f.warn) {
            const Col c = f.warn > 1 ? pal.red : pal.warn;
            const Say w = warning(f);
            row(x, al, {{20, [&, k, y](float X) { triangle(g, X + 10, y - 7.4f, 21, c, k); }}, word(w.big, y, 21, 700, kInk, k, 0, 0.12f)}, 7);
            txt(g, w.small, x, y2, 14, 500, mix(c, kInk, 0.86f), k, al);
        }
        const bool red = std::max(f.lit.risk[0], f.lit.risk[1]) > 0.3f;
        if (s > 0.03f) txt(g, sides(f), x, yLate, 17, 600, mix(red ? pal.red : pal.warn, kInk, 0.45f), a * s, al, 0, 0.2f);
        const Late l = late(f);
        const float q = a * (1 - smooth(0.01f, 0.2f, warn)) * (1 - smooth(0.02f, 0.3f, s));
        if (l.on && q > 0.02f) row(x, al, {word(l.t, yLate, 15.5f, 600, l.c, q), word(l.word, yLate, 13, 400, kSoft, q)}, 5);
    };
    std::vector<Part> tp, sp;
    const bool nums = has(SPEED) || has(LIMIT);
    const Turn t = turn(f);
    if (t.on) {
        const float al = a * dim * t.a, y = hx ? by + 2 : nums ? by - 42 : by - 14, blink = t.d < 45 && !t.now && f.nav.onRoute ? 0.75f + 0.25f * std::sin(now_ * 7) : 1.f;
        const std::string m = t.now ? t.dist : t.dist + " " + t.unit;
        const float w = wid(g, m, 17, 600), w2 = t.sub.empty() ? 0 : wid(g, t.sub, 13, 400) + 6;
        tp.push_back({26 + w + w2, [=, this, &g, &f](float x) {
            g.emit = 0.25f; NavMapView::arrow(g, f.nav, x + 9, y - 6, 20, op(kInk, al * blink)); g.emit = 0;
            txt(g, m, x + 26, y, 17, 600, kInk, al);
            if (!t.sub.empty()) txt(g, t.sub, x + 32 + w, y, 13, 400, kSoft, al);
        }});
    }
    if (lim_ > 0) sp.push_back({27, [=, this, &g, &f](float x) {
        const float X = x + 13.5f, Y = by - 9, al = a * lerp(0.5f, 1, dim), hot = sat(f.over - 1) * (0.5f + 0.5f * std::sin(now_ * 9)), k = soft(limT_ / 0.5f);
        glow(g, X, Y, 26, pal.red, al * (hot * 0.8f + 0.5f * (1 - smooth(0.4f, 1.4f, limT_))));
        g.emit = 0.25f + 0.5f * hot;
        if (k > 0.99f) g.ring(X, Y, 12.2f, op(pal.red, al), 2.8f);
        else if (k > 0.02f) { arc(g, X, Y, 12.2f, 12.2f, 0, std::min(k, 0.5f) * 360, op(pal.red, al), 2.8f); if (k > 0.5f) arc(g, X, Y, 12.2f, 12.2f, 180, k * 360, op(pal.red, al), 2.8f); }
        g.emit = 0;
        txt(g, num(lim_), X, Y + 4.7f, lim_ > 99 ? 11.5f : 13.5f, 600, kInk, al, CENTER);
    }});
    const float sw = wid(g, "88", 35, 600);
    if (has(SPEED)) sp.push_back({sw + 4 + wid(g, "km/h", 12.5f, 400), [=, this, &g, &f](float x) {
        const Col c = f.over > 1 ? mix(pal.warn, mix(pal.red, kInk, 0.15f), sat(f.over - 1)) : kInk;
        txt(g, num(f.spd), x + sw, by + 3, 35, 600, c, a, RIGHT, 0, 0.08f + 0.4f * sat(f.over - 1));
        txt(g, "km/h", x + sw + 4, by + 3, 12.5f, 400, kSoft, a);
    }});
    // the next stop
    auto stop = [&](float x, float y, Align al, float al0) {
        if (nextName_.empty() || !has(STOP) || !f.slow.duty || f.slow.done || al0 < 0.02f) return;
        const float k = soft(stopT_ / 0.55f), Y = y + 9 * (1 - k);
        row(x, al, {{11, [=, this, &g](float X) { g.emit = 0.3f; g.disc(X + 5, Y - 5.4f, 4.2f, op(kInk, al0 * k)); g.emit = 0; g.disc(X + 5, Y - 5.4f, 2, op(pal.core, al0 * k)); }},
                    word(nextName_, Y, 16.5f, 600, kInk, al0 * k, 330)}, 6);
        std::vector<Part> p = {word(stopText(f), y + 17, 13.5f, 500, pal.hi, al0, 0, 0.12f)};
        if (ask_ > 0.02f) p.push_back({10 + wid(g, say("stop requested"), 13.5f, 600), [=, this, &g](float X) {
            led(g, X + 3, y + 12.4f, 2.3f, pal.red, al0 * ask_, 1.f + 0.5f * std::sin(now_ * 5));
            txt(g, say("stop requested"), X + 10, y + 17, 13.5f, 600, mix(pal.red, kInk, 0.62f), al0 * ask_);
        }});
        row(al == LEFT ? x + 17 : x, al, p, 10);
    };
    if (!hx) {
        top(cx, by - 129, CENTER, by - 112, by - 113);
        row(cx - 88, RIGHT, tp);
        row(cx - 88, RIGHT, sp, 9);
        stop(cx + 88, by - 14, LEFT, a * (1 - smooth(0.05f, 0.4f, warn)));
    } else {
        const Align al = hx > 0 ? RIGHT : LEFT;
        const float x = cx - hx * 92;
        top(x, by - 86, al, by - 67, by - 88);
        stop(x, by - 60, al, a * (1 - smooth(0.05f, 0.4f, warn)));
        if (hx > 0) sp.insert(sp.begin(), tp.begin(), tp.end());
        else { if (sp.size() > 1) std::swap(sp[0], sp[1]); sp.insert(sp.end(), tp.begin(), tp.end()); }
        row(x, al, sp, 12);
    }
    (void)ms;
}

// ---- before the engine runs: the line grows out of the map, values above, names below. with the engine it goes back and becomes the route
void Navi::cizgiStart(Gfx& g, const CockpitFrame& f, float cx, float by, float A) {
    const int hx = pos_ % 3 - 1;
    const NaviPal pal = tone(0);
    size_t half = 0;
    std::vector<IbisCell> all = ibisCells(f, half), one, two;
    for (char k : {'N', 'L', 'D', 'R'}) for (auto& c : all) if (c.kind == k) one.push_back(c);
    for (char k : {'B', 'I', 'V', 'T'}) for (auto& c : all) if (c.kind == k) { if (hx && k == 'B') one.push_back(c); else two.push_back(c); }
    // no clear route: what to enter stands under the route
    for (auto& h : all) if (h.kind == 'H') for (auto& c : one) if (c.kind == 'R') c.l = h.v;
    // the name of the destination says more than its number
    const std::string name = naviDest(f);
    if (!name.empty()) for (auto& c : one) if (c.kind == 'D') { c.l += " " + c.v; c.v = name; }
    const float back = g_ < 0 ? 1 : 1 - smooth(0, 0.6f, g_);
    auto put = [&](const std::vector<IbisCell>& list, float x0, float dir, float y, float dl) {
        if (list.empty()) return;
        const float room = hx ? 512 : 452, gap = 25;
        auto sizeOf = [](const IbisCell& c) { return c.kind == 'L' ? 26.f : 19.f; };
        std::vector<float> ws;
        float W = -gap, k = 1;
        for (auto& c : list) { ws.push_back(std::max(wid(g, c.v, sizeOf(c), 600, 260), wid(g, c.l, 13, 400))); W += ws.back() + gap; }
        if (W > room) { k = room / W; for (auto& w : ws) w *= k; W = room; }
        const float gone = soft((c_ - 0.95f - dl) / 1.25f), len = (W + 16) * gone * back, x1 = x0 + dir * len;
        if (len < 1) return;
        g.emit = 0.45f;
        g.line(x0, y, x1, y, g.lin(x0, 0, x0 + dir * (W + 16), 0, {{0, op(pal.main, A)}, {0.75f, op(pal.main, A * 0.95f)}, {1, op(pal.main, A * 0.25f)}}), 2.2f);
        g.emit = 0;
        if (g_ >= 0 || c_ < 2.6f + dl) glow(g, x1, y, 17, pal.hi, A);
        else { const float q = std::fmod(now_ * 0.28f + dl, 1.f); glow(g, x0 + dir * q * (W + 16), y, 15, pal.hi, A * std::sin(q * PI) * 0.9f); }
        float x = dir > 0 ? x0 + 8 : x0 - 8 - W;
        for (size_t i = 0; i < list.size(); ++i) {
            const float mid = std::fabs(x + ws[i] / 2 - x0), on = smooth(mid - 10, std::min(mid + 34, W + 15), len) * A, dy = (1 - on) * 7;
            txt(g, list[i].v, x, y - 9 + dy, sizeOf(list[i]) * k, 600, list[i].kind == 'I' ? pal.hi : kInk, on, LEFT, 260 * k, 0.1f);
            txt(g, list[i].l, x, y + 18 - dy, 13 * k, 400, kSoft, on, LEFT, std::max(ws[i] + 8, 40.f));
            x += ws[i] + gap * k;
        }
    };
    if (hx) { put(one, cx - hx * 86.f, -(float)hx, by - 66, 0); put(two, cx - hx * 86.f, -(float)hx, by - 8, 0.25f); }
    else { put(one, cx - 84, -1, by - 30, 0); put(two, cx + 84, 1, by - 30, 0.12f); }
}
