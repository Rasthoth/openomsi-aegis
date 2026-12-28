#include "route.h"
#include "../state.h"
#include <algorithm>
#include <cmath>
#include <map>
#include <set>

namespace omsi {
constexpr double PI = 3.14159265358979323846, RAD = PI / 180;
static double wrap(double a) { while (a > PI) a -= 2 * PI; while (a < -PI) a += 2 * PI; return a; }
static double dist(const Pt& a, const Pt& b) { return std::hypot(a.x - b.x, a.y - b.y); }

bool TripRequest::operator==(const TripRequest& o) const {
    if (trip != o.trip || track != o.track || reverse != o.reverse || stops.size() != o.stops.size()) return false;
    for (size_t i = 0; i < stops.size(); ++i) if (stops[i].id != o.stops[i].id) return false;
    return true;
}
// index of the point at distance s
size_t Route::at(double s) const {
    if (p.size() < 2) return 0;
    const auto i = std::upper_bound(p.begin(), p.end(), s, [](double v, const RoutePt& q) { return v < q.s; });
    return std::min((size_t)std::max<ptrdiff_t>(0, i - p.begin() - 1), p.size() - 2);
}
// position at distance s
Pt Route::pos(double s) const {
    if (p.size() < 2) return p.empty() ? Pt{} : Pt{p[0].x, p[0].y};
    const size_t i = at(s);
    const double l = p[i + 1].s - p[i].s, t = l > 1e-9 ? std::clamp((s - p[i].s) / l, 0.0, 1.0) : 0;
    return {p[i].x + (p[i + 1].x - p[i].x) * t, p[i].y + (p[i + 1].y - p[i].y) * t};
}
double Route::heading(double s) const { const Pt a = pos(s - 1), b = pos(s + 1); return std::atan2(b.x - a.x, b.y - a.y); }
// closest place on the route
double Route::nearest(double x, double y, double a, double b, double& d, double hdg) const {
    double best = NAN;
    d = 1e18;
    if (p.size() < 2) return best;
    for (size_t i = at(a); i + 1 < p.size() && p[i].s <= b; ++i) {
        if (p[i + 1].brk) continue;                            // parts under 1 m take the direction from their neighbors, a side shift says nothing
        const double vx = p[i + 1].x - p[i].x, vy = p[i + 1].y - p[i].y, l2 = vx * vx + vy * vy;
        if (l2 < 1e-9) continue;
        if (hdg == hdg) {
            double hx = vx, hy = vy;
            if (l2 < 1) {
                const RoutePt u = i && !p[i].brk ? p[i - 1] : p[i], w = i + 2 < p.size() && !p[i + 2].brk ? p[i + 2] : p[i + 1];
                if (std::hypot(w.x - u.x, w.y - u.y) > 0.5) { hx = w.x - u.x; hy = w.y - u.y; }
            }
            if (std::fabs(wrap(std::atan2(hx, hy) - hdg)) > 1.2) continue;
        }
        double t = std::clamp(((x - p[i].x) * vx + (y - p[i].y) * vy) / l2, 0.0, 1.0);
        const double l = p[i + 1].s - p[i].s;
        t = std::clamp(t, (a - p[i].s) / l, std::max((a - p[i].s) / l, (b - p[i].s) / l));
        const double q = std::hypot(x - p[i].x - vx * t, y - p[i].y - vy * t);
        if (q < d) { d = q; best = p[i].s + l * t; }
    }
    return best;
}

namespace {
// chrono folders override the base files: search from the end
std::vector<std::wstring> ttDirs(const MapData& m) {
    std::vector<std::wstring> o;
    for (size_t i = m.chrono.size(); i--;) o.push_back(m.chrono[i] + L"\\TTData");
    o.push_back(m.dir + L"\\TTData");
    return o;
}
// open a timetable file
bool openTT(const MapData& m, const std::string& name, const wchar_t* ext, Text& t) {
    if (name.empty() || name.find_first_of("\\/:*?\"<>|") != std::string::npos) return false;
    for (auto& d : ttDirs(m)) if (t.load(d + L"\\" + toWide(name) + ext)) return true;
    return false;
}

using Rec = RouteRec;
using Mark = RouteMark;

struct Piece { MapData::Lane l; Rec e; };

double lenOf(const std::vector<Pt>& p) { double s = 0; for (size_t i = 1; i < p.size(); ++i) s += dist(p[i - 1], p[i]); return s; }
// cut d meters from the start
void dropFront(std::vector<Pt>& p, double d) {
    size_t i = 0;
    while (i + 2 < p.size() && d > dist(p[i], p[i + 1])) { d -= dist(p[i], p[i + 1]); ++i; }
    const double l = dist(p[i], p[i + 1]), t = l > 1e-9 ? std::clamp(d / l, 0.0, 0.98) : 0;
    p[i] = {p[i].x + (p[i + 1].x - p[i].x) * t, p[i].y + (p[i + 1].y - p[i].y) * t};
    p.erase(p.begin(), p.begin() + i);
}

// builds the route line piece by piece
struct Builder {
    const MapData& m;
    Route& r;
    std::vector<uint8_t> flag;                                 // per point: 1..3 lane flag, +4 junction
    void put(Pt q, uint8_t f, bool brk = false) {
        if (!r.p.empty() && !brk && std::hypot(q.x - r.p.back().x, q.y - r.p.back().y) < 0.02) return;
        r.p.push_back({q.x, q.y, 0, brk}); flag.push_back(f);
    }
    Pt end() const { return {r.p.back().x, r.p.back().y}; }
    // direction at the end
    double endDir() const {
        for (size_t i = r.p.size() - 1; i > 0 && !r.p[i].brk; --i) if (std::hypot(r.p.back().x - r.p[i - 1].x, r.p.back().y - r.p[i - 1].y) > 0.3) return std::atan2(r.p.back().x - r.p[i - 1].x, r.p.back().y - r.p[i - 1].y);
        return NAN;
    }
    // soft curve between two ends
    void hermite(Pt b, double hb, uint8_t f) {
        const Pt a = end();
        const double d = dist(a, b);
        double ha = endDir();
        if (ha != ha) ha = std::atan2(b.x - a.x, b.y - a.y);
        if (hb != hb) hb = ha;
        const int n = std::clamp((int)(d / 2.5), 2, 60);
        for (int i = 1; i < n; ++i) {
            const double t = (double)i / n, t2 = t * t, t3 = t2 * t, h1 = 2 * t3 - 3 * t2 + 1, h2 = t3 - 2 * t2 + t, h3 = 3 * t2 - 2 * t3, h4 = t3 - t2;
            put({h1 * a.x + h2 * d * std::sin(ha) + h3 * b.x + h4 * d * std::sin(hb), h1 * a.y + h2 * d * std::cos(ha) + h3 * b.y + h4 * d * std::cos(hb)}, f);
        }
    }
    // u-turn to the opposite lane, half ellipse
    void uturn(Pt b) {
        const Pt a = end();
        const double h = endDir(), d = dist(a, b), f = std::max(5.0, d * 0.75);
        const Pt c{(a.x + b.x) / 2, (a.y + b.y) / 2};
        for (int i = 1; i < 12; ++i) { const double t = PI * i / 12, u = std::cos(t), v = std::sin(t) * f; put({c.x + (a.x - c.x) * u + std::sin(h) * v, c.y + (a.y - c.y) * u + std::cos(h) * v}, 4); }
    }
    // closest place to q in the last range meters
    bool overlap(Pt q, double range, double& back, double& side) const {
        side = 1e9; double s = 0;
        for (size_t i = r.p.size() - 1; i > 0 && !r.p[i].brk && s < range; --i) {
            const double vx = r.p[i - 1].x - r.p[i].x, vy = r.p[i - 1].y - r.p[i].y, l = std::hypot(vx, vy);
            if (l < 1e-9) continue;
            const double t = std::clamp(((q.x - r.p[i].x) * vx + (q.y - r.p[i].y) * vy) / (l * l), 0.0, 1.0), d = std::hypot(q.x - r.p[i].x - vx * t, q.y - r.p[i].y - vy * t);
            if (d < side) { side = d; back = s + t * l; }
            s += l;
        }
        return side < 1e8;
    }
    // where is our end next to lane p? (0 if not same direction or over 9 m away)
    double ahead(const std::vector<Pt>& p) const {
        const Pt q = end(); const double h = endDir();
        double s = 0, best = 9, at = 0;
        for (size_t i = 1; i < p.size() && h == h; ++i) {
            const double vx = p[i].x - p[i - 1].x, vy = p[i].y - p[i - 1].y, l = std::hypot(vx, vy);
            if (l < 1e-9) continue;
            const double t = std::clamp(((q.x - p[i - 1].x) * vx + (q.y - p[i - 1].y) * vy) / (l * l), 0.0, 1.0), d = std::hypot(q.x - p[i - 1].x - vx * t, q.y - p[i - 1].y - vy * t);
            if (d < best && std::fabs(wrap(std::atan2(vx, vy) - h)) < 0.5) { best = d; at = s + t * l; }
            s += l;
        }
        return at < s - 3 ? at : 0;
    }
    // cut d meters from the end
    void trimEnd(double d) {
        while (r.p.size() > 1 && !r.p.back().brk && d > 0) {
            RoutePt &a = r.p[r.p.size() - 2], &b = r.p.back();
            const double l = std::hypot(b.x - a.x, b.y - a.y);
            if (l > d) { b.x += (a.x - b.x) * d / l; b.y += (a.y - b.y) * d / l; return; }
            d -= l; r.p.pop_back(); flag.pop_back();
        }
    }
    // read the lane of a route entry
    bool read(const Rec& k, MapData::Lane& l) const {
        const Elem* e = m.find(k.tile, k.id);
        return e && m.lane(k.tile, *e, k.path, l) && l.type != 255 && l.p.size() > 1;
    }
    // the same id can exist in several tiles: if the entry has the wrong tile, find the part that touches our end
    bool relocate(Rec& k, MapData::Lane& l) const {
        const Pt q = end();
        const int cx = (int)std::floor(q.x / m.size), cy = (int)std::floor(q.y / m.size);
        for (int y = cy - 1; y <= cy + 1; ++y) for (int x = cx - 1; x <= cx + 1; ++x) {
            const auto g = m.grid.find(MapData::cell(x, y));
            if (g == m.grid.end() || g->second == k.tile) continue;
            Rec t = k;
            t.tile = g->second;
            if (read(t, l) && std::min(dist(q, l.p.front()), dist(q, l.p.back())) < 9) { k = t; return true; }
        }
        return false;
    }
    // join all entries to one line
    void run(std::vector<Rec>& E, std::vector<Mark>& marks) {
        std::vector<Pt> where(marks.size(), {NAN, NAN});
        bool hole = false, have = false;
        Rec last{};
        MapData::Lane l, n;
        std::vector<size_t> at(E.size(), (size_t)-1);
        for (size_t k = 0; k < E.size(); ++k) {
            ++r.entries;
            const bool ok = read(E[k], l), near_ = ok && (r.p.empty() || E[k].cut || std::min(dist(end(), l.p.front()), dist(end(), l.p.back())) < 160);
            if (!near_ && !r.p.empty() && !E[k].cut && relocate(E[k], l)) ++r.moved;
            else if (!ok) { hole = true; continue; }
            else if (!near_) {                                 // one entry jumps far away: it is wrong if the next ones come back to our end
                bool stray = false;
                for (size_t j = k + 1; j < E.size() && j < k + 6 && !stray; ++j) stray = read(E[j], n) && std::min(dist(end(), n.p.front()), dist(end(), n.p.back())) < 160;
                if (stray) { hole = true; continue; }
                read(E[k], l);
            }
            ++r.solved;
            const bool same = have && last.tile == E[k].tile && last.id == E[k].id && last.path == E[k].path;
            // direction: on two way lanes (and entries written backwards) the end facing the neighbor is the start
            if (!r.p.empty() && !same && !E[k].cut) {
                const double a = dist(end(), l.p.front()), b = dist(end(), l.p.back());
                if (l.dir == 2 ? b < a : a > 0.5 && b < 0.5) std::reverse(l.p.begin(), l.p.end());
            } else if (l.dir == 2 && !same) {
                const Elem* f = k + 1 < E.size() ? m.find(E[k + 1].tile, E[k + 1].id) : nullptr;
                if (f && m.lane(E[k + 1].tile, *f, E[k + 1].path, n) && std::min(dist(l.p.front(), n.p.front()), dist(l.p.front(), n.p.back())) < std::min(dist(l.p.back(), n.p.front()), dist(l.p.back(), n.p.back()))) std::reverse(l.p.begin(), l.p.end());
            }
            for (size_t i = 0; i < marks.size(); ++i) if (marks[i].entry == k) {
                double d = std::clamp(marks[i].pos, 0.0, l.len); size_t j = 1;
                while (j + 1 < l.p.size() && d > dist(l.p[j - 1], l.p[j])) { d -= dist(l.p[j - 1], l.p[j]); ++j; }
                const double q = dist(l.p[j - 1], l.p[j]), t = q > 0 ? std::min(1.0, d / q) : 0;
                where[i] = {l.p[j - 1].x + (l.p[j].x - l.p[j - 1].x) * t, l.p[j - 1].y + (l.p[j].y - l.p[j - 1].y) * t};
            }
            if (same) { at[k] = at[k - 1]; continue; }                               // the same entry is written twice at stops
            const uint8_t f = (uint8_t)(l.turn | (l.junction ? 4 : 0));
            if (!r.p.empty()) {
                const double gap = dist(end(), l.p.front()), hb = std::atan2(l.p[1].x - l.p[0].x, l.p[1].y - l.p[0].y);
                if (!hole && !E[k].cut) { ++r.pairs; r.joined += gap < 0.5; }
                double back = 0, side = 0;
                if (gap < 0.5) {}
                else if (r.base && gap < 15 && std::fabs(wrap(hb - endDir())) > 2.5) uturn(l.p.front());
                else if (overlap(l.p.front(), 260, back, side) && side < 9 && (back > 2 || gap < 9)) {
                    // lane change: new lane starts next to the old one, drive the overlap only once
                    trimEnd(back);
                    const double L = lenOf(l.p), b = std::min(22.0, L * 0.8);
                    dropFront(l.p, b);
                    hermite(l.p.front(), std::atan2(l.p[1].x - l.p[0].x, l.p[1].y - l.p[0].y), f & 3);
                    ++r.shifts;
                } else if (const double skip = ahead(l.p); skip > 0) {
                    // new lane starts behind our end and passes it: drop the part already driven
                    dropFront(l.p, skip + std::min(20.0, (lenOf(l.p) - skip) * 0.5));
                    hermite(l.p.front(), std::atan2(l.p[1].x - l.p[0].x, l.p[1].y - l.p[0].y), f & 3);
                    ++r.shifts;
                } else {
                    const double ha = endDir(), dir = std::atan2(l.p.front().x - end().x, l.p.front().y - end().y);
                    // object without [path] or missing entry: bridge it with a curve
                    const bool line = ha == ha && gap < 450 && std::fabs(wrap(dir - ha)) < 0.15 && std::fabs(wrap(hb - dir)) < 0.15;   // gap goes straight on
                    if (line || (gap < 160 && (ha != ha || std::fabs(wrap(dir - ha)) < 1.9) && std::fabs(wrap(hb - dir)) < 1.9)) { hermite(l.p.front(), hb, 4); ++r.bridged; }
                    else { put(l.p.front(), f, true); ++r.breaks; }
                }
            }
            at[k] = r.p.empty() ? 0 : r.p.size() - 1;
            for (auto& q : l.p) put(q, f);
            last = E[k]; have = true; hole = false;
        }
        double s = 0;
        for (size_t i = 0; i < r.p.size(); ++i) {
            if (i) { const double d = std::hypot(r.p[i].x - r.p[i - 1].x, r.p[i].y - r.p[i - 1].y); s += r.p[i].brk ? std::min(d, 160.0) : d; }
            r.p[i].s = s;
        }
        r.recS.assign(E.size(), NAN);
        double top = 0;                                        // ends get cut at lane changes, keep the order
        for (size_t k = 0; k < E.size(); ++k) if (at[k] != (size_t)-1 && !r.p.empty()) r.recS[k] = top = std::max(top, r.p[std::min(at[k], r.p.size() - 1)].s);
        // put the stops on the route in order
        double from = 0;
        for (size_t i = 0; i < marks.size(); ++i) {
            Pt q = where[i];
            if (q.x != q.x) q = {marks[i].stop.x, marks[i].stop.y};
            if (q.x != q.x) continue;
            double d; const double a = r.nearest(q.x, q.y, from, from + 6000, d);
            if (a != a || d > 25) continue;
            const Pt c = r.pos(a);
            r.stops.push_back({a, c.x, c.y, marks[i].stop.id, marks[i].stop.name});
            from = a;
        }
    }

    // ---- turns ----
    // is there another road where the route leaves? (bend or real junction)
    bool decision(double s0, double s1) const {
        const Pt c = r.pos(s0);
        bool yes = false;
        MapData::Lane l;
        m.nearby(c.x, c.y, 24, [&](uint32_t t, const Elem& e) {
            const Asset& a = m.assets[e.asset];
            if (yes || !a.cars) return;
            for (uint32_t k = 0; k < a.count && !yes; ++k) {
                if (m.paths[a.first + k].type != 0 || !m.lane(t, e, k, l, 4)) continue;
                double at = -1, best = 4.0;                    // neighbor lane counts too
                size_t bi = 0;
                for (size_t i = 0; i + 1 < l.p.size(); ++i) {
                    double d; const double s = r.nearest(l.p[i].x, l.p[i].y, std::max(0.0, s0 - 22), s0 + 6, d);
                    if (d < best && std::fabs(wrap(std::atan2(l.p[i + 1].x - l.p[i].x, l.p[i + 1].y - l.p[i].y) - r.heading(s))) < 0.6) { best = d; at = s; bi = i; }
                }
                if (at < 0) continue;
                double run = 0;
                for (size_t i = bi + 1; i < l.p.size(); ++i) {
                    run += dist(l.p[i - 1], l.p[i]);
                    double d; r.nearest(l.p[i].x, l.p[i].y, std::max(0.0, s0 - 22), s1 + 40, d);
                    if (run > 6 && d > 7.5) { yes = true; break; }
                }
            }
        });
        return yes;
    }
    // roundabout: there must be a lane turning the same way on the other side
    bool ring(double a, double b, float ang) const {
        const double R = (b - a) / std::fabs(ang * RAD), mid = (a + b) / 2, h = r.heading(mid) + (ang > 0 ? PI / 2 : -PI / 2);
        if (R < 5 || R > 60) return false;
        const Pt q = r.pos(mid), o{q.x + 2 * R * std::sin(h), q.y + 2 * R * std::cos(h)};
        const double want = r.heading(mid) + PI;
        bool yes = false;
        MapData::Lane l;
        m.nearby(o.x, o.y, 10, [&](uint32_t t, const Elem& e) {
            const Asset& a = m.assets[e.asset];
            for (uint32_t k = 0; a.cars && k < a.count && !yes; ++k) {
                if (m.paths[a.first + k].type != 0 || !m.lane(t, e, k, l, 3)) continue;
                for (size_t i = 1; i < l.p.size() && !yes; ++i) {
                    const double vx = l.p[i].x - l.p[i - 1].x, vy = l.p[i].y - l.p[i - 1].y, u = std::clamp(((o.x - l.p[i - 1].x) * vx + (o.y - l.p[i - 1].y) * vy) / (vx * vx + vy * vy + 1e-9), 0.0, 1.0);
                    yes = std::hypot(o.x - l.p[i - 1].x - u * vx, o.y - l.p[i - 1].y - u * vy) < std::max(4.0, R * 0.35) && std::fabs(wrap(std::atan2(vx, vy) - want)) < 0.6;
                }
            }
        });
        return yes;
    }
    // find all turns
    void findTurns() {
        constexpr double DS = 2;
        const int n = (int)(r.length() / DS);
        if (n < 8) return;
        std::vector<float> dh(n + 1, 0);
        std::vector<uint8_t> fl(n + 1, 0);
        std::vector<bool> cut(n + 1, false);
        double prev = r.heading(0);
        for (int i = 1; i <= n; ++i) {
            const double s = i * DS; const size_t k = r.at(s);
            fl[i] = flag[k + 1]; cut[i] = r.p[k + 1].brk;
            const double h = r.heading(s);
            dh[i] = cut[i] || cut[i - 1] ? 0 : (float)wrap(h - prev);
            prev = h;
        }
        struct Bend { double a, b; float ang; int flag; bool junction; };
        std::vector<Bend> bs;
        for (int i = 1; i <= n;) {
            if (std::fabs(dh[i]) < 0.022f) { ++i; continue; }
            Bend b{(i - 1) * DS, i * DS, 0, 0, false};
            const bool right = dh[i] > 0;
            int cnt[4] = {}, quiet = 0, j = i;
            for (; j <= n && quiet < 4; ++j) {                 // more than 8 m straight ends the bend
                if (std::fabs(dh[j]) >= 0.022f && (dh[j] > 0) != right) break;
                b.ang += dh[j];
                if (std::fabs(dh[j]) >= 0.022f) { quiet = 0; b.b = j * DS; ++cnt[fl[j] & 3]; b.junction |= (fl[j] & 4) != 0; } else ++quiet;
            }
            b.ang = (float)(b.ang / RAD);
            b.flag = cnt[2] > cnt[3] && cnt[2] ? 2 : cnt[3] ? 3 : cnt[1] ? 1 : 0;
            bs.push_back(b);
            i = std::max(j, i + 1);
        }
        for (size_t i = 0; i < bs.size(); ++i) {
            const Bend& b = bs[i];
            // roundabout: out at the entry, in on the ring, out again at the exit
            if (i + 2 < bs.size()) {
                const Bend &c = bs[i + 1], &d = bs[i + 2];
                const float out = m.lht ? -1.f : 1.f;
                if (b.ang * out > 12 && c.ang * out < -48 && d.ang * out > 12 && std::fabs(b.ang) + std::fabs(d.ang) > 40 && c.a - b.b < 16 && d.a - c.b < 16 && d.b - b.a < 190 && ring(c.a, c.b, c.ang)) {
                    r.turns.push_back({b.a, d.b, b.ang + c.ang + d.ang, Turn::Round});
                    i += 2;
                    continue;
                }
            }
            Bend t = b;
            size_t j = i;
            while (j + 1 < bs.size() && bs[j + 1].ang * t.ang > 0 && bs[j + 1].a - t.b < 14) { ++j; t.b = bs[j].b; t.ang += bs[j].ang; t.junction |= bs[j].junction; if (bs[j].flag > 1) t.flag = bs[j].flag; }
            i = j;
            const float a = std::fabs(t.ang);
            const bool agree = t.flag == (t.ang > 0 ? 3 : 2);  // lane flag and geometry agree
            if (a < (agree ? 20 : t.flag == 1 ? 52 : 34)) continue;
            if (!(agree && t.junction && a > 34) && !decision(t.a, t.b)) continue;   // the road itself bends
            r.turns.push_back({t.a, t.b, t.ang, a > 150 ? Turn::Back : Turn::Turn});
        }
    }
};
}  // namespace

// names of all trips on the map
std::vector<std::string> listTrips(const MapData& m) {
    std::set<std::string> o;
    for (auto& d : ttDirs(m)) for (auto& e : list(d)) if (!e.dir && e.name.size() > 4 && !_wcsicmp(e.name.c_str() + e.name.size() - 4, L".ttp")) o.insert(toUtf8(e.name.substr(0, e.name.size() - 4)));
    return {o.begin(), o.end()};
}

// trip -> finished route
std::shared_ptr<Route> buildRoute(const MapData& m, const TripRequest& q) {
    auto r = std::make_shared<Route>();
    r->key = q.trip;
    std::vector<Rec> E;
    std::vector<Mark> marks;
    Text tp, t;
    std::string track = q.track;
    std::vector<int> ids;
    if (openTT(m, q.trip, L".ttp", tp))
        for (size_t i = 0; i < tp.size(); ++i) {
            if (tp.is(i, "[trip]")) { if (track.empty()) track = std::string(tp[i + 1]); }
            else if (tp.is(i, "[station]")) { marks.push_back({(size_t)std::max(0.0, tp.n(i + 2)), tp.n(i + 7), {(int)tp.n(i + 1), std::string(tp[i + 3])}}); ids.push_back((int)tp.n(i + 1)); }
            else if (tp.is(i, "[station_typ2]")) ids.push_back((int)tp.n(i + 1));
        }
    // names and ids come from the stop list of the game if there is one
    std::map<int, const TripStop*> known;
    for (auto& s : q.stops) known[s.id] = &s;
    if (openTT(m, track, L".ttr", t) || (track != q.trip && openTT(m, q.trip, L".ttr", t))) {
        for (size_t i = 0; i < t.size(); ++i) if (t.is(i, "[track_entry]")) E.push_back({(uint32_t)std::max(0.0, t.n(i + 3)), (int)t.n(i + 1), (uint32_t)std::max(0.0, t.n(i + 2))});
        r->source = "ttr";
    }
    if (E.empty()) {
        marks.clear();
        if (!q.stops.empty()) { ids.clear(); for (auto& s : q.stops) ids.push_back(s.id); }
        std::map<std::pair<int, int>, std::pair<std::vector<Rec>, std::pair<double, double>>> link;
        for (size_t i = 0; i + 1 < ids.size(); ++i) link[{ids[i], ids[i + 1]}];
        std::set<std::pair<int, int>> got;                     // chrono link overrides the base link
        for (auto& d : ttDirs(m)) {
            if (link.empty() || !t.load(d + L"\\StnLinks.cfg")) continue;
            std::set<std::pair<int, int>> here;
            decltype(link)::iterator cur = link.end();
            for (size_t i = 0; i < t.size(); ++i) {
                if (t[i].empty() || t[i][0] != '[') continue;
                if (t.is(i, "[stnlink]")) {
                    const std::pair<int, int> k{(int)t.n(i + 2), (int)t.n(i + 3)};
                    cur = got.count(k) || here.count(k) ? link.end() : link.find(k);
                    if (cur != link.end()) { here.insert(k); cur->second.second = {t.n(i + 6), t.n(i + 7)}; }
                } else if (cur != link.end() && t.is(i, "[stnlink_entry]")) cur->second.first.push_back({(uint32_t)std::max(0.0, t.n(i + 3)), (int)t.n(i + 1), (uint32_t)std::max(0.0, t.n(i + 2))});
            }
            got.insert(here.begin(), here.end());
        }
        bool cut = false;
        for (size_t i = 0; i + 1 < ids.size(); ++i) {
            auto& l = link[{ids[i], ids[i + 1]}];
            ++r->links;
            if (l.first.empty()) { ++r->linksMissing; cut = true; continue; }
            const size_t a = E.size();
            E.insert(E.end(), l.first.begin(), l.first.end());
            E[a].cut = cut && a; cut = false;
            if (i == 0) marks.push_back({a, l.second.first, {ids[i], ""}});
            marks.push_back({E.size() - 1, l.second.second, {ids[i + 1], ""}});
        }
        if (!E.empty()) r->source = "StnLinks";
    }
    if (q.reverse) { std::reverse(E.begin(), E.end()); for (auto& k : marks) k.entry = E.size() - 1 - std::min(k.entry, E.size() - 1); std::reverse(marks.begin(), marks.end()); }
    for (auto& k : marks) if (const auto it = known.find(k.stop.id); it != known.end()) { std::string n = k.stop.name; k.stop = *it->second; if (k.stop.name.empty()) k.stop.name = n; }
    if (marks.empty()) for (auto& s : q.stops) marks.push_back({(size_t)-1, 0, s});
    Builder b{m, *r, {}};
    b.run(E, marks);
    if (r->p.size() < 2) { r->p.clear(); return r; }
    b.findTurns();
    r->recs = std::move(E); r->marks = std::move(marks);
    return r;
}

// join a new path with the rest of the real route
std::shared_ptr<Route> rejoin(const MapData& m, const Route& base, std::vector<RouteRec> E, size_t k) {
    auto r = std::make_shared<Route>();
    r->key = base.key; r->source = "yeniden"; r->base = &base;
    const size_t n = E.size();
    E.insert(E.end(), base.recs.begin() + std::min(k, base.recs.size()), base.recs.end());
    if (E.empty()) return nullptr;
    E[0].cut = false;
    std::vector<RouteMark> marks;
    for (auto& q : base.marks) if (q.entry != (size_t)-1 && q.entry >= k) { marks.push_back(q); marks.back().entry = q.entry - k + n; }
    Builder b{m, *r, {}};
    b.run(E, marks);
    if (r->p.size() < 2) return nullptr;
    b.findTurns();
    if (k < base.recs.size()) {
        r->joinBase = base.recS[k];
        r->joinAt = n < r->recS.size() && r->recS[n] == r->recS[n] ? r->recS[n] : 0;
    } else r->joinAt = r->length();
    r->recs = std::move(E); r->marks = std::move(marks);
    return r;
}
}
