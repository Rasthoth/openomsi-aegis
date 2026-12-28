#include "navigator.h"
#include <algorithm>
#include <cmath>

namespace omsi {
constexpr double PI = 3.14159265358979323846;
static double turn(double a) { return std::fabs(std::remainder(a, 2 * PI)); }

// find our place on the route
double Navigator::locate(double x, double y, double h, int passed) const {
    const Route& r = *s_.w.route;
    double hint = mode_ == Base || (mode_ == Lost && s_.s > 0) ? s_.s : 0;
    if (passed >= 0 && !r.stops.empty()) hint = passed == 0 ? 0 : r.stops[std::min<size_t>(passed, r.stops.size()) - 1].s;
    // closest places in 80 m pieces, the one nearest to the hint wins
    double best = NAN, cost = 1e18;
    for (double a = 0; a < r.length(); a += 80) {
        double d; const double s = r.nearest(x, y, a, a + 80, d, h);
        if (s != s || d > 11) continue;
        const double c = d * 6 + std::fabs(s - hint) * (s < hint - 40 ? 0.5 : 0.25);
        if (c < cost) { cost = c; best = s; }
    }
    return best;
}

// bus to route: soft approach from the side, half ellipse to the other lane if we face the wrong way
void Navigator::connect(double x, double y, double h, bool back) {
    const Route& r = *s_.route;
    s_.lead.clear();
    const Pt a = r.pos(s_.s);
    if (back) {
        const double f = std::max(6.0, std::hypot(a.x - x, a.y - y) * 0.8), cx = (x + a.x) / 2, cy = (y + a.y) / 2;
        for (int i = 0; i <= 14; ++i) { const double t = PI * i / 14, u = std::cos(t), v = std::sin(t) * f; s_.lead.push_back({cx + (x - cx) * u + std::sin(h) * v, cy + (y - cy) * u + std::cos(h) * v}); }
        s_.leadTo = s_.s;
        return;
    }
    const double dx = x - a.x, dy = y - a.y, L = std::min(std::clamp(std::hypot(dx, dy) * 6, 8.0, 48.0), std::max(1.0, r.length() - s_.s));
    const int n = std::max(4, (int)(L / 1.5));
    for (int i = 0; i <= n; ++i) {
        const double t = (double)i / n, k = 1 - t * t * (3 - 2 * t);
        const size_t j = r.at(s_.s + L * t);
        if (r.p[j + 1].brk) { s_.leadTo = r.p[j + 1].s; return; }
        const Pt q = r.pos(s_.s + L * t);
        s_.lead.push_back({q.x + dx * k, q.y + dy * k});
    }
    s_.leadTo = s_.s + L;
}

// no path found: estimated curve to a good place on the route
void Navigator::guess(double x, double y, double h, int passed) {
    const Route& r = *s_.w.route;
    double d, s = passed == 0 ? 0 : r.nearest(x, y, 0, r.length(), d);   // trip not started: aim at the start of the route
    if (s != s) s = 0;
    const Pt p = r.pos(s);
    d = std::hypot(p.x - x, p.y - y);
    s_.back = (float)d;
    s_.backDir = (float)std::remainder(std::atan2(p.x - x, p.y - y) - h, 2 * PI);
    s_.s = s; s_.leadTo = s; s_.guess = true;
    s_.lead.clear();
    const double t0 = std::min(d, 60.0), hb = r.heading(std::min(s + 2, r.length()));
    const int n = std::clamp((int)(d / 6), 8, 80);
    for (int i = 0; i <= n; ++i) {
        const double t = (double)i / n, t2 = t * t, t3 = t2 * t, a = 2 * t3 - 3 * t2 + 1, b = t3 - 2 * t2 + t, c = 3 * t2 - 2 * t3, e = t3 - t2;
        s_.lead.push_back({a * x + b * t0 * std::sin(h) + c * p.x + e * t0 * std::sin(hb), a * y + b * t0 * std::cos(h) + c * p.y + e * t0 * std::cos(hb)});
    }
}

// one step
void Navigator::step(const NavWorld& w, bool ego, double x, double y, double hdg, int passed, double dt) {
    s_.w = w;
    s_.age += (float)dt; s_.fresh += (float)dt;
    auto shown = [&](double key) { if (key != shown_) { shown_ = key; s_.age = 0; } };
    const Route* base = w.route.get();
    if (base != cur_) { cur_ = base; mode_ = Lost; alt_ = nullptr; s_.s = 0; s_.fresh = 0; lost_ = 9; retry_ = seen_ = 0; wait_ = 0; ask_.x = NAN; }
    s_.kind = Turn::None; s_.toTurn = s_.toEnd = s_.back = NAN; s_.turning = s_.onRoute = s_.detour = s_.uturn = s_.guess = false;
    s_.lead.clear(); s_.route = w.route;
    if (!base || !ego) { mode_ = Lost; return; }
    const double h = hdg * PI / 180;
    double d = 0;
    if (mode_ == Base) {
        const double s = base->nearest(x, y, std::max(0.0, s_.s - 15), s_.s + 60, d, h);
        if (s == s && d < 14) { s_.s = s; s_.off = (float)d; lost_ = 0; } else lost_ += dt;
        if (lost_ > 0.9) { mode_ = Lost; retry_ = 0; }
    }
    if (mode_ == Alt && (!w.detour || w.detour->base != base)) mode_ = Lost;
    // the real route always comes first. short crossings while following a new path dont count
    if (mode_ != Base && (retry_ -= dt) <= 0) {
        retry_ = 0.25;
        const double s = locate(x, y, h, passed);
        seen_ = s == s ? seen_ + 0.25 : 0;
        if (s == s && (mode_ == Lost ? !ask_.seq || lost_ >= 9 || seen_ > 0.3 : seen_ > 1 || s_.s > w.detour->joinAt - 5)) {
            if (mode_ == Lost) s_.fresh = 0;
            mode_ = Base; s_.s = s; lost_ = 0; seen_ = 0; alt_ = nullptr;
        }
    }
    if (mode_ != Base && w.detour && w.detour->base == base && w.detour.get() != alt_) {   // new path arrived
        alt_ = w.detour.get(); mode_ = Alt; s_.s = w.detour->startS; s_.fresh = 0; lost_ = 0; seen_ = 0;
    }
    if (mode_ == Alt) {
        const Route& r = *w.detour;
        double s = r.nearest(x, y, std::max(0.0, s_.s - 15), s_.s + 60, d, h);
        if (s == s && d < 14) { s_.s = s; s_.off = (float)d; lost_ = 0; }
        else {
            s = r.nearest(x, y, std::max(0.0, s_.s - 60), s_.s + 30, d);
            if (s == s && d < 30 && turn(r.heading(s) - h) > 1.9) { s_.uturn = true; s_.s = s; lost_ = std::max(0.0, lost_ - dt); }
            else lost_ += dt;
        }
        if (lost_ > 0.9) mode_ = Lost;
    }
    if (mode_ == Lost) {
        // ask for a new path: at once, then every 15 m
        if (wait_ > 0) wait_ -= dt;
        if (wait_ <= 0 && !(std::hypot(x - ask_.x, y - ask_.y) < 15) && ask_.seq == w.detourSeq) { ask_ = {ask_.seq + 1, x, y, h, passed}; wait_ = 1.2; }
        if (ask_.seq != w.detourSeq) return;                   // still calculating
        guess(x, y, h, passed);
        shown(-1);
        return;
    }
    s_.onRoute = true;
    s_.detour = mode_ == Alt;
    if (s_.detour) s_.route = w.detour;
    const Route& r = *s_.route;
    s_.toEnd = (float)(r.length() - s_.s);
    if (s_.detour) s_.back = (float)std::max(0.0, r.joinAt - s_.s);
    connect(x, y, h, s_.uturn);
    if (s_.uturn) { s_.kind = Turn::Back; s_.angle = w.map && w.map->lht ? 180.f : -180.f; s_.toTurn = 0; s_.turning = true; shown(-3); return; }
    for (auto& t : r.turns) {
        if (t.end <= s_.s) continue;
        s_.kind = t.kind; s_.angle = t.angle; s_.toTurn = (float)std::max(0.0, t.s - s_.s); s_.turning = t.s <= s_.s;
        shown(t.s);
        return;
    }
    shown(1e9);
}
}
