// the warning of the assistants while the cockpit is off (F10): a small picture over the road, nothing is drawn without a danger
// 1 arc: the part of the arc that glows shows where the danger is. 2 pill: one line with a dark back
// collision, emergency brake, blind spot, lane
#include "lang.h"
#include "format.h"
#include "icons.h"
#include "style.h"
#include <algorithm>

namespace {
constexpr float CX = kAlertW / 2;
constexpr Col kLabel = rgb(0xD5DAE0);
float breath(float now, float hz, float low) { return low + (1 - low) * (0.5f - 0.5f * std::cos(now * 6.2832f * hz)); }
float front(const CockpitFrame& f) { return std::max(f.lit.fcw, f.lit.brake); }
float sides(const CockpitFrame& f) { return std::max(f.lit.risk[0], f.lit.risk[1]); }
float lanes(const CockpitFrame& f) { return std::max(f.lit.lane[0], f.lit.lane[1]); }

// big and small line of the warning
struct Words { std::string big, small, time; };
Words words(const CockpitFrame& f) {
    if (front(f) > 0.02f && f.warn) {
        Words w;
        w.big = f.warn == 4 ? say("Bus stopped") : f.warn == 3 ? say("Emergency brake") : f.warn == 2 ? say("Brake now") : warnThing(f.warnKind);
        w.small = f.warn == 4 ? say("Press the brake") : f.warn == 1 ? say("Keep your distance") : warnThing(f.warnKind);
        if (f.warn != 4 && f.ttc > 0.05f) w.time = dec(f.ttc) + " " + say("s");
        return w;
    }
    if (sides(f) < 0.02f) return {f.lit.lane[1] > f.lit.lane[0] ? say("Lane departure right") : say("Lane departure left"), "", ""};
    const bool l = f.lit.risk[0] > 0.3f, r = f.lit.risk[1] > 0.3f;
    return {l && r ? say("Both sides blocked") : f.lit.risk[1] > f.lit.risk[0] ? say("Right blind spot") : say("Left blind spot"), "", ""};
}
// longer words of other languages get smaller, never cut
Font fit(Gfx& g, const std::string& s, Font f, float w) { f.size *= std::min(1.f, w / std::max(1.f, g.width(s, f))); return f; }

void arc(Gfx& g, const CockpitFrame& f, const Words& w, float a, Col c) {
    ID2D1Geometry* p = g.path("M 112 68 Q 260 20 408 68");
    g.stroke(p, g.lin(112, 0, 408, 0, {{0, op(kLabel, 0)}, {0.16f, op(kLabel, 0.36f * a)}, {0.84f, op(kLabel, 0.36f * a)}, {1, op(kLabel, 0)}}), 2.f);
    auto part = [&](float x, float half, Col k, float v) {
        if (v < 0.01f) return;
        g.emit = 0.9f;
        ID2D1Brush* b = g.lin(x - half, 0, x + half, 0, {{0, op(k, 0)}, {0.28f, op(k, v)}, {0.72f, op(k, v)}, {1, op(k, 0)}});
        g.stroke(p, b, g.light ? 6.f : 3.4f);
        g.emit = 0;
    };
    const float n = front(f), r = sat(f.lit.brake * 1.3f);
    part(CX + std::clamp(f.warnDir / 45.f, -1.f, 1.f) * 94, lerp(48, 70, r), c, n * lerp(0.9f, breath(f.now, 2.1f, 0.7f), r));
    for (int i = 0; i < 2; ++i) {
        part(i ? 370.f : 150.f, 54, pal::red, f.lit.risk[i] * breath(f.now, 1.7f, 0.65f));
        part(i ? 370.f : 150.f, 54, pal::amber, f.lit.lane[i] * (1 - f.lit.risk[i]));
    }
    g.alpha = a;
    const std::string low = w.time.empty() ? w.small : w.small + "  \u00b7  " + w.time;
    g.text(w.big, fit(g, w.big, {16.5f, 700, true}, 215), CX, low.empty() ? 67.f : 64.f, pal::white, CENTER);
    if (!low.empty()) g.text(low, fit(g, low, {12, 600, true}, 230), CX, 82, rgb(0xF2F5F8), CENTER);
}

void pill(Gfx& g, const CockpitFrame& f, const Words& w, float a, Col c) {
    const Font big = fit(g, w.big, {18, 700, true}, 250), small = fit(g, w.small, {12, 500, true}, 250), time{18, 600, true};
    const bool side = front(f) <= 0.02f;
    const float tw = std::max(g.width(w.big, big), w.small.empty() ? 0.f : g.width(w.small, small)), vw = w.time.empty() ? 0.f : g.width(w.time, time) + 22;
    const float half = (tw + vw + 24 + 12 + 2 * 20) / 2, y0 = 34, y1 = 84, cy = (y0 + y1) / 2;
    const float beat = side || f.lit.brake > 0.1f ? breath(f.now, 2.f, 0.62f) : 0.9f;
    g.rr(CX - half, y0, CX + half, y1, 25, rgb(0x0E1114, 0.66f));
    g.emit = 0.5f;
    g.rrLine(CX - half, y0, CX + half, y1, 25, op(c, beat), 1.8f);
    static constexpr Icon warn{"M12 3.6 L21.6 20.2 H2.4 Z M12 9.6 V14.4", "M12 16.2 A1 1 0 1 1 11.99 16.2 Z"};
    static constexpr Icon left{"M14.5 5 L7.5 12 L14.5 19", nullptr}, right{"M9.5 5 L16.5 12 L9.5 19", nullptr};
    const bool r = sides(f) < 0.02f ? f.lit.lane[1] > f.lit.lane[0] : f.lit.risk[1] > f.lit.risk[0];
    g.icon(!side ? warn : r ? right : left, CX - half + 32, cy, 25, c, 2.1f);
    g.emit = 0;
    const float x = CX - half + 20 + 24 + 12;
    g.text(w.big, big, x, w.small.empty() ? cy : cy - 8.5f, pal::white);
    if (!w.small.empty()) g.text(w.small, small, x, cy + 11, kLabel);
    if (vw > 0) g.text(w.time, time, CX + half - 20, cy, pal::white, RIGHT);
    (void)a;
}
}  // namespace

float alertLevel(const CockpitFrame& f) { return std::max({front(f), sides(f), lanes(f)}); }

void drawAlert(Gfx& g, const CockpitFrame& f, int kind) {
    const float a = sat(alertLevel(f)) * f.fade;
    if (a < 0.01f || kind < 1) return;
    const Words w = words(f);
    const float r = front(f) > 0.02f ? sat(f.lit.brake * 1.3f) : sat(sides(f) * 1.3f);
    const Col c = mix(pal::amber, pal::red, r);
    g.alpha = kind == 1 ? f.fade : a;
    g.push(D2D1::Matrix3x2F::Translation(0, (1 - a) * -7));
    if (kind == 1) arc(g, f, w, a, c); else pill(g, f, w, a, c);
    g.pop();
    g.alpha = 1;
}
