// style 2: Yarim Ay (half moon). one crescent across the whole screen, no background or panel
// it rises when the engine starts. left half fills with rpm, right half is the stop chain
// all warnings are the crescent itself: tips = blind spot and indicator, top = collision, bottom = lane
// colors: pearl white + moon blue (road, gear) + gold (stops, doors), green and red only for real states
#include "lang.h"
#include "format.h"
#include "icons.h"
#include "nav_map_view.h"
#include "style.h"
#include <algorithm>

namespace {
constexpr float CX = kDesignW / 2, PI = 3.14159265f;
constexpr float TIP = 84;                                        // the crescent ends this far from the screen edges
constexpr float RX0 = TIP + 22, RX1 = 604;                           // start and end of the rpm fill
constexpr float V1 = 133, V2 = 148.5f;                           // lower row: value and caption
constexpr float XS = 545, XN = 991;                              // speed and direction columns (symmetric)
constexpr Col pearl = rgb(0xEEF1F8), ice = rgb(0x6DB4FF), gold = rgb(0xFFC36B);
constexpr Font kVal{16, 600, true}, kCap{9.4f, 400, true};
// breathing light
float breath(float now, float hz, float low) { return low + (1 - low) * (0.5f - 0.5f * std::cos(now * 6.2832f * hz)); }

// the style
class YarimAy final : public ICockpitStyle {
public:
    const char* name() const override { return kStyles[1]; }
    void release() override { rim_.Reset(); film_.Reset(); for (auto& h : halo_) h.Reset(); key_ = -1; map_.release(); }
    void ambient(Gfx& g, const CockpitFrame& f, const Scene& s) override;
    void draw(Gfx& g, const CockpitFrame& f, const Scene& s) override;
private:
    // crescent: outer edge is a parabola, inner edge meets it at the tips
    static float arm(float x) { return std::clamp((x - CX) / (CX - TIP), -1.f, 1.f); }      // -1 and 1 = tips
    float rim(float x) const { const float u = arm(x); return top_ + (end_ - top_) * u * u; }
    float inner(float x) const { const float u = arm(x); return rim(x) + thick_ * (1 - u * u); }
    float mid(float x) const { return (rim(x) + inner(x)) / 2; }
    void shape(const CockpitFrame& f, const Scene& s);
    Com<ID2D1PathGeometry> slice(Gfx& g, float x0, float x1, float gap, float part = 1) const;   // part: share of the thickness from the outer edge
    void moon(Gfx& g, const CockpitFrame& f, const Scene& s);
    void alerts(Gfx& g, const CockpitFrame& f, const Scene& s);
    void greet(Gfx& g, const Scene& s);
    void nav(Gfx& g, const CockpitFrame& f, const Scene& s);
    void warning(Gfx& g, const CockpitFrame& f);
    void left(Gfx& g, const CockpitFrame& f, const Scene& s);
    void right(Gfx& g, const CockpitFrame& f, const Scene& s);
    bool group(Gfx& g, const Scene& s, int i);
    void stack(Gfx& g, float x, const std::string& v, const std::string& cap, Col c, float glow = 0);
    void bow(Gfx& g, float x, float y, float r, float a0, float a1, Col c, float w);   // arc, angle clockwise from the top (deg)
    void phase(Gfx& g, float x, float y, float r, float k);                          // moon phase: 0 new .. 1 full
    Com<ID2D1PathGeometry> rim_, film_, halo_[3];
    NavMapView map_;
    float top_ = 36, end_ = 106, thick_ = 14, key_ = -1, base_ = 1;
    Col soft_, idle_;
};

// low and thin with the engine off, rises and gets thicker when running
void YarimAy::shape(const CockpitFrame& f, const Scene& s) {
    const float q = s.notch * lerp(0.45f, 1, f.enter);
    top_ = lerp(86, 36, q); end_ = 106; thick_ = lerp(4.5f, 14, q);
    if (key_ != q) { key_ = q; rim_.Reset(); film_.Reset(); for (auto& h : halo_) h.Reset(); }
}
// part of the crescent between two x
Com<ID2D1PathGeometry> YarimAy::slice(Gfx& g, float x0, float x1, float gap, float part) const {
    Com<ID2D1PathGeometry> p; Com<ID2D1GeometrySink> k;
    if (x1 - x0 < 0.5f || FAILED(g.fac->CreatePathGeometry(&p)) || FAILED(p->Open(&k))) return nullptr;
    const int n = std::max(2, (int)((x1 - x0) / 16));
    k->BeginFigure({x0, std::min(rim(x0) + gap, mid(x0))}, D2D1_FIGURE_BEGIN_FILLED);
    for (int i = 1; i <= n; ++i) { const float x = lerp(x0, x1, (float)i / n); k->AddLine({x, std::min(rim(x) + gap, mid(x))}); }
    for (int i = n; i >= 0; --i) { const float x = lerp(x0, x1, (float)i / n); k->AddLine({x, std::max(rim(x) + (inner(x) - rim(x)) * part - gap, rim(x) + gap)}); }
    k->EndFigure(D2D1_FIGURE_END_CLOSED);
    return SUCCEEDED(k->Close()) ? p : nullptr;
}

// ---- ambient shadow follows the crescent, map middle stays clear ----
void YarimAy::ambient(Gfx& g, const CockpitFrame& f, const Scene& s) {
    shape(f, s);
    const float a = lerp(0.42f, 0.05f, f.glass) * f.fade;
    auto blob = [&](float x, float y, float rx, float ry, Col c, float k) {
        if (k < 0.004f) return;
        g.dc->FillEllipse({{x, y}, rx, ry}, g.rad(x, y, rx, ry, {{0, op(c, k)}, {0.32f, op(c, k * 0.86f)}, {0.55f, op(c, k * 0.56f)}, {0.76f, op(c, k * 0.22f)}, {0.90f, op(c, k * 0.05f)}, {1, op(c, 0)}}));
    };
    const Col k = rgb(0);
    const float side = std::max(0.4f * s.wing[0] + 0.6f * s.wing[2], s.split ? s.field[0] : 0.f);
    blob(CX - 440, 172, 520, 142, k, a * side);
    blob(CX + 440, 172, 520, 142, k, a * side);
    blob(CX, 170, 800, 92, k, a * std::max(s.split ? 0.f : s.field[0], 0.7f * s.hello * smooth(0.6f, 2.4f, s.helloT)));
    blob(CX, top_ - 24, 430, 44, k, a * 0.85f * smooth(0.2f, 1, s.band) * lerp(1, 0.4f, f.lit.brake));

    // warning spill, only below the crescent and never behind the radio
    const auto& q = f.lit;
    const float in = smooth(0.55f, 1, s.notch) * f.fade;
    if (q.any() < 0.01f || in < 0.01f) return;
    g.dc->PushAxisAlignedClip({0, top_, kDesignW, kDesignH}, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
    for (int i = 0; i < 2; ++i) {
        const float r = std::max(0.62f * q.near_[i] * (1 - q.risk[i]), q.risk[i] * breath(f.now, 1.7f, 0.58f)) * in;
        const float y = lerp(96, 118, q.tail[i]);
        blob(i ? kDesignW : 0, y, 190, std::min(74.f, y - top_), mix(pal::amber, pal::red, sat(q.risk[i] * 1.4f)), 0.42f * r);
        blob(CX + (i ? 152.f : -152.f), 112, 46, 62, pal::amber, 0.32f * q.lane[i] * breath(f.now, 1.5f, 0.55f) * in * (1 - 0.8f * std::max(q.brake, q.fcw)));
    }
    const float r = sat(q.brake * 1.3f);
    blob(CX, top_ + 8, 330, 92, mix(pal::amber, pal::red, r), lerp(0.24f, 0.60f, r) * std::max(q.fcw, q.brake) * lerp(0.86f, breath(f.now, 2.1f, 0.66f), r) * in);
    g.dc->PopAxisAlignedClip();
}

// ---- crescent ----
void YarimAy::moon(Gfx& g, const CockpitFrame& f, const Scene& s) {
    if (!rim_) rim_ = g.build(sfmt("M %.1f %.3f Q %.1f %.3f %.1f %.3f", TIP, end_, CX, 2 * top_ - end_, kDesignW - TIP, end_));
    if (!film_) film_ = slice(g, TIP, kDesignW - TIP, 0);
    if (!rim_ || !film_) return;
    g.alpha = f.fade * lerp(0.74f, 1, f.bright);
    const float r = 0.5f * s.line;
    if (r < 0.004f) return;
    // body: light sits on the outer edge and melts inwards
    auto P = [&](float a) { return op(pearl, a); };
    const float b = lerp(0.075f, 0.11f, f.glass) * smooth(0.10f, 1, s.notch);
    for (int i = 0; i < 3; ++i) {
        if (!halo_[i]) halo_[i] = slice(g, TIP, kDesignW - TIP, 0, 0.22f + 0.24f * i);
        if (halo_[i]) g.fill(halo_[i].Get(), g.lin(0, 0, kDesignW, 0, {{0, P(0)}, {0.5f - r, P(0)}, {0.5f - r * 0.5f, P(b * 0.8f)}, {0.5f, P(b)}, {0.5f + r * 0.5f, P(b * 0.8f)}, {0.5f + r, P(0)}, {1, P(0)}}));
    }
    const float a = lerp(0.52f, 0.66f, f.glass);
    g.emit = 0.16f * s.notch;
    g.stroke(rim_.Get(), g.lin(0, 0, kDesignW, 0, {{0, P(0)}, {0.5f - r, P(0)}, {0.5f - r * 0.80f, P(a * 0.45f)}, {0.5f - r * 0.3f, P(a * 0.9f)}, {0.5f, P(a * 1.25f)}, {0.5f + r * 0.3f, P(a * 0.9f)}, {0.5f + r * 0.80f, P(a * 0.45f)}, {0.5f + r, P(0)}, {1, P(0)}}), std::max(1.15f, g.px()));
    g.emit = 0;

    // left half: rpm, fills from the tip to the middle
    const float w1 = s.wing[1];
    if (w1 > 0.01f) {
        const float keep = g.alpha;
        g.alpha = keep * smooth(0.3f, 1, w1);
        const float tip = lerp(RX0, RX1, sat(s.rpmBar));
        const float hot = smooth(0.78f, 0.92f, s.rpmBar);
        if (const auto p = slice(g, RX0, tip, 1.6f)) {
            const std::initializer_list<Stop> st = {{0, op(ice, 0.15f)}, {0.25f, op(ice, 0.55f)}, {0.60f, op(mix(ice, pearl, 0.35f), 0.88f)}, {0.795f, op(mix(ice, pearl, 0.80f), 0.95f)}, {0.835f, op(pal::amber, 0.95f)}, {0.90f, op(pal::amber, 0.95f)}, {0.94f, op(pal::red, 0.95f)}, {1, op(pal::red, 0.95f)}};
            g.emit = 0.30f + 0.36f * hot;
            g.fill(p.Get(), g.lin(RX0, 0, RX1, 0, st));
            const Col c = s.rpmBar < 0.81f ? pearl : s.rpmBar < 0.92f ? pal::amber : pal::red;
            g.emit = 0.9f;                           // front edge: thin and bright
            if (tip > RX0 + 8) g.line(tip, rim(tip) + 1, tip, inner(tip) - 1, c, 1.6f);
            g.emit = 0;
        }
        for (float rpm = 500; rpm < f.maxRpm; rpm += 500) {      // mark every 500 rpm
            const float x = lerp(RX0, RX1, rpm / f.maxRpm);
            g.line(x, rim(x) + 1.5f, x, inner(x) - 0.5f, x < tip ? rgb(0x0E1a28, 0.45f) : op(soft_, 0.42f), 1);
        }
        g.alpha = keep;
    }

    // light moving on the edge: welcome, greeting, changes
    auto light = [&](float p, float w, float k, Col c) {
        if (k < 0.01f) return;
        g.emit = 0.8f;
        g.stroke(rim_.Get(), g.lin((p - w) * kDesignW, 0, (p + w) * kDesignW, 0, {{0, op(c, 0)}, {0.30f, op(c, 0.12f * k)}, {0.5f, op(c, 0.95f * k)}, {0.70f, op(c, 0.12f * k)}, {1, op(c, 0)}}), g.light ? 2.2f : 1.5f);
        g.emit = 0;
    };
    const Col glow = rgb(0xE6F0FF);
    const float tip = 1 - smooth(0.72f, 0.985f, s.line);
    if (s.helloT >= 0) { const float k = tip * smooth(0, 0.08f, s.line); light(0.5f - r * 0.9f, 0.09f, k, glow); light(0.5f + r * 0.9f, 0.09f, k, glow); }
    if (s.sweep >= 0) {
        const float q = s.sweep, d = 0.56f * (1 - (1 - q) * (1 - q) * (1 - q)), k = smooth(0, 0.10f, q) * (1 - smooth(0.62f, 1, q));
        light(0.5f - d, 0.09f, k, glow); light(0.5f + d, 0.09f, k, glow);
    }
    if (s.wipe >= 0) light(lerp(-0.05f, 1.05f, smooth(0, 1, s.wipe)), 0.12f, smooth(0, 0.12f, s.wipe) * (1 - smooth(0.85f, 1, s.wipe)), glow);
    if (s.glint >= 0) light(lerp(0.26f, 0.74f, smooth(0, 1, s.glint)), 0.07f, 0.6f * std::sin(s.glint * PI), glow);
    if (f.enter < 1) { const float k = std::sin(f.enter * PI); light(0.5f - 0.5f * f.enter, 0.08f, k, glow); light(0.5f + 0.5f * f.enter, 0.08f, k, glow); }
}

// welcome: thin moon and a few stars
void YarimAy::greet(Gfx& g, const Scene& s) {
    if (s.helloT < 0 || s.hello < 0.004f) return;
    static const float st[][3] = {{596, 58, 1.0f}, {642, 34, 0.8f}, {684, 62, 0.7f}, {838, 40, 1.0f}, {876, 64, 0.7f}, {922, 30, 0.9f}, {958, 60, 0.8f}, {556, 30, 0.6f}, {1000, 42, 0.6f}};
    const float keep = g.alpha, in = smooth(0.7f, 2.2f, s.helloT) * s.hello;
    for (int i = 0; i < 9; ++i) {
        const float q = smooth(0.9f + 0.17f * i, 2.0f + 0.17f * i, s.helloT) * s.hello, tw = 0.55f + 0.45f * std::sin(s.helloT * (1.7f + 0.23f * i) + i * 2.1f);
        g.alpha = keep * q * tw; g.emit = 0.7f;
        g.disc(st[i][0], st[i][1], 0.95f * st[i][2], pearl);
    }
    g.alpha = keep * in; g.emit = 0.55f;
    const float y = lerp(66, 48, smooth(0.7f, 2.8f, s.helloT));
    if (const auto p = g.build(sfmt("M %.2f %.2f A 13 13 0 1 0 %.2f %.2f A 10.6 10.6 0 1 1 %.2f %.2f Z", CX + 4.f, y - 12.4f, CX + 12.4f, y + 4.f, CX + 4.f, y - 12.4f))) g.fill(p.Get(), rgb(0xF6F4EC));
    g.alpha = keep; g.emit = 0;
}

// ---- warning and state lights ----
void YarimAy::alerts(Gfx& g, const CockpitFrame& f, const Scene& s) {
    const float in = smooth(0.55f, 1, s.notch);
    if (in < 0.01f || !rim_ || !film_) return;
    const auto& q = f.lit;
    auto edge = [&](float x0, float x1, std::initializer_list<Stop> st, float w, float e) {
        g.emit = e;
        g.stroke(rim_.Get(), g.lin(x0, 0, x1, 0, st), g.light ? w * 1.8f : w);
        g.emit = 0;
    };
    for (int i = 0; i < 2; ++i) {
        const float d = i ? -1.f : 1.f, e = i ? kDesignW : 0, b = e + d * TIP;
        const float near_ = q.near_[i], risk = q.risk[i], a = std::max(0.62f * near_ * (1 - risk), risk * breath(f.now, 1.7f, 0.58f)) * in;
        // indicator: green light at that tip
        if (const float k = f.lamp[i ? L_RIGHT : L_LEFT] * in * (1 - sat(a * 1.5f)); k > 0.02f)
            edge(b - d * 20, b + d * 290, {{0, op(pal::green, 0)}, {0.16f, op(pal::green, 0.95f * k)}, {0.5f, op(pal::green, 0.45f * k)}, {1, op(pal::green, 0)}}, 1.9f, 0.7f);
        if (a < 0.01f) continue;
        // blind spot: whole tip lights up plus the screen edge, lower for the rear part
        const Col c = mix(pal::amber, pal::red, sat(risk * 1.4f));
        edge(b, b + d * 320, {{0, op(c, a)}, {0.40f, op(c, 0.80f * a)}, {1, op(c, 0)}}, 2.0f + 1.6f * risk, 0.9f);
        g.emit = 0.9f;                               // from the tip on to the screen edge
        g.line(e, end_, b, end_, op(c, a), (g.light ? 1.8f : 1.f) * (2.0f + 1.6f * risk));
        const float x = e + d * 3, up = lerp(1, 0.30f, q.tail[i]);
        g.emit = 0.85f;
        g.line(x, -30, x, end_ - 1, g.lin(0, -30, 0, end_, {{0, op(c, 0)}, {0.35f, op(c, 0.75f * a * up)}, {1, op(c, a)}}), (g.light ? 1.8f : 1.f) * (1.7f + 1.3f * risk));
        g.emit = 0;
    }
    // STOP: right tip turns red
    if (const float k = f.lamp[L_STOP] * in * (1 - sat(q.risk[1] + q.near_[1])); k > 0.02f)
        edge(1190, 1530 - TIP, {{0, op(pal::red, 0)}, {0.55f, op(pal::red, 0.55f * k)}, {0.85f, op(pal::red, 0.80f * k)}, {1, op(pal::red, 0)}}, 1.7f, 0.55f);
    // wheel slip: two waves running backwards on the rpm arc
    if (q.asr > 0.01f) for (int i = 0; i < 2; ++i) {
        const float t = std::fmod(f.now * 0.85f + 0.5f * i, 1.f), x = lerp(RX1 - 40, RX0 + 170, t), k = q.asr * in * std::sin(t * PI);
        edge(x - 60, x + 60, {{0, op(pal::amber, 0)}, {0.5f, op(pal::amber, k)}, {1, op(pal::amber, 0)}}, 3.f, 1);
    }
    // lane: small arc on that side of the map
    for (int i = 0; i < 2; ++i) if (q.lane[i] > 0.01f) {
        static const char* lens[2] = {"M 620 58 Q 584 104 604 156", "M 916 58 Q 952 104 932 156"};
        const float a = q.lane[i] * breath(f.now, 1.5f, 0.55f) * in * (1 - 0.8f * std::max(q.brake, q.fcw));
        g.emit = 0.95f;
        g.stroke(g.path(lens[i]), g.lin(0, 52, 0, 156, {{0, op(pal::amber, 0)}, {0.35f, op(pal::amber, a)}, {0.75f, op(pal::amber, a)}, {1, op(pal::amber, 0)}}), g.light ? 4.6f : 2.6f);
        g.emit = 0;
    }
    // front: body fills up, warning is amber, brake is red
    if (const float w = std::max(q.fcw, q.brake); w > 0.01f) {
        const float r = sat(q.brake * 1.3f), a = w * lerp(0.80f, breath(f.now, 2.1f, 0.62f), r) * in, h = lerp(330, 620, r);
        const Col c = mix(pal::amber, pal::red, r);
        g.emit = lerp(0.35f, 0.75f, r);
        g.fill(film_.Get(), g.lin(CX - h, 0, CX + h, 0, {{0, op(c, 0)}, {0.25f, op(c, 0.36f * a)}, {0.5f, op(c, 0.62f * a)}, {0.75f, op(c, 0.36f * a)}, {1, op(c, 0)}}));
        edge(CX - h, CX + h, {{0, op(c, 0)}, {0.25f, op(c, 0.8f * a)}, {0.5f, op(c, a)}, {0.75f, op(c, 0.8f * a)}, {1, op(c, 0)}}, lerp(1.8f, 2.8f, r), 0.95f);
    }
}

// ---- parts ----
bool YarimAy::group(Gfx& g, const Scene& s, int i) {             // comes up from below together with the crescent
    const float q = s.wing[i];
    if (q < 0.01f) return false;
    g.push(D2D1::Matrix3x2F::Translation(0, (1 - q) * 30));
    g.alpha = base_ * smooth(0.30f, 0.98f, q);
    g.emit = 0;
    return true;
}
// value with caption below
void YarimAy::stack(Gfx& g, float x, const std::string& v, const std::string& cap, Col c, float glow) {
    g.emit = glow;
    g.text(v, kVal, x, V1, c, CENTER);
    g.emit = 0;
    g.text(cap, kCap, x, V2, soft_, CENTER);
}
// arc
void YarimAy::bow(Gfx& g, float x, float y, float r, float a0, float a1, Col c, float w) {
    if (std::fabs(a1 - a0) < 0.5f) return;
    const float p = a0 * PI / 180, q = a1 * PI / 180;
    if (const auto k = g.build(sfmt("M %.2f %.2f A %.2f %.2f 0 0 %d %.2f %.2f", x + r * std::sin(p), y - r * std::cos(p), r, r, a1 > a0, x + r * std::sin(q), y - r * std::cos(q)))) g.stroke(k.Get(), c, w);
}
// moon phase as progress
void YarimAy::phase(Gfx& g, float x, float y, float r, float k) {
    g.ring(x, y, r, op(soft_, 0.75f), 0.9f);
    k = sat(k);
    if (k < 0.02f) return;
    if (k > 0.98f) { g.disc(x, y, r, rgb(0xF6F4EC)); return; }
    if (const auto p = g.build(sfmt("M %.2f %.2f A %.2f %.2f 0 0 1 %.2f %.2f A %.2f %.2f 0 0 %d %.2f %.2f Z", x, y - r, r, r, x, y + r, std::max(0.05f, std::fabs(1 - 2 * k) * r), r, k > 0.5f, x, y - r))) g.fill(p.Get(), rgb(0xF6F4EC));
}

// ---- middle: map, speed, direction ----
void YarimAy::nav(Gfx& g, const CockpitFrame& f, const Scene& s) {
    const float in = smooth(0.50f, 0.98f, s.notch);
    if (in < 0.004f) return;
    g.push(D2D1::Matrix3x2F::Translation(0, (1 - s.notch) * 40));
    const float brake = f.lit.brake;
    g.alpha = base_ * in * (1 - 0.88f * brake);
    NavLayout l;
    l.x0 = CX - 176; l.x1 = CX + 176; l.y0 = 54; l.y1 = kDesignH; l.fadeX = 138; l.fadeY = 98;
    l.cam.cx = CX; l.cam.ey = 141; l.cam.hor = 6;
    const float far_ = smooth(12, 55, f.spd);
    l.cam.scale = lerp(4.9f, 4.1f, far_); l.cam.dist = lerp(56, 80, far_);
    l.col.road = op(pearl, lerp(0.42f, 0.62f, f.glass));
    l.col.route = ice; l.col.routeOff = op(ice, 0.45f);
    l.col.self = rgb(0xFFFFFF); l.col.selfShade = rgb(0xC8D2DE); l.col.bus = op(gold, 0.85f); l.col.brake = pal::red;
    if (!map_.draw(g, f, l) && f.hasEgo)             // no map: only moving lane marks
        for (float d = -std::fmod(s.odo, 12.f); d < 112; d += 12) if (d + 5 > 0) {
            const auto p = l.cam.at(-1.8f, std::max(0.f, d)), q = l.cam.at(-1.8f, d + 5);
            g.line(p.x, p.y, q.x, q.y, op(pearl, 0.40f * (1 - smooth(45, 112, d))), 1);
        }
    if (brake > 0.02f) {
        const float k = 0.80f + 0.20f * f.pulse;
        g.alpha = base_ * in * brake;
        g.emit = 0.75f * k;
        g.text(f.warn == 4 ? say("Bus stopped") : f.warn == 3 ? say("Emergency brake") : say("Brake now"), {f.warn == 4 ? 20.f : 27.f, 600, true}, CX, 84, mix(pal::red, pal::white, 0.32f), CENTER);
        g.emit = 0;
        const std::string who = warnThing(f.warnKind);
        g.text(f.warn == 4 ? say("Press the brake") : f.ttc > 0.05f ? who + "  \u00b7  " + dec(f.ttc) + " " + say("s") : who, {12.5f, 500, true}, CX, 107, pal::white, CENTER);
    }
    g.alpha = base_ * in;

    // speed
    const Col sc = f.over > 1 ? mix(pal::amber, pal::red, f.over - 1) : mix(pal::white, pal::amber, sat(f.over));
    g.emit = 0.12f + 0.75f * smooth(0.2f, 1.7f, f.over);
    g.text(num(f.spd), {50, 400, true}, XS, 84, sc, CENTER);
    g.emit = 0;
    g.text("km/h", {10.5f, 400, true}, XS, 112, soft_, CENTER);
    const auto& gs = f.glosa;
    const bool lim = f.slow.lim > 0, wave = gs.code > 0;
    const float lx = wave ? XS - 21 : XS, ly = 137;
    if (lim) {                                       // thin ring instead of a sign, fills up towards the limit
        const std::string t = num(f.slow.lim);
        g.emit = 0.30f + 0.5f * smooth(1, 2, f.over);
        g.ring(lx, ly, 12.4f, mix(rgb(0xF0564A), pal::red, sat(f.over - 1)), 2.6f);
        g.emit = 0;
        g.text(t, {t.size() > 2 ? 11.f : 13.5f, 700, true}, lx, ly, pal::white, CENTER);
    }
    if (wave) {
        const int c = std::clamp(gs.code, 1, 6);
        const Col k = c == 1 ? pal::green : c == 2 ? pal::amber : c < 5 ? pal::red : pal::white;
        const float x = lim ? lx + 18 : XS - 18;
        g.emit = 0.45f;
        g.text(gs.sec >= 0 ? sfmt("%d %s", gs.sec, say("s")) : sfmt("%d m", gs.dist), {13.5f, 600, true}, x, 131, k);
        g.emit = 0;
        g.text(c == 1 ? say("green light") : c == 2 ? say("green ends") : c < 5 ? say("red light") : c == 5 ? say("light ahead") : say("barrier"), kCap, x, 144.5f, op(k, 0.95f));
    }

    // next turn
    const auto& nv = f.nav;
    if (nv.w.route && (nv.onRoute || !std::isnan(nv.back))) {
        const bool end = nv.onRoute && nv.kind == omsi::Turn::None;
        const float d = !nv.onRoute ? nv.back : end ? nv.toEnd : nv.toTurn, near_ = nv.onRoute && !end ? 1 - smooth(60, 220, d) : 0;
        const bool now = nv.turning || (nv.onRoute && !end && d < 12);
        const Font vf{now ? 17.f : 21.f, 600, true};
        const std::string v = now ? say("now") : metersText(d);
        const float a0 = g.alpha, x = XN - 2;
        g.alpha = a0 * smooth(0, 0.45f, nv.age);
        if (near_ > 0.02f) g.glow(XN - 25, 80, 30, 26, op(ice, 0.30f * near_));       // background lights up when close
        g.emit = nv.onRoute ? 0.30f + 0.45f * near_ : 0.1f;
        NavMapView::arrow(g, nv, XN - 25, 80, 33, nv.onRoute ? ice : op(soft_, 0.95f));
        g.emit = 0.30f * near_;
        const float w = g.text(v, vf, x, 77, pal::white);
        g.emit = 0;
        if (!now) g.text(d >= 1000 ? "km" : "m", {11, 400, true}, x + w + 3, 80, soft_);
        const char* sub = nv.uturn ? say("turn back") : nv.detour ? say("new route") : !nv.onRoute ? (f.slow.passed ? say("to the route") : say("to the start")) : end ? say("end of trip") : nullptr;
        if (sub) g.text(sub, kCap, x, 93, nv.detour ? op(ice, 0.95f) : soft_);
        g.alpha = a0;
    }
    // distance to the stop
    const bool trip = f.slow.duty && !f.slow.done;
    if (trip && f.slow.atStop) {
        g.emit = 0.35f;
        g.text(say("At the stop"), {15, 600, true}, XN, 121, pal::green, CENTER);
        g.emit = 0;
    } else if (trip && !std::isnan(f.dist)) {
        const std::string v = f.dist >= 1000 ? dec(f.dist / 1000) : num(f.dist > 200 ? std::lround(f.dist / 10) * 10 : f.dist), u = f.dist >= 1000 ? "km" : "m";
        const Font vf{16, 600, true}, uf{10.5f, 400, true};
        const float w = g.width(v, vf), t = w + 3 + g.width(u, uf);
        const bool soon = f.alert.appr != 0;
        g.emit = soon ? 0.4f : 0;
        g.text(v, vf, XN - t / 2, 114, soon ? gold : pal::white);
        g.emit = 0;
        g.text(u, uf, XN - t / 2 + w + 3, 115.8f, soft_);
        g.text(say("to the stop"), kCap, XN, 128.5f, soft_, CENTER);
    }
    if (f.adas.on) {
        // brake assist mode (Alt+F8), who decides (Shift+F8) and distance (Ctrl+F8)
        const int m = std::clamp(f.adas.mode, 1, 3);
        assistText(g, f.adas, kCap, XN, V2, 6, 134, op(soft_, m == 3 ? 0.7f : 1));
    }
    else if (f.adasOff) g.text(say("Assistants off"), kCap, XN, V2, op(soft_, 0.7f), CENTER);
    warning(g, f);
    g.pop();
}

void YarimAy::warning(Gfx& g, const CockpitFrame& f) {           // one line right below the crescent
    const auto& q = f.lit;
    const int s = q.risk[1] > q.risk[0], t = q.tail[s] > 0.5f, l = q.lane[1] > q.lane[0];
    std::string v;
    Col c = pal::amber;
    float a = 0;
    if (q.fcw > 0.02f && q.brake < 0.3f) { v = std::string(warnThing(f.warnKind)) + " \u00b7 " + dec(f.ttc) + " " + say("s"); a = q.fcw; }
    else if (f.alert.ww) { v = say("Wrong way"); c = pal::red; a = 1; }
    else if (q.risk[s] > 0.02f) { v = std::string(q.risk[0] > 0.5f && q.risk[1] > 0.5f ? say("Both sides blocked") : s ? say("Right blind spot") : say("Left blind spot")) + (t ? std::string(" \u00b7 ") + say("rear") : ""); c = pal::red; a = q.risk[s]; }
    else if (q.lane[l] > 0.02f) { v = l ? say("Lane departure right") : say("Lane departure left"); a = q.lane[l]; }
    else if (q.asr > 0.02f) { v = say("ASR \u00b7 wheel spin"); a = q.asr; }
    if (v.empty()) return;
    g.emit = (0.30f + 0.35f * f.pulse) * a;
    g.text(v, {13, 700, true}, CX, 65, op(mix(c, pal::white, 0.18f), (0.84f + 0.16f * f.pulse) * a), CENTER);
    g.emit = 0;
}

// ---- left: gear, engine, temps, lamps ----
void YarimAy::left(Gfx& g, const CockpitFrame& f, const Scene& s) {
    if (group(g, s, 0)) {                            // gear with half moon pedals on both sides
        const float x = 455, y = 89, R = 27;
        g.dc->PushAxisAlignedClip({x - 22, y - 19, x + 23, y + 20}, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
        auto gear = [&](const std::string& t, float dy, float a) {
            const Col c = t == "R" ? pal::red : pal::white;
            g.emit = (t == "R" ? 0.5f : 0.12f) * a;
            const Font a1{32, 500, true}, a2{18, 600, true};
            if (t.size() > 1) {
                const float w = g.width(t.substr(0, 1), a1), n = g.width(t.substr(1), a2), x0 = x - (w + n + 1) / 2;
                g.text(t.substr(0, 1), a1, x0, y + dy, op(c, a));
                g.text(t.substr(1), a2, x0 + w + 1, y + dy + 5, op(ice, a));
            } else g.text(t, a1, x, y + dy, op(c, a), CENTER);
            g.emit = 0;
        };
        const float q = f.gearT, dv = (float)f.gearDir;
        if (q < 0.995f) gear(f.gearOld, dv * 32 * q, 1 - sat(q * 1.6f));
        gear(f.gear.empty() ? "N" : f.gear, -dv * 32 * (1 - q), sat(q * 1.4f));
        g.dc->PopAxisAlignedClip();
        for (int i = 0; i < 2; ++i) {
            const float d = i ? 1.f : -1.f, v = sat(i ? f.brk : f.thr);
            bow(g, x, y, R, d * 128, d * 38, op(idle_, 0.75f), 1.6f);
            g.emit = 0.65f;
            bow(g, x, y, R, d * 128, d * lerp(128, 38, v), i ? pal::red : pal::green, 2.8f);
            g.emit = 0;
            g.text(i ? say("brake") : say("gas"), {8.8f, 400, true}, x + d * 25, y + 26, soft_, CENTER);
        }
        g.pop();
    }
    if (group(g, s, 1)) {                            // rpm and engine
        const bool ready = f.slow.ready && f.rpm < 1;
        g.text(ready ? say("Ready") : num(f.rpm / 10) + (f.rpm >= 5 ? "0" : ""), {ready ? 18.f : 23.f, 500, true}, 366, 91, ready ? pal::green : pal::white, CENTER);
        if (!ready) g.text(say("rpm"), kCap, 366, 108, soft_, CENTER);
        float x = 338;
        if (f.hasNm) stack(g, x, num(f.nm), "Nm", pal::white);
        stack(g, x += 52, num(f.hp), say("hp"), pal::white);
        if (f.hasTurbo) stack(g, x + 52, f.turboUnit == "%" ? pct(f.turbo) : dec(f.turbo), f.turboUnit == "%" ? say("turbo") : f.turboUnit + " turbo", pal::white);
        g.pop();
    }
    if (group(g, s, 2)) {                            // air, engine, cabin, outside, fuel in equal steps
        float x = 46;
        constexpr float step = 53;
        if (!std::isnan(f.air)) stack(g, x, dec(f.air), say("air bar"), f.alert.air ? op(pal::red, 0.55f + 0.45f * f.pulse) : pal::white, f.alert.air ? 0.2f + 0.3f * f.pulse : 0);
        x += step;
        if (!std::isnan(f.eng)) {
            const float e = f.eng, cold = 1 - smooth(52, 66, e), hot = f.alert.eng ? 1 : smooth(96, 106, e);
            const Col c = mix(mix(pal::white, pal::blue, cold), pal::amber, smooth(96, 101, e));
            stack(g, x, num(e) + "\u00b0", say("engine"), mix(c, pal::red, f.alert.eng ? 1 : smooth(103, 108, e)), std::max(cold * 0.2f, hot * 0.5f));
        }
        x += step;
        if (!std::isnan(f.cabin)) {
            const int w = f.alert.cabin;
            const Col c = w <= -2 ? pal::blue : w == -1 ? mix(pal::blue, pal::white, 0.5f) : w == 1 ? mix(pal::amber, pal::white, 0.4f) : w >= 2 ? pal::red : pal::white;
            const std::string& h = f.slow.hv;
            stack(g, x, num(f.cabin) + "\u00b0", h == "cool" ? say("AC on") : h == "heat" ? say("heating") : say("cabin"), c, w ? 0.2f : 0);
        }
        x += step;
        if (!std::isnan(f.outT)) {                   // outside temp, ice warning at 3 C and below
            const float k = 1 - smooth(2.6f, 4.2f, f.outT);
            stack(g, x, num(f.outT) + "\u00b0", k > 0.5f ? say("outside · ice") : say("outside"), mix(pal::white, pal::blue, k), 0.35f * k);
            x += step;
        }
        if (!std::isnan(f.fuel)) stack(g, x, pct(f.fuel), f.slow.ev ? say("battery") : say("fuel"), f.alert.fuel ? mix(pal::amber, pal::red, f.pulse) : pal::white, f.alert.fuel ? 0.2f + 0.3f * f.pulse : 0);
        g.pop();
    }
    if (group(g, s, 3)) {                            // lamps follow the curve
        struct I { const Icon* i; const char* t; Lamp l; Col c; };
        const I row[] = {{&ic::left, nullptr, L_LEFT, pal::green}, {&ic::park, nullptr, L_PARK, pal::green}, {&ic::low, nullptr, L_LOW, pal::green}, {&ic::high, nullptr, L_HIGH, pal::high},
            {&ic::fog, nullptr, L_FOG, pal::amber}, {&ic::bulb, nullptr, L_SALON, rgb(0xFFE3A8)}, {nullptr, "P", L_HB, pal::red}, {nullptr, "H", L_SB, pal::amber}, {&ic::right, nullptr, L_RIGHT, pal::green}};
        float x = 50;
        for (auto& i : row) {
            const float on = f.lamp[i.l], y = inner(x) + 11.5f;
            const Col c = mix(idle_, i.c, on);
            g.emit = 0.95f * on;
            if (i.i) g.icon(*i.i, x, y, 15.5f, c, 1.15f + 0.15f * on);
            else { g.ring(x, y, 6.6f, c, 1.15f); g.text(i.t, {9.5f, 700, true}, x, y, c, CENTER); }
            g.emit = 0;
            x += 29;
        }
        g.pop();
    }
}

// ---- right: stops, passengers, doors, clock, STOP ----
void YarimAy::right(Gfx& g, const CockpitFrame& f, const Scene& s) {
    const auto& d = f.slow;
    std::vector<const StopItem*> n;
    size_t cur = 0;
    for (auto& c : d.chain) if (n.size() < 4) { if (c.role == "curr") cur = n.size(); n.push_back(&c); }
    const bool trip = d.duty && !n.empty();
    if (group(g, s, 0)) {
        if (trip) {
            constexpr float x0 = 1082, step = 100;
            auto P = [&](size_t i) { return x0 + i * step; };
            const float to = d.done ? P(n.size() - 1) : P(cur);
            if (const auto p = slice(g, 934, to, 1.6f)) {        // the way done fills the crescent
                g.emit = 0.30f;
                g.fill(p.Get(), g.lin(934, 0, to, 0, {{0, op(gold, 0)}, {0.45f, op(gold, 0.30f)}, {1, op(gold, 0.80f)}}));
                g.emit = 0;
            }
            for (size_t i = 0; i < n.size(); ++i) {
                const float x = P(i), y = mid(x);
                if (i == cur && !d.done) { g.emit = 0.9f; g.disc(x, y, 4.6f, gold); g.emit = 0; g.disc(x, y, 1.9f, rgb(0xFFF8EA)); continue; }
                g.disc(x, y, 2.5f, i < cur || d.done ? op(gold, 0.75f) : pearl);
                const Font nf{9.8f, 400, true};
                const float w = std::min(94.f, g.width(n[i]->name, nf));
                g.text(n[i]->name, nf, x - w / 2, inner(x) + 11.5f, op(soft_, i < cur ? 0.75f : 1), LEFT, w + 0.5f);
            }
        }
        const std::string t = !trip ? (d.dest.empty() ? say("No active trip") : d.dest) : d.done ? say("Trip complete") : n[cur]->name;
        const float x = 1064, y = 109, w = g.text(t, {19.5f, 600, true}, x, y, trip ? pal::white : soft_, LEFT, 196);
        if (trip && d.total > 0) {                   // trip progress as a filling moon
            g.emit = 0.25f;
            phase(g, x + w + 15, y, 6.2f, d.done ? 1 : (float)d.passed / d.total);
            g.emit = 0;
            g.text(sfmt("%d/%d", d.done ? d.total : d.passed, d.total), {11, 400, true}, x + w + 25, y + 0.5f, soft_);
        }
        g.pop();
    }
    const int nd = (int)std::min<size_t>(f.doors.size(), 6);
    if (nd && group(g, s, 1)) {
        const float pitch = nd > 4 ? 18.f : 25.f, W = 4.4f, x0 = 1236 - nd * pitch / 2, y0 = 124, y1 = 143;
        for (int i = 0; i < nd; ++i) {
            const auto& r = f.doors[i];
            const float o = r.open, a = smooth(0, 0.15f, o), on = r.req * (1 - a), m = x0 + i * pitch + pitch / 2, sp = 0.6f + 3.6f * o;
            if (on > 0.02f) g.glow(m, (y0 + y1) / 2, 15, 17, op(gold, 0.50f * on));
            const Col c = mix(mix(op(soft_, 0.62f), gold, on), pal::green, a);
            g.emit = std::max(0.85f * on, 0.55f * a);
            for (float k : {-1.f, 1.f}) {
                const float xa = k < 0 ? m - sp - W : m + sp;
                g.rr(xa, y0, xa + W, y1, 1.6f, op(c, 0.16f + 0.42f * on));
                g.rrLine(xa, y0, xa + W, y1, 1.6f, c, 1);
            }
            g.emit = 0;
            g.text(num(i + 1), {8.8f, 500, true}, m, 150, mix(mix(soft_, r.kind == 2 ? pal::blue : gold, on), pal::green, a), CENTER);
        }
        g.pop();
    }
    if (group(g, s, 2)) {
        if (d.pax >= 0) stack(g, 1088, d.cap > 0 ? sfmt("%d/%d", d.pax, d.cap) : num(d.pax), say("pax"), d.cap > 0 && d.pax > d.cap ? pal::amber : pal::white);
        if (d.duty && !std::isnan(d.delay)) {
            const float q = (float)d.delay;
            const int v = (int)std::floor(std::fabs(q) + 0.5f);
            const Col c = q < 0 ? mix(pal::white, pal::blue, smooth(20, 90, -q)) : mix(pal::white, pal::amber, smooth(15, 90, q));
            stack(g, 1150, sfmt("%s%d:%02d", v == 0 ? "" : q < 0 ? "\u2212" : "+", v / 60, v % 60), v < 30 ? say("on time") : q < 0 ? say("early") : say("late"), mix(c, pal::red, smooth(180, 300, q)));
        }
        g.pop();
    }
    if (group(g, s, 3)) {
        if (!d.clock.empty()) stack(g, 1336, d.clock.substr(0, 5), say("clock"), pal::white);
        if (!d.sys.empty()) stack(g, 1392, d.sys, "PC", op(soft_, 0.95f));
        const float on = f.lamp[L_STOP], x = 1466, y = 136;
        if (on > 0.02f) g.glow(x, y, 44, 24, op(pal::red, 0.60f * on));
        g.emit = on;
        g.text("STOP", {17, 700, true}, x, y, mix(idle_, mix(pal::red, rgb(0xFFFFFF), 0.72f), on), CENTER);
        bow(g, x, y, 27, -118, -62, mix(op(idle_, 0.7f), pal::red, on), 1.5f);
        bow(g, x, y, 27, 62, 118, mix(op(idle_, 0.7f), pal::red, on), 1.5f);
        g.emit = 0;
        g.pop();
    }
}

// draw everything
void YarimAy::draw(Gfx& g, const CockpitFrame& f, const Scene& s) {
    shape(f, s);
    base_ = f.fade;
    g.tone = lerp(0.74f, 1, sat((f.bright - 0.62f) / 0.38f));
    soft_ = mix(rgb(0xBCC2CB), rgb(0xE3E7ED), f.glass);
    idle_ = rgb(0xE2E6EC, lerp(0.40f, 0.50f, f.glass));
    moon(g, f, s);
    g.alpha = base_; g.emit = 0;
    alerts(g, f, s);
    greet(g, s);
    nav(g, f, s);
    left(g, f, s);
    right(g, f, s);
    g.emit = 0; g.alpha = base_;
    if (s.split) drawIbisView(g, f, s, [](float) { return 104.f; }, false, 62);
    else drawIbisView(g, f, s, [this](float x) { return rim(x) + 3; });
    g.emit = 0; g.alpha = base_;
    drawRadioBand(g, f, s, top_);
}
}  // namespace

std::unique_ptr<ICockpitStyle> makeYarimAy() { return std::make_unique<YarimAy>(); }
