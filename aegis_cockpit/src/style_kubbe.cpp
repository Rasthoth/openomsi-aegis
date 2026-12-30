// style 1: Kubbe (dome). no panel, one hairline across the screen with a clear navigation notch in the middle
// the line carries info: rpm on the left, stop chain on the right. soft shadow instead of a background
#include "lang.h"
#include "format.h"
#include "icons.h"
#include "nav_map_view.h"
#include "style.h"
#include <algorithm>

const char* warnThing(int k) { return k == 2 ? say("Pedestrian") : k == 3 ? say("Obstacle") : k == 4 ? say("Parked car") : say("Vehicle ahead"); }
std::string assistLine(const Telemetry::Adas& a) {
    if (a.mode >= 3) return say("Emergency brake off");
    const char* brain[] = {say("Single brain"), say("Dual brain"), say("Mixed")};
    const char* dist[] = {say("Far"), say("Medium"), say("Near")};
    std::string t = a.mode == 2 ? say("Warning only") : say("Emergency brake");
    if (a.brain >= 1 && a.brain <= 3) t += std::string(" \u00b7 ") + brain[a.brain - 1] + " \u00b7 " + dist[std::clamp(a.dist, 1, 3) - 1];
    return t;
}
void assistText(Gfx& g, const Telemetry::Adas& a, Font f, float x, float y, float up, float w, Col c) {
    const std::string t = assistLine(a), dot = " \u00b7 ";
    const size_t cut = t.find(dot);
    auto row = [&](const std::string& s, float yy) {
        Font k = f;
        k.size *= std::min(1.f, w / std::max(1.f, g.width(s, k)));
        g.text(s, k, x, yy, c, CENTER);
    };
    if (cut == std::string::npos || g.width(t, f) <= w) return row(t, y);
    f.size *= 0.94f;
    row(t.substr(0, cut), y - up);
    row(t.substr(cut + dot.size()), y - up + 10.2f);
}

namespace {
constexpr float CX = 768, L = 102, DY = 44, PI = 3.14159265f;    // L: line height, DY: top of the notch
constexpr float XB = 214, XT = 146;                              // shoulder ends at the line and at the top (from the center)
constexpr float R1 = 119, R2 = 143;                              // the two rows of the wings

constexpr Font kVal{14.5f, 600, true}, kUnit{10, 400, true};

// the style
class Kubbe final : public ICockpitStyle {
public:
    const char* name() const override { return "kubbe"; }
    void release() override { line_.Reset(); key_ = -1; map_.release(); }
    void ambient(Gfx& g, const CockpitFrame& f, const Scene& s) override;
    void draw(Gfx& g, const CockpitFrame& f, const Scene& s) override;
private:
    void contour(Gfx& g, const CockpitFrame& f, const Scene& s);
    void road(Gfx& g, const CockpitFrame& f, const Scene& s);
    void nav(Gfx& g, const CockpitFrame& f, const Scene& s);
    void left(Gfx& g, const CockpitFrame& f, const Scene& s);
    void right(Gfx& g, const CockpitFrame& f, const Scene& s);
    // group slides out from the notch into place, false = not visible
    // only one warning line, always the most important one
    void warning(Gfx& g, const CockpitFrame& f, float x, float y);
    bool group(Gfx& g, const Scene& s, int i, float dir);
    float unit(Gfx& g, float x, float y, const std::string& v, const std::string& u, Col c, Font f = kVal);
    Com<ID2D1PathGeometry> line_;
    NavMapView map_;
    float key_ = -1, base_ = 1;
    Col soft_, idle_;
};

// ---- ambient shadow: two soft dark areas without edges, the notch middle stays clear ----
void Kubbe::ambient(Gfx& g, const CockpitFrame& f, const Scene& s) {
    const float a = lerp(0.44f, 0.06f, f.glass) * f.fade;
    auto blob = [&](float x, float rx, float ry, float k) {
        const float q = a * k;
        if (q < 0.004f) return;
        g.dc->FillEllipse({{x, 168}, rx, ry}, g.rad(x, 168, rx, ry, {{0, rgb(0, q)}, {0.30f, rgb(0, q * 0.88f)}, {0.52f, rgb(0, q * 0.62f)}, {0.72f, rgb(0, q * 0.30f)}, {0.88f, rgb(0, q * 0.08f)}, {1, rgb(0, 0)}}));
    };
    const float side = std::max({s.wing[0] * 0.5f + s.wing[3] * 0.5f, s.split ? s.field[0] : 0.f});
    blob(CX - 470, 560, 118, side);
    blob(CX + 470, 560, 118, side);
    blob(CX, 800, 104, std::max(s.split ? 0.f : s.field[0], 0.75f * s.hello * smooth(0.6f, 2.4f, s.helloT)));
    // small support for speed and direction, clear above the road
    blob(CX - 122, 120, 150, 0.52f * s.notch);
    blob(CX + 122, 120, 150, 0.52f * s.notch);
    drawAdasSpill(g, f, s, {nullptr, CX, L, lerp(L, DY, s.notch), XB, XT});
    // behind the radio text
    const float q = a * 0.80f * smooth(0.2f, 1, s.band) * lerp(1, 0.4f, f.lit.brake), by = lerp(L, DY, s.notch) - 26;
    if (q > 0.004f) g.dc->FillEllipse({{CX, by}, 430, 44}, g.rad(CX, by, 430, 44, {{0, rgb(0, q)}, {0.45f, rgb(0, q * 0.72f)}, {0.75f, rgb(0, q * 0.24f)}, {1, rgb(0, 0)}}));
}

// ---- the line: 1 pixel, fades at the ends ----
void Kubbe::contour(Gfx& g, const CockpitFrame& f, const Scene& s) {
    if (!line_ || key_ != s.notch) {
        key_ = s.notch;
        const float y = lerp(L, DY, s.notch), m = (XB - XT) * 0.55f;
        line_ = g.build(sfmt("M 0 %.2f L %.2f %.2f C %.2f %.2f %.2f %.2f %.2f %.2f L %.2f %.2f C %.2f %.2f %.2f %.2f %.2f %.2f L 1536 %.2f",
            L, CX - XB, L, CX - XB + m, L, CX - XT - m, y, CX - XT, y, CX + XT, y, CX + XT + m, y, CX + XB - m, L, CX + XB, L, L));
    }
    if (!line_) return;
    g.alpha = f.fade * lerp(0.72f, 1, f.bright);
    const float r = 0.5f * s.line, a = lerp(0.30f, 0.44f, f.glass);
    auto silver = [&](float k) { return rgb(0xF2F0EC, a * k); };
    if (r > 0.004f)
        g.stroke(line_.Get(), g.lin(0, 0, kDesignW, 0, {{0, silver(0)}, {0.5f - r, silver(0)}, {0.5f - r * 0.72f, silver(0.62f)}, {0.5f - r * 0.2f, silver(1)}, {0.5f, silver(1.25f)},
            {0.5f + r * 0.2f, silver(1)}, {0.5f + r * 0.72f, silver(0.62f)}, {0.5f + r, silver(0)}, {1, silver(0)}}), g.px());

    // light moving on the line: p position 0..1, w half width
    auto light = [&](float p, float w, float k, Col c) {
        if (k < 0.01f) return;
        const std::initializer_list<Stop> st = {{0, op(c, 0)}, {0.30f, op(c, 0.10f * k)}, {0.5f, op(c, 0.95f * k)}, {0.70f, op(c, 0.10f * k)}, {1, op(c, 0)}};
        const float e = g.emit;
        g.emit = 0.75f;
        g.stroke(line_.Get(), g.lin((p - w) * kDesignW, 0, (p + w) * kDesignW, 0, st), g.light ? 1.6f : 1.15f);
        g.emit = e;
    };
    const Col warm = rgb(0xFFF1E0);
    const float tip = 1 - smooth(0.72f, 0.985f, s.line);         // light at the tips while the line is drawn
    if (s.line > 0.01f && s.helloT >= 0) { light(0.5f - r * 0.9f, 0.085f, tip * smooth(0, 0.08f, s.line), warm); light(0.5f + r * 0.9f, 0.085f, tip * smooth(0, 0.08f, s.line), warm); }
    if (s.sweep >= 0) {                                          // from the top to both sides, once
        const float q = s.sweep, d = 0.56f * (1 - (1 - q) * (1 - q) * (1 - q)), k = smooth(0, 0.10f, q) * (1 - smooth(0.62f, 1, q));
        light(0.5f - d, 0.075f, k, warm); light(0.5f + d, 0.075f, k, warm);
    }
    if (s.wipe >= 0) light(lerp(-0.05f, 1.05f, smooth(0, 1, s.wipe)), 0.11f, smooth(0, 0.12f, s.wipe) * (1 - smooth(0.85f, 1, s.wipe)), warm);
    if (s.glint >= 0) light(lerp(0.30f, 0.70f, smooth(0, 1, s.glint)), 0.06f, 0.6f * std::sin(s.glint * PI), warm);
}

// ---- navigation: 2.5d map without background, camera steps back a bit with speed ----
void Kubbe::road(Gfx& g, const CockpitFrame& f, const Scene& s) {
    NavLayout l;
    l.x0 = CX - 132; l.x1 = CX + 132; l.y0 = DY; l.y1 = kDesignH;
    l.cam.cx = CX; l.cam.ey = 139; l.cam.hor = 16; l.fadeY = 139 - DY - 2;   // horizon is above the notch, so far bends are not squeezed
    const float far_ = smooth(12, 55, f.spd);
    l.cam.scale = lerp(4.6f, 3.9f, far_); l.cam.dist = lerp(56, 78, far_);
    l.col.road = mix(rgb(0xECEAE6, 0.42f), rgb(0xF6F5F2, 0.62f), f.glass);
    l.col.route = pal::orange; l.col.routeOff = op(pal::orange, 0.45f);
    l.col.brake = pal::red;
    if (map_.draw(g, f, l) || !f.hasEgo) return;
    // no map yet: only moving lane marks
    for (float d = -std::fmod(s.odo, 12.f); d < 112; d += 12) if (d + 5 > 0) {
        const auto p = l.cam.at(-1.8f, std::max(0.f, d)), q = l.cam.at(-1.8f, d + 5);
        g.line(p.x, p.y, q.x, q.y, rgb(0xECEAE6, 0.40f * (1 - smooth(45, 112, d))), 1);
    }
}

// speed, turn, distance
void Kubbe::nav(Gfx& g, const CockpitFrame& f, const Scene& s) {
    const float in = smooth(0.50f, 0.98f, s.notch);
    if (in < 0.004f) return;
    g.push(D2D1::Matrix3x2F::Translation(0, (1 - s.notch) * 46));
    const float stop = f.lit.brake;                  // brake call: road steps back, the middle belongs to the warning
    g.alpha = base_ * in * (1 - 0.88f * stop);
    road(g, f, s);
    if (stop > 0.02f) {
        const float k = 0.80f + 0.20f * f.pulse;
        g.alpha = base_ * in * stop;
        g.emit = 0.75f * k;
        g.text(f.warn == 4 ? say("Bus stopped") : f.warn == 3 ? say("Emergency brake") : say("Brake now"), {f.warn == 4 ? 17.f : 23.f, 700, true}, CX, 84, mix(pal::red, pal::white, 0.30f), CENTER);
        g.emit = 0;
        const std::string who = warnThing(f.warnKind);
        g.text(f.warn == 4 ? say("Press the brake") : f.ttc > 0.05f ? who + "  \u00b7  " + dec(f.ttc) + " " + say("s") : who, {11.5f, 500, true}, CX, 104, pal::white, CENTER);
    }
    g.alpha = base_ * in;

    // speed: amber close to the limit, red above
    const float sx = 646;
    const Col sc = f.over > 1 ? mix(pal::amber, pal::red, f.over - 1) : mix(pal::white, pal::amber, sat(f.over));
    g.emit = 0.10f + 0.75f * smooth(0.2f, 1.7f, f.over);
    g.text(num(f.spd), {43, 500, true}, sx, 78, sc, CENTER);
    g.emit = 0;
    g.text("km/h", kUnit, sx, 102, soft_, CENTER);
    const auto& gs = f.glosa;
    const bool lim = f.slow.lim > 0, wave = gs.code > 0;
    const float lx = wave ? 629 : sx;
    if (lim) {
        const std::string t = num(f.slow.lim);
        g.emit = 0.45f * smooth(1, 2, f.over);
        g.disc(lx, 130, 13.2f, rgb(0xE3473D));
        g.emit = 0;
        g.disc(lx, 130, 10.4f, rgb(0xFBFAF8));
        g.text(t, {t.size() > 2 ? 10.f : 12.5f, 700, true}, lx, 130, rgb(0x141414), CENTER);
    }
    if (wave) {
        const int c = std::clamp(gs.code, 1, 6);
        const Col k = c == 1 ? pal::green : c == 2 ? pal::amber : c < 5 ? pal::red : pal::white;
        const float x = lim ? lx + 18 : sx - 16;
        g.emit = 0.45f;
        g.text(gs.sec >= 0 ? sfmt("%d %s", gs.sec, say("s")) : sfmt("%d m", gs.dist), {13.5f, 600, true}, x, 125, k);
        g.emit = 0;
        // traffic light advice
        g.text(c == 1 ? say("green light") : c == 2 ? say("green ends") : c < 5 ? say("red light") : c == 5 ? say("light ahead") : say("barrier"), {9, 500, true}, x, 138, op(k, 0.95f));
    }

    // next turn and distance, below that the distance to the stop
    const float rx = 890;
    const auto& nv = f.nav;
    if (nv.w.route && (nv.onRoute || !std::isnan(nv.back))) {
        const bool end = nv.onRoute && nv.kind == omsi::Turn::None;
        const float d = !nv.onRoute ? nv.back : end ? nv.toEnd : nv.toTurn, near_ = nv.onRoute && !end ? 1 - smooth(60, 220, d) : 0;
        const Font vf{17.5f, 600, true}, uf{10.5f, 400, true};
        const bool now = nv.turning || (nv.onRoute && !end && d < 12);
        const std::string v = now ? say("now") : metersText(d), u = now ? "" : d >= 1000 ? "km" : "m";
        const float wv = g.width(v, now ? Font{14.5f, 600, true} : vf), x = rx - 43;             // arrow stays, only the number changes
        const float a0 = g.alpha;
        g.alpha = a0 * smooth(0, 0.45f, nv.age);             // new turn fades in
        g.emit = nv.onRoute ? 0.30f + 0.40f * near_ : 0.1f;
        NavMapView::arrow(g, nv, x + 15, 72, 27, nv.onRoute ? pal::orange : op(soft_, 0.95f));
        g.emit = 0.35f * near_;
        g.text(v, now ? Font{14.5f, 600, true} : vf, x + 36, 71, pal::white);
        g.emit = 0;
        if (!u.empty()) g.text(u, uf, x + 36 + wv + 2.5f, 73.5f, soft_);
        const char* sub = nv.uturn ? say("turn back") : nv.detour ? say("new route") : !nv.onRoute ? (f.slow.passed ? say("to the route") : say("to the start")) : nullptr;
        if (sub) g.text(sub, {9.2f, 400, true}, x + 36, 84.5f, soft_);
        g.alpha = a0;
    }
    const bool trip = f.slow.duty && !f.slow.done;
    if (trip && f.slow.atStop) {
        g.emit = 0.3f;
        g.text(say("At the stop"), {13.5f, 600, true}, rx, 105, pal::green, CENTER);
        g.emit = 0;
    } else if (trip && !std::isnan(f.dist)) {
        const std::string v = f.dist >= 1000 ? dec(f.dist / 1000) : num(f.dist > 200 ? std::lround(f.dist / 10) * 10 : f.dist), u = f.dist >= 1000 ? "km" : "m";
        const Font vf{14.5f, 600, true}, uf{10, 400, true};
        const float w = g.width(v, vf), t = w + 3 + g.width(u, uf);
        const bool soon = f.alert.appr != 0;
        g.emit = soon ? 0.4f : 0;
        g.text(v, vf, rx - t / 2, 101.5f, soon ? pal::amber : pal::white);
        g.emit = 0;
        g.text(u, uf, rx - t / 2 + w + 3, 103.2f, soft_);
        g.text(say("to the stop"), {9.2f, 400, true}, rx, 115, soft_, CENTER);
    }
    if (f.adas.on) {
        // brake assist mode (Alt+F8), who decides (Shift+F8) and distance (Ctrl+F8)
        const int m = std::clamp(f.adas.mode, 1, 3);
        assistText(g, f.adas, kUnit, rx, 129, 4.2f, 160, op(soft_, m == 3 ? 0.7f : 1));
    }
    else if (f.adasOff) g.text(say("Assistants off"), kUnit, rx, 129, op(soft_, 0.7f), CENTER);
    warning(g, f, rx, 145);
    g.pop();
}

// the one warning line
void Kubbe::warning(Gfx& g, const CockpitFrame& f, float x, float y) {
    const auto& q = f.lit;
    const int s = q.risk[1] > q.risk[0], t = q.tail[s] > 0.5f, l = q.lane[1] > q.lane[0];
    std::string v;
    Col c = pal::amber;
    float a = 0;
    if (q.fcw > 0.02f && q.brake < 0.3f) { v = std::string(warnThing(f.warnKind)) + " \u00b7 " + dec(f.ttc) + " " + say("s"); a = q.fcw; }
    else if (f.alert.ww) { v = say("Wrong way"); c = pal::red; a = 1; }
    else if (q.risk[s] > 0.02f) {
        v = std::string(q.risk[0] > 0.5f && q.risk[1] > 0.5f ? say("Both sides blocked") : s ? say("Right blind spot") : say("Left blind spot")) + (t ? std::string(" \u00b7 ") + say("rear") : "");
        c = pal::red; a = q.risk[s];
    }
    else if (q.lane[l] > 0.02f) { v = l ? say("Lane departure right") : say("Lane departure left"); a = q.lane[l]; }
    else if (q.asr > 0.02f) { v = say("ASR \u00b7 wheel spin"); a = q.asr; }
    if (v.empty()) return;
    const float k = 0.84f + 0.16f * f.pulse;
    g.emit = (0.30f + 0.35f * f.pulse) * a;
    g.text(v, {11, 700, true}, x, y, op(mix(c, pal::white, 0.16f), k * a), CENTER);
    g.emit = 0;
}

// ---- wings ----
bool Kubbe::group(Gfx& g, const Scene& s, int i, float dir) {
    const float q = s.wing[i];
    if (q < 0.01f) return false;
    g.push(D2D1::Matrix3x2F::Translation(-dir * (1 - q) * 64, 0));
    g.alpha = base_ * smooth(0.46f, 0.99f, q);       // not visible while still over the next group
    g.emit = 0;
    return true;
}
// value + unit
float Kubbe::unit(Gfx& g, float x, float y, const std::string& v, const std::string& u, Col c, Font f) {
    x += g.text(v, f, x, y, c) + 3;
    return u.empty() ? x : x + g.text(u, kUnit, x, y + (f.size - kUnit.size) * 0.34f, soft_);
}

// left wing
void Kubbe::left(Gfx& g, const CockpitFrame& f, const Scene& s) {
    // 0: gear and pedals
    if (group(g, s, 0, -1)) {
        const float gx = 552, gy = 130;
        g.dc->PushAxisAlignedClip({gx - 32, gy - 21, gx + 30, gy + 21}, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
        auto gear = [&](const std::string& t, float dy, float a) {
            const Col c = t == "R" ? pal::red : pal::white;
            g.emit = (t == "R" ? 0.5f : 0.10f) * a;
            if (t.size() > 1) {                      // gear number, small next to the letter
                const Font a1{35, 500, true}, a2{20, 500, true};
                const float w = g.width(t.substr(0, 1), a1), n = g.width(t.substr(1), a2), x = gx - (w + n + 1) / 2;
                g.text(t.substr(0, 1), a1, x, gy + dy, op(c, a));
                g.text(t.substr(1), a2, x + w + 1, gy + dy + 5.3f, op(pal::orange, a));
            } else g.text(t, {35, 500, true}, gx, gy + dy, op(c, a), CENTER);
            g.emit = 0;
        };
        const float q = f.gearT, dv = (float)f.gearDir;
        if (q < 0.995f) gear(f.gearOld, dv * 34 * q, 1 - sat(q * 1.6f));
        gear(f.gear.empty() ? "N" : f.gear, -dv * 34 * (1 - q), sat(q * 1.4f));
        g.dc->PopAxisAlignedClip();
        float push = 0;
        auto pedal = [&](float x, float v, Col c, const char* t) {
            const float y0 = 113, y1 = 142, h = (y1 - y0) * sat(v);
            g.line(x, y0, x, y1, op(idle_, 0.75f), 1.8f);
            if (h > 0.6f) { g.emit = 0.65f; g.line(x, y1 - h, x, y1, c, 2.4f); g.emit = 0; }
            g.text(t, {8.6f, 400, true}, x + push, 151.5f, soft_, CENTER);
        };
        const char *gas = say("gas"), *brake = say("brake");
        // long words move apart a bit
        push = std::max(0.f, (g.width(gas, {8.6f, 400, true}) + g.width(brake, {8.6f, 400, true})) / 2 + 4 - 18) / 2;
        push = -push; pedal(583.5f, f.thr, pal::green, gas);
        push = -push; pedal(601.5f, f.brk, pal::red, brake);
        g.pop();
    }
    // 1: rpm under the line, torque, power, turbo
    if (group(g, s, 1, -1)) {
        constexpr int N = 32;
        const float x0 = 306, st = 208.f / N, lit = s.rpmBar * N, yb = 125;
        for (int i = 0; i < N; ++i) {
            const float p = (i + 0.5f) / N, x = x0 + i * st, h = 4.5f + 9.5f * p * p + 2 * p, on = sat(lit - i);
            const Col c = p < 0.80f ? pal::white : p < 0.91f ? pal::amber : pal::red;
            const float lead = 1 - smooth(0, 5, lit - i);        // front edge is brighter
            g.emit = on * (p < 0.80f ? 0.10f + 0.30f * lead : 0.6f);
            g.rr(x, yb - h, x + st - 2.1f, yb, 0.9f, mix(idle_, c, on));
        }
        g.emit = 0;
        const bool ready = f.slow.ready && f.rpm < 1;
        if (ready) g.text(say("Ready"), kVal, x0, R2, pal::green);
        else unit(g, x0, R2, num(f.rpm / 10) + (f.rpm >= 5 ? "0" : ""), say("rpm"), pal::white);
        const Font sm{12.5f, 500, true};
        if (f.hasNm) unit(g, x0 + 61, R2 + 0.5f, num(f.nm), "Nm", pal::white, sm);
        unit(g, x0 + 113, R2 + 0.5f, num(f.hp), say("hp"), pal::white, sm);
        if (f.hasTurbo) unit(g, x0 + 155, R2 + 0.5f, f.turboUnit == "%" ? pct(f.turbo) : dec(f.turbo), f.turboUnit == "%" ? say("turbo") : f.turboUnit + " turbo", pal::white, sm);
        g.pop();
    }
    // 2: air, coolant, cabin, fuel
    if (group(g, s, 2, -1)) {
        auto metric = [&](const Icon& i, float x, const std::string& v, const std::string& u, Col c, float tint) {
            g.emit = 0.6f * tint;
            g.icon(i, x + 6, R2, 13.5f, mix(soft_, c, tint > 0 ? 1.f : 0.f), 1.1f);
            g.emit = 0.5f * tint;
            const float e = x + 16 + g.text(v, kVal, x + 16, R2, c);
            g.emit = 0;
            g.text(u, {9, 400, true}, e + 2.5f, R2 + 2, soft_);
        };
        if (!std::isnan(f.air)) {
            const bool al = f.alert.air;
            metric(ic::air, 40, dec(f.air), "bar", al ? op(pal::red, 0.55f + 0.45f * f.pulse) : pal::white, al ? 0.4f + 0.6f * f.pulse : 0);
        }
        if (!std::isnan(f.eng)) {                    // cold blue -> neutral -> amber -> red
            const float e = f.eng, cold = 1 - smooth(52, 66, e), hot = f.alert.eng ? 1 : smooth(96, 106, e);
            Col c = mix(mix(pal::white, pal::blue, cold), pal::amber, smooth(96, 101, e));
            metric(ic::thermo, 106, num(e) + "\u00b0", say("engine"), mix(c, pal::red, f.alert.eng ? 1 : smooth(103, 108, e)), std::max(cold * 0.4f, hot));
        }
        if (!std::isnan(f.cabin)) {
            const int w = f.alert.cabin;
            const Col c = w <= -2 ? pal::blue : w == -1 ? mix(pal::blue, pal::white, 0.5f) : w == 1 ? mix(pal::amber, pal::white, 0.4f) : w >= 2 ? pal::red : pal::white;
            const std::string& h = f.slow.hv;
            const bool cool = h == "cool", warm = h == "heat";
            metric(cool ? ic::snow : warm ? ic::heat : ic::cabin, 172, num(f.cabin) + "\u00b0", cool ? say("AC on") : warm ? say("heating") : say("cabin"), c, w ? 0.4f : 0);
        }
        if (!std::isnan(f.fuel))
            metric(f.slow.ev ? ic::batt : ic::fuel, 238, pct(f.fuel), "", f.alert.fuel ? mix(pal::amber, pal::red, f.pulse) : pal::white, f.alert.fuel ? 0.4f + 0.6f * f.pulse : 0);
        g.pop();
    }
    // 3: lamps
    if (group(g, s, 3, -1)) {
        struct I { const Icon* i; Lamp l; Col c; };
        const I row[] = {{&ic::left, L_LEFT, pal::green}, {&ic::park, L_PARK, pal::green}, {&ic::low, L_LOW, pal::green}, {&ic::high, L_HIGH, pal::high},
            {&ic::fog, L_FOG, pal::amber}, {&ic::bulb, L_SALON, rgb(0xFFE3A8)}, {&ic::right, L_RIGHT, pal::green}};
        float x = 47;
        for (auto& i : row) {
            const float on = f.lamp[i.l];
            g.emit = 0.95f * on;
            g.icon(*i.i, x, R1, 15.5f, mix(idle_, i.c, on), 1.15f + 0.15f * on);
            x += 27.5f;
        }
        auto letter = [&](float px, const char* t, float on, Col c) {   // P / H in a circle
            g.emit = 0.95f * on;
            const Col k = mix(idle_, c, on);
            g.ring(px, R1, 6.6f, k, 1.15f);
            g.text(t, {9.5f, 700, true}, px, R1, k, CENTER);
            g.emit = 0;
        };
        letter(243, "P", f.lamp[L_HB], pal::red);
        letter(266, "H", f.lamp[L_SB], pal::amber);
        g.pop();
    }
}

// right wing
void Kubbe::right(Gfx& g, const CockpitFrame& f, const Scene& s) {
    const auto& d = f.slow;
    std::vector<const StopItem*> n;
    size_t cur = 0;
    for (auto& c : d.chain) if (n.size() < 4) { if (c.role == "curr") cur = n.size(); n.push_back(&c); }
    const bool trip = d.duty && !n.empty();
    const float X = 984;
    // 0: stop chain on the line, active stop below
    if (group(g, s, 0, 1)) {
        if (trip) {
            const float x0 = X + 3, step = 96, last = (float)n.size() - 1;
            auto P = [&](size_t i) { return x0 + i * step; };
            if (cur > 0) {
                g.emit = 0.6f;
                g.line(P(0), L, P(cur), L, g.lin(P(0), 0, P(cur), 0, {{0, op(pal::orange, 0.25f)}, {1, pal::orange}}), 1.5f);
                g.emit = 0;
            }
            for (size_t i = 0; i < n.size(); ++i) {
                if (i == cur && !d.done) { g.emit = 0.9f; g.disc(P(i), L, 3.9f, pal::orange); g.emit = 0; g.disc(P(i), L, 1.5f, rgb(0xFFF3E4)); }
                else g.disc(P(i), L, 2.3f, i < cur ? op(pal::orange, 0.6f) : rgb(0xDDDAD5));
            }
            const Font nf{9.6f, 400, true};
            float lo = x0 - 3;
            for (size_t i = 0; i < n.size(); ++i) {              // move aside or shorten if it would touch the neighbor
                if (i == cur) continue;
                const bool nextCur = i + 1 == cur, end = i == (size_t)last;
                const float hi = end ? P(i) + 38 : nextCur ? P(i) + step * 0.8f : P(i) + step / 2 - 3;
                const float l0 = std::max(lo, P(i) - step * 0.8f), w = std::min(g.width(n[i]->name, nf), hi - l0), tx = std::clamp(P(i) - w / 2, l0, hi - w);
                g.text(n[i]->name, nf, tx, 115.5f, op(soft_, i < cur ? 0.75f : 1), LEFT, w + 0.5f);
                lo = tx + w + 7;
            }
        }
        const std::string t = !trip ? (d.dest.empty() ? say("No active trip") : d.dest) : d.done ? say("Trip complete") : n[cur]->name;
        const Font big{18, 600, true};
        const float w = g.text(t, big, X, 139, trip ? pal::white : soft_, LEFT, 186);
        if (trip && d.total > 0) g.text(sfmt("%d/%d", d.done ? d.total : d.passed, d.total), {11, 400, true}, X + w + 9, 141, soft_);
        g.pop();
    }
    // 1: doors, leaves really open, orange light on request
    const int nd = (int)std::min<size_t>(f.doors.size(), 6);
    if (nd && group(g, s, 1, 1)) {
        const float pitch = nd > 4 ? 18.f : 27.f, W = 4.4f, x0 = 1327 - nd * pitch, y0 = 126, y1 = 146.5f;
        for (int i = 0; i < nd; ++i) {
            const auto& r = f.doors[i];
            const float o = r.open, a = smooth(0, 0.15f, o), on = r.req * (1 - a), m = x0 + i * pitch + pitch / 2, sp = 0.6f + 3.6f * o;
            const Col rq = pal::orange;              // stroller/wheelchair: only the number turns blue
            if (on > 0.02f) g.glow(m, (y0 + y1) / 2, 15, 17, op(rq, 0.55f * on));
            const Col c = mix(mix(op(soft_, 0.62f), rq, on), pal::green, a);
            g.emit = std::max(0.85f * on, 0.55f * a);
            for (float k : {-1.f, 1.f}) {
                const float xa = k < 0 ? m - sp - W : m + sp;
                g.rr(xa, y0, xa + W, y1, 1.1f, op(c, 0.16f + 0.42f * on));
                g.rrLine(xa, y0, xa + W, y1, 1.1f, c, 1);
            }
            g.emit = 0;
            g.text(num(i + 1), {8.8f, 500, true}, m, 152.6f, mix(mix(soft_, r.kind == 2 ? pal::blue : rq, on), pal::green, a), CENTER);
        }
        g.pop();
    }
    // 2: passengers and delay
    if (group(g, s, 2, 1)) {
        const float x = 1346;
        if (d.pax >= 0) unit(g, x, R1, d.cap > 0 ? sfmt("%d/%d", d.pax, d.cap) : num(d.pax), say("pax"), d.cap > 0 && d.pax > d.cap ? pal::amber : pal::white);
        if (d.duty && !std::isnan(d.delay)) {
            const float q = (float)d.delay;
            const int v = (int)std::floor(std::fabs(q) + 0.5f);
            Col c = q < 0 ? mix(pal::white, pal::blue, smooth(20, 90, -q)) : mix(pal::white, pal::amber, smooth(15, 90, q));
            unit(g, x, R2, sfmt("%s%d:%02d", v == 0 ? "" : q < 0 ? "\u2212" : "+", v / 60, v % 60), v < 30 ? say("on time") : q < 0 ? say("early") : say("late"), mix(c, pal::red, smooth(180, 300, q)));
        }
        g.pop();
    }
    // 3: clock and STOP
    if (group(g, s, 3, 1)) {
        if (!d.clock.empty()) g.text(d.clock.substr(0, 5), kVal, 1428, R1, pal::white);
        if (!std::isnan(f.outT)) {                   // outside temp next to the clock, ice blue at 3 C and below
            const float ice = 1 - smooth(2.6f, 4.2f, f.outT);
            g.emit = 0.35f * ice;
            unit(g, 1473, R1, num(f.outT) + "\u00b0", say("outside"), mix(pal::white, pal::blue, ice));
            g.emit = 0;
        }
        if (!d.sys.empty()) unit(g, 1428, R2, d.sys, "PC", op(soft_, 0.95f), {12, 400, true});
        const float on = f.lamp[L_STOP], sx = 1496, sy = 142;
        if (on > 0.02f) g.glow(sx, sy, 34, 18, op(pal::red, 0.62f * on));   // glass lit from behind
        g.emit = on;
        g.text("STOP", {15.5f, 700, true}, sx, sy, mix(idle_, mix(pal::red, rgb(0xFFFFFF), 0.72f), on), CENTER);
        g.emit = 0;
        g.pop();
    }
}

// draw everything
void Kubbe::draw(Gfx& g, const CockpitFrame& f, const Scene& s) {
    base_ = f.fade;
    g.tone = lerp(0.74f, 1, sat((f.bright - 0.62f) / 0.38f));   // night: darker, not transparent
    soft_ = mix(rgb(0xC2BFBA), rgb(0xE6E4E0), f.glass);
    idle_ = rgb(0xE6E4E0, lerp(0.40f, 0.50f, f.glass));
    contour(g, f, s);
    g.alpha = base_; g.emit = 0;
    drawAdasGlow(g, f, s, {line_.Get(), CX, L, lerp(L, DY, s.notch), XB, XT});
    nav(g, f, s);
    left(g, f, s);
    right(g, f, s);
    g.emit = 0;
    g.alpha = base_;
    drawIbisView(g, f, s, [](float) { return L; });
    g.emit = 0;
    g.alpha = base_;
    drawRadioBand(g, f, s, lerp(L, DY, s.notch));
}
}  // namespace

std::unique_ptr<ICockpitStyle> makeKubbe() { return std::make_unique<Kubbe>(); }
// style by name
std::unique_ptr<ICockpitStyle> makeStyle(const std::string& name) {
    return name == kStyles[1] ? makeYarimAy() : makeKubbe();   // new styles go here
}
