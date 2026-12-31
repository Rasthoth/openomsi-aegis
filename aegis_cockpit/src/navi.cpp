// AEGIS Navi, the part both designs share: clocks, camera, the way ahead, lamps and texts
#include "navi.h"
#include "format.h"
#include "nav_map_view.h"
#include <algorithm>

namespace {
constexpr float PI = 3.14159265f, FR = 6;             // FR: the front of the bus is that far before its middle
float soft(float t) { t = 1 - sat(t); return 1 - t * t * t; }
float wrap(float a) { return std::remainder(a, 2 * PI); }
}

std::string naviMeters(float d) { return d >= 995 ? dec(d / 1000) + " km" : num(d > 30 ? std::lround(d / 10) * 10 : std::max(0.f, d)) + " m"; }

// ---- place on the screen
NaviBox Navi::box() const {
    const float U = U_, V = V_;
    if (whole) return {0, 0, U, V};
    const bool mid = pos_ == 1 || pos_ == 4;
    float w = style_ == CIZGI ? (mid ? 1120 : 730) : (mid ? 1240 : 1110), h = style_ == CIZGI ? 190 : mid ? 410 : 360;
    w = std::min(w, U); h = std::min(h, V);
    const float x = mid ? (U - w) / 2 : pos_ % 3 == 0 ? 0 : U - w;
    return {x, pos_ < 3 ? 0 : V - h, w, h};
}
NaviBox Navi::part() const {
    NaviBox b = box();
    if (whole || g_ < 2.8f || slide_ < 1) return b;
    const bool mid = pos_ == 1 || pos_ == 4;
    const float w = std::min(b.w, style_ == CIZGI ? (mid ? 760.f : 560.f) : mid ? 680.f : 700.f);
    if (mid) b.x += (b.w - w) / 2; else if (pos_ % 3 == 2) b.x += b.w - w;
    b.w = w;
    return b;
}

// ---- clocks and values that need a memory
void Navi::step(const CockpitFrame& f, const Telemetry::Navi& w, bool on) {
    const float dt = dt_ = last_ < 0 ? 0 : std::clamp(f.now - last_, 0.f, 0.1f);
    last_ = now_ = f.now;
    hide_ = w.hide;
    const bool show = on && f.stage != Stage::Off, move = w.style != style_ || w.pos != pos_ || std::fabs(w.size - size_) > 0.001f;
    if (slide_ <= 0 && move) { look(w.style, w.pos, (float)w.size); for (auto& n : flagN_) n.clear(); }
    if (slide_ <= 0 && show && !was_) {                // comes in: with the ceremony when the engine is still off
        const bool start = f.stage == Stage::Ibis;
        e_ = c_ = start ? 0 : 99; g_ = run_ = start ? -1 : 99;
        if (start) slide_ = 1;
    }
    was_ = show && slide_ > 0;
    slide_ = std::clamp(slide_ + (show && !move ? dt / 0.55f : -dt / 0.32f), 0.f, 1.f);
    if (slide_ > 0) was_ = show;
    e_ += dt; c_ += dt;
    if (g_ >= 0) g_ += dt;
    if (run_ >= 0) run_ += dt;
    const bool fields = f.stage == Stage::Ibis || f.brief;
    if (g_ < 0 && !fields && c_ > 1.6f) { g_ = 0; if (run_ < 0) run_ = 0; }
    else if (g_ > 0.7f && fields) { g_ = -1; c_ = 0.6f; }

    // colours: all steps from day to night are made once, a new choice comes down the road
    if (w.day != day_ || w.night != night_) {
        for (int i = 0; i <= kSteps; ++i) { old_[i] = cur_[i]; cur_[i] = naviPal(w.day, w.night, (float)i / kSteps); }
        mixT_ = day_ < 0 ? 1.f : 0.f;
        day_ = w.day; night_ = w.night;
    }
    mixT_ = std::min(1.f, mixT_ + dt / 1.8f);
    float u = std::isnan(w.sun) ? 0 : 1 - smooth(-4, 6, (float)w.sun);
    if (std::isnan(w.sun) && f.slow.clock.size() >= 2) { const int h = std::atoi(f.slow.clock.c_str()); u = h < 6 || h >= 20 ? 1.f : 0.f; }
    palT_ = palT_ < 0 ? u : palT_ + std::clamp(u - palT_, -dt / 2.2f, dt / 2.2f);

    way(f);
    // the next stop, the limit, the light
    const auto& st = f.slow;
    std::string next;
    for (auto& c : st.chain) if (c.role == "curr") next = c.name;
    if (next.empty() && !stops_.empty()) next = stops_[0].name;
    if (next != nextName_) { stopT_ = nextName_.empty() && next_ <= 0 ? 9 : 0; nextName_ = next; }
    ++next_;
    stopT_ += dt;
    const float lim = std::isnan(st.lim) || !has(LIMIT) ? 0 : (float)st.lim;
    if (lim != lim_) { limT_ = 0; lim_ = lim; }
    limT_ += dt; goT_ += dt;
    auto to = [&](float& v, float goal, float up, float down) { v += (goal - v) * (1 - std::exp(-dt * (goal > v ? up : down))); };
    const auto& gl = f.glosa;
    const float ms = f.spd / 3.6f;
    const bool lamp = gl.code && has(LIGHT);
    if (lamp) {
        const float d = gl.dist + FR;
        if (!light_ || std::fabs(d - lightD_) > 12) lightD_ = d;
        lightD_ += (d - lightD_) * (1 - std::exp(-dt * 4)) - ms * dt * 0.6f;
        if ((gl.code == 1 || gl.code == 2) && (light_ == 3 || light_ == 4)) goT_ = 0;
        light_ = gl.code; lightSec_ = (float)gl.sec;
    } else if (lightA_ < 0.02f) light_ = 0;
    else lightD_ -= ms * dt;
    to(lightA_, lamp ? 1.f : 0.f, 7, 5);
    to(ask_, f.lamp[L_STOP], 7, 5);
    to(held_, st.atStop && f.spd < 6 ? 1.f : 0.f, 6, 6);
    // the flag of the next stop only comes up when we get near. distance not known: show it
    const float far_ = !stops_.empty() ? stops_[0].d - FR : std::isnan(f.dist) ? 0.f : f.dist, flag = far_ < (flagA_ > 0.5f ? 330.f : 300.f) || st.atStop ? 1.f : 0.f;
    if (flagA_ < 0) flagA_ = flag; else to(flagA_, flag, 3.5f, 3.5f);

    // camera: low and long at speed, high at junctions and stops, leans in the bend
    const float turnD = f.nav.onRoute && !std::isnan(f.nav.toTurn) && f.nav.kind != omsi::Turn::None ? f.nav.toTurn : 999.f, stopD = std::isnan(f.dist) ? 999.f : f.dist;
    const float warn = std::max(f.lit.fcw, f.lit.brake), near_ = std::max({1 - smooth(30, 85, turnD), 1 - smooth(18, 60, stopD), closed() ? 1 - smooth(12, 60, lightD_ - FR) : 0.f, warn});
    const float k = 1 - std::exp(-dt * 1.5f);
    pit_ += (lerp(0.385f, 0.60f, near_) - pit_) * k; R_ += (lerp(56, 45, near_) - R_) * k;
    const float hd = f.hdg * PI / 180, d = wrap(hd - hd_);
    hd_ = std::fabs(d) > 1.2f ? hd : wrap(hd_ + d * (1 - std::exp(-dt * 3.6f)));
    roll_ += (std::clamp(ms * f.yawRate * PI / 180 * 0.045f, -0.11f, 0.11f) - roll_) * (1 - std::exp(-dt * 3));
    busy_ = slide_ > 0 && (slide_ < 1 || e_ < 5 || (c_ < 5 && g_ < 0) || (g_ >= 0 && g_ < 3) || mixT_ < 1 || std::fabs(u - palT_) > 0.001f || stopT_ < 1 || limT_ < 1.2f || goT_ < 2.4f || (flagA_ > 0.01f && flagA_ < 0.99f)
        || warn > 0.02f || alertLevel(f) > 0.02f || f.spd > 1.5f || f.lamp[L_LEFT] + f.lamp[L_RIGHT] > 0.02f || std::fabs(d) > 0.004f);
}

// the way from the bus on: first the curve that leads to the route, then the route. close points so everything can bend
void Navi::way(const CockpitFrame& f) {
    way_.clear(); stops_.clear(); bends_.clear();
    route_ = sure_ = false; leadLen_ = 0; reach_ = 0;
    const float h0 = f.hdg * PI / 180;
    const auto& n = f.nav;
    if (f.hasEgo && n.route && n.route->p.size() > 1 && (n.onRoute || n.guess)) {
        const omsi::Route& r = *n.route;
        constexpr float FAR_ = 260;
        auto add = [&](double X, double Y, bool brk) {
            const float x = (float)(X - f.ex), y = (float)(Y - f.ey);
            if (way_.empty()) { way_.push_back({x, y, 0, h0, false}); return; }
            const NaviPt a = way_.back();
            const float L = std::hypot(x - a.x, y - a.y);
            if (L < 0.2f) return;
            const float h = std::atan2(x - a.x, y - a.y);
            const int m = std::max(1, (int)std::ceil(L / 4));
            for (int i = 1; i <= m; ++i) { const float t = (float)i / m; way_.push_back({a.x + (x - a.x) * t, a.y + (y - a.y) * t, a.d + L * t, h, brk}); }
        };
        for (auto& q : n.lead) add(q.x, q.y, false);
        if (way_.empty()) add(f.ex, f.ey, false);
        leadLen_ = way_.back().d; from_ = n.leadTo;
        if (from_ < r.length() - 0.5) {
            const auto a = r.pos(from_);
            add(a.x, a.y, false);
            leadLen_ = way_.back().d;
            for (size_t i = r.at(from_) + 1; i < r.p.size() && way_.back().d < FAR_; ++i) add(r.p[i].x, r.p[i].y, r.p[i].brk);
        }
        // the heading of a point is the mean of both sides
        for (size_t i = 1; i + 1 < way_.size(); ++i) if (!way_[i + 1].brk) way_[i].h = wrap(way_[i].h + wrap(way_[i + 1].h - way_[i].h) * 0.5f);
        route_ = way_.size() > 1; sure_ = n.onRoute;
        reach_ = way_.back().d;
        const float grow = soft(n.fresh / 1.6f);
        if (grow < 1) reach_ *= grow;
        if (n.onRoute) {
            bool first = true;
            for (auto& s : r.stops) {
                if (s.s < n.s - 4) continue;
                const float d = toD(s.s);
                if (d > FAR_) break;
                stops_.push_back({d, s.name, first});
                first = false;
            }
            for (auto& t : r.turns) if (t.end > n.s && toD(t.s) < FAR_) bends_.push_back({toD(t.s) - 10, toD(t.end)});
        }
    }
    if (way_.size() < 2) way_ = {{0, 0, 0, h0, false}, {std::sin(h0) * 260, std::cos(h0) * 260, 260, h0, false}};
}

NaviPt Navi::P(float d, float lat) const {
    NaviPt p;
    if (d <= 0) { p = way_[0]; p.x += std::sin(p.h) * d; p.y += std::cos(p.h) * d; }
    else if (d >= way_.back().d) p = way_.back();
    else {
        const auto it = std::upper_bound(way_.begin(), way_.end(), d, [](float v, const NaviPt& q) { return v < q.d; });
        const NaviPt &a = *(it - 1), &b = *it;
        const float t = (d - a.d) / std::max(b.d - a.d, 1e-3f);
        p = {a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, d, a.h + wrap(b.h - a.h) * t, b.brk};
    }
    if (lat != 0) { p.x += std::cos(p.h) * lat; p.y -= std::sin(p.h) * lat; }
    return p;
}

// ---- camera
void Navi::camera(float cx, float by, float yaw, float F, float rk) {
    const float al = pit_ + 0.13f, R = R_ * rk;
    cam_ = {cx, by, std::cos(hd_), std::sin(hd_), std::cos(yaw), std::sin(yaw), std::cos(pit_), std::sin(pit_), R * std::cos(al), R * std::sin(al), F, std::cos(roll_), std::sin(roll_), 0};
    const float d = std::max(cam_.D * cam_.ct + cam_.H * cam_.st, 2.f), u = cam_.D * cam_.st - cam_.H * cam_.ct;
    cam_.oy = F * u / d;                               // the bus stands exactly at cx, by
}
Navi::Q Navi::at(float x, float y, float z) const {
    const auto& c = cam_;
    const float rx = x * c.ch - y * c.sh, ry = x * c.sh + y * c.ch, X = rx * c.cy + ry * c.sy, Y = -rx * c.sy + ry * c.cy + c.D;
    const float d = std::max(Y * c.ct - (z - c.H) * c.st, 2.f), u = Y * c.st + (z - c.H) * c.ct, sx = c.F * X / d, sy = c.oy - c.F * u / d;
    return {c.cx + sx * c.cr - sy * c.sr, c.by + sx * c.sr + sy * c.cr, c.F / d};
}
bool Navi::front(float x, float y, float& v) const {
    const auto& c = cam_;
    const float rx = x * c.ch - y * c.sh, ry = x * c.sh + y * c.ch, Y = -rx * c.sy + ry * c.cy + c.D;
    v = Y * c.ct + c.H * c.st;
    return v > 5;
}

const NaviPal& Navi::tone(float d) const {
    const float far_ = 1 - sat(d / 170);
    const NaviPal& p = cur_[(int)std::lround(sat(palT_ * 1.6f - 0.6f * far_) * kSteps)];
    if (mixT_ >= 1) return p;
    const NaviPal& o = old_[(int)std::lround(sat(palT_ * 1.6f - 0.6f * far_) * kSteps)];
    const float t = smooth(0, 1, mixT_ * 1.6f - 0.6f * far_);
    mixed_ = {mix(o.main, p.main, t), mix(o.hi, p.hi, t), mix(o.core, p.core, t), mix(o.dim, p.dim, t), mix(o.edge, p.edge, t), mix(o.white, p.white, t), mix(o.warn, p.warn, t), mix(o.red, p.red, t), mix(o.go, p.go, t)};
    return mixed_;
}

// ---- lamps, bars, texts. the dark rim that keeps them readable on a bright road comes from the shadow of the renderer
void Navi::glow(Gfx& g, float x, float y, float r, Col c, float a) const {
    if (!g.light || a < 0.02f) return;
    g.emit = 1;
    g.glow(x, y, r, r, op(c, sat(a) * 0.62f));
    g.emit = 0;
}
void Navi::led(Gfx& g, float x, float y, float r, Col c, float a, float gl) {
    if (a < 0.02f) return;
    g.emit = std::min(1.f, 0.25f + 0.55f * gl);
    g.disc(x, y, g.light ? r * (1 + 0.5f * std::min(gl, 1.6f)) : r, op(c, sat(a)));
    g.emit = 0;
    if (gl > 0.3f && !g.light && r * 0.5f > g.px() * 0.6f) g.disc(x, y, r * 0.48f, rgb(0xFFFFFF, sat(a) * std::min(0.85f, 0.6f * gl)));
    ++lamps;
}
void Navi::bar(Gfx& g, const Q* p, int n, float w, Col c, float a, float gl) const {
    if (a < 0.02f) return;
    a = sat(a);
    g.emit = std::min(1.f, 0.2f + 0.5f * gl);
    for (int i = 0; i + 1 < n; ++i) g.line(p[i].x, p[i].y, p[i + 1].x, p[i + 1].y, op(c, a), g.light ? w * 1.25f : w);
    g.emit = 0;
    if (w > 2.2f && gl > 0.05f && !g.light) for (int i = 0; i + 1 < n; ++i) g.line(p[i].x, p[i].y, p[i + 1].x, p[i + 1].y, rgb(0xFFFFFF, a * std::min(0.9f, 0.75f * gl)), w * 0.4f);
}
void Navi::shape(Gfx& g, const Q* p, int n, Col c) const {
    D2D1_POINT_2F q[12];
    n = std::min(n, 12);
    for (int i = 0; i < n; ++i) q[i] = {p[i].x, p[i].y};
    g.poly(q, n, c);
}
// y is the line the letters stand on
float Navi::txt(Gfx& g, const std::string& s, float x, float y, float size, int weight, Col c, float a, Align al, float maxW, float emit) const {
    const Font f{size, weight, true};
    if (a < 0.01f) return g.width(s, f, maxW);
    g.emit = emit;
    const float w = g.text(s, f, x, y - size * 0.355f, op(c, sat(a)), al, maxW);
    g.emit = 0;
    return w;
}
float Navi::wid(Gfx& g, const std::string& s, float size, int weight, float maxW) const { return g.width(s, {size, weight, true}, maxW); }
void Navi::triangle(Gfx& g, float x, float y, float s, Col c, float a) const {
    static constexpr Icon warn{"M12 3.6 L21.6 20.2 H2.4 Z", nullptr}, mark{"M12 9.4 V14.2 M12 17 V17.1", nullptr};
    glow(g, x, y, s * 1.5f, c, a * 0.8f);
    g.emit = 0.6f;
    g.icon(warn, x, y, s, op(c, a), s * 0.125f);
    g.emit = 0;
    g.icon(mark, x, y, s, rgb(0xFFFFFF, a), s * 0.095f);
}

// ---- what the texts say
Navi::Say Navi::warning(const CockpitFrame& f) const {
    Say w;
    if (!f.warn) return w;
    w.big = f.warn == 4 ? say("Bus stopped") : f.warn == 3 ? say("Emergency brake") : f.warn == 2 ? say("Brake now") : warnThing(f.warnKind);
    w.small = f.warn == 4 ? say("Press the brake") : f.warn == 1 ? say("Keep your distance") : warnThing(f.warnKind);
    if (f.warn != 4 && f.ttc > 0.05f) w.small += "  \u00b7  " + dec(std::min(f.ttc, 9.9f)) + " " + say("s");
    return w;
}
std::string Navi::sides(const CockpitFrame& f) const {
    const bool l = f.lit.risk[0] > 0.3f, r = f.lit.risk[1] > 0.3f;
    if (l && r) return say("Both sides blocked");
    if (l || r) return r ? say("Right blind spot") : say("Left blind spot");
    return f.lit.lane[1] > f.lit.lane[0] ? say("Lane departure right") : say("Lane departure left");
}
Navi::Turn Navi::turn(const CockpitFrame& f) const {
    Turn t;
    const auto& n = f.nav;
    if (!n.w.route || !has(TURN)) return t;
    if (!n.onRoute) {
        if (std::isnan(n.back)) return t;
        t.on = true; t.d = n.back; t.a = 1;
        t.sub = f.slow.passed ? say("to the route") : say("to the start");
    } else {
        if (n.kind == omsi::Turn::None || std::isnan(n.toTurn)) return t;
        t.d = n.toTurn; t.now = n.turning || t.d < 9;
        t.a = (n.uturn ? 1.f : 1 - smooth(230, 270, t.d)) * smooth(0, 0.45f, n.age);
        t.on = t.a > 0.02f;
        const float ms = f.spd / 3.6f;
        t.sub = n.uturn ? say("turn back") : n.detour ? say("new route") : !t.now && ms > 1.2f ? sfmt("%d %s", std::max(1, (int)std::lround(t.d / ms)), say("s")) : "";
    }
    const std::string m = naviMeters(t.d);
    const size_t c = m.rfind(' ');
    t.dist = t.now ? say("now") : m.substr(0, c); t.unit = t.now ? "" : m.substr(c + 1);
    return t;
}
Navi::Late Navi::late(const CockpitFrame& f) const {
    Late l;
    const auto& d = f.slow;
    if (!d.duty || d.done || std::isnan(d.delay) || !has(LATE)) return l;
    const float q = (float)d.delay;
    const int v = (int)std::floor(std::fabs(q) + 0.5f);
    const NaviPal& p = tone(0);
    l.on = true;
    l.t = sfmt("%s%d:%02d", v == 0 ? "" : q < 0 ? "\u2212" : "+", v / 60, v % 60);
    l.word = v < 30 ? say("on time") : q < 0 ? say("early") : say("late");
    l.c = v < 30 ? rgb(0xFFFFFF) : mix(q < 0 ? mix(rgb(0xFFFFFF), rgb(0x8FC4FF), smooth(20, 90, -q)) : mix(rgb(0xFFFFFF), p.warn, smooth(15, 90, q)), p.red, smooth(180, 330, q));
    return l;
}
std::string Navi::stopText(const CockpitFrame& f) const {
    if (f.slow.atStop && f.spd < 6) return say("At the stop");       // the game says it from the first metre of the bay on
    if (!std::isnan(f.dist)) return naviMeters(f.dist);
    return stops_.empty() ? "" : naviMeters(std::max(0.f, stops_[0].d - FR));
}
// how far away the thing is we are warned of
float Navi::danger(const CockpitFrame& f) const {
    float best = 1e9f;
    if (f.warnKind == 1) for (auto& c : f.cars) if (c.ry > FR && std::fabs(c.rx) < 2.6f) best = std::min(best, c.ry - c.l / 2);
    if (best > 90) best = FR + (f.warn == 4 ? 4.f : std::clamp(f.ttc * std::max(f.spd / 3.6f, 1.5f), 3.f, 60.f));
    return std::max(best, FR + 2);
}

// ---- both passes
void Navi::draw(Gfx& g, const CockpitFrame& f) {
    if (!visible() || way_.empty()) return;
    g.alpha = f.fade;
    lamps = lines = 0;
    if (style_ == CIZGI) cizgi(g, f); else pist(g, f);
    g.alpha = 1; g.emit = 0;
}
