#include "reroute.h"
#include <algorithm>
#include <queue>
#include <unordered_set>

namespace omsi {
constexpr double PI = 3.14159265358979323846;
static double turn(double a) { return std::fabs(std::remainder(a, 2 * PI)); }
static double gap(Pt a, Pt b) { return std::hypot(a.x - b.x, a.y - b.y); }

// every lane becomes a node
RoadGraph::RoadGraph(std::shared_ptr<const MapData> m) : m_(std::move(m)) {
    first_.resize(m_->elems.size() + 1);
    MapData::Lane l;
    for (uint32_t t = 0; t < m_->tiles.size(); ++t) for (uint32_t i = m_->tiles[t].first; i < m_->tiles[t].first + m_->tiles[t].count; ++i) {
        first_[i] = (uint32_t)n_.size();
        const Elem& e = m_->elems[i];
        const Asset& a = m_->assets[e.asset];
        for (uint32_t k = 0; a.cars && k < a.count; ++k) {
            if (m_->paths[a.first + k].type != 0 || !m_->lane(t, e, k, l) || l.p.size() < 2 || l.len < 0.05) continue;
            auto dir = [](Pt p, Pt q) { return (float)std::atan2(q.x - p.x, q.y - p.y); };
            const size_t z = l.p.size();
            const Node n{t, i, (uint16_t)k, false, l.p[0], l.p[z - 1], dir(l.p[0], l.p[1]), dir(l.p[z - 2], l.p[z - 1]), (float)l.len};
            n_.push_back(n);
            if (l.dir == 2) n_.push_back({t, i, (uint16_t)k, true, n.b, n.a, (float)(n.hb + PI), (float)(n.ha + PI), n.len});
        }
    }
    // tiles split the part list without gaps, keep the first node values right anyway
    first_.back() = (uint32_t)n_.size();
    for (uint32_t i = 0; i < n_.size(); ++i) at_[key(n_[i].a.x, n_[i].a.y)].push_back(i);
}
RouteRec RoadGraph::rec(uint32_t n) const { return {n_[n].tile, m_->elems[n_[n].elem].id, n_[n].path, false}; }

// lanes that continue after this one
void RoadGraph::link(uint32_t i, std::vector<std::pair<uint32_t, float>>& o) const {
    const Node& n = n_[i];
    const size_t had = o.size();
    auto scan = [&](double r, bool own, auto&& take) {        // own: parts inside the same junction object count too
        const int c = (int)std::ceil(r / 8);
        for (int dy = -c; dy <= c; ++dy) for (int dx = -c; dx <= c; ++dx) {
            const auto it = at_.find(key(n.b.x + dx * 8, n.b.y + dy * 8));
            if (it != at_.end()) for (uint32_t q : it->second) if (own ? q != i : n_[q].elem != n.elem) take(q, gap(n.b, n_[q].a));
        }
    };
    scan(2, true, [&](uint32_t q, double d) { if (d < 1.6 && turn(n_[q].ha - n.hb) < 0.7) o.push_back({q, (float)d}); });
    if (o.size() > had) return;
    scan(7, false, [&](uint32_t q, double d) { if (d < 7 && turn(n_[q].ha - n.hb) < 0.5) o.push_back({q, (float)d + 12}); });
    if (o.size() > had) return;
    // gap at an object without [path]: lane on the other side in the same direction
    scan(48, false, [&](uint32_t q, double d) { if (d < 48 && turn(std::atan2(n_[q].a.x - n.b.x, n_[q].a.y - n.b.y) - n.hb) < 0.35 && turn(n_[q].ha - n.hb) < 0.5) o.push_back({q, (float)d * 1.5f + 15}); });
}
// all next lanes with extra cost
void RoadGraph::next(uint32_t i, std::vector<std::pair<uint32_t, float>>& o) const {
    o.clear();
    link(i, o);
    const bool dead = o.empty();
    // lane change: next part of the neighbor lane
    const Node& n = n_[i];
    for (uint32_t q = first_[n.elem]; q < n_.size() && n_[q].elem == n.elem; ++q) {
        if (q == i || turn(n_[q].hb - n.hb) > 0.3 || turn(n_[q].ha - n.ha) > 0.3 || gap(n_[q].b, n.b) > 4.6) continue;
        const size_t s = o.size();
        link(q, o);
        for (size_t k = s; k < o.size(); ++k) o[k].second += 25;
    }
    // u-turn to the opposite lane: cheap in a dead end, last choice on an open road
    if (!dead && !m_->assets[m_->elems[n.elem].asset].spline) return;
    for (int dy = -2; dy <= 2; ++dy) for (int dx = -2; dx <= 2; ++dx) {
        const auto it = at_.find(key(n.b.x + dx * 8, n.b.y + dy * 8));
        if (it != at_.end()) for (uint32_t q : it->second) if (const double d = gap(n.b, n_[q].a); d > 1.5 && d < 14 && turn(n_[q].ha - n.hb) > 2.6) o.push_back({q, (float)d + (dead ? 60 : 450)});
    }
}
// lanes the bus could be on
std::vector<RoadGraph::Start> RoadGraph::starts(double x, double y, double h) const {
    std::vector<Start> o;
    for (const double R : {9.0, 30.0}) {
        MapData::Lane l;
        m_->nearby(x, y, R, [&](uint32_t t, const Elem& e) {
            const uint32_t i = (uint32_t)(&e - m_->elems.data());
            for (uint32_t q = first_[i]; q < n_.size() && n_[q].elem == i; ++q) {
                if (!m_->lane(t, e, n_[q].path, l, 4)) continue;
                if (n_[q].rev) std::reverse(l.p.begin(), l.p.end());
                double s = 0, best = R, at = -1;
                for (size_t k = 1; k < l.p.size(); ++k) {
                    const double vx = l.p[k].x - l.p[k - 1].x, vy = l.p[k].y - l.p[k - 1].y, len = std::hypot(vx, vy);
                    if (len < 1e-9) continue;
                    const double u = std::clamp(((x - l.p[k - 1].x) * vx + (y - l.p[k - 1].y) * vy) / (len * len), 0.0, 1.0), d = std::hypot(x - l.p[k - 1].x - u * vx, y - l.p[k - 1].y - u * vy);
                    if (d < best && turn(std::atan2(vx, vy) - h) < 0.9) { best = d; at = s + u * len; }
                    s += len;
                }
                if (at >= 0) o.push_back({q, at, best});
            }
        });
        if (!o.empty()) break;
    }
    return o;
}

// shortest path back to the route
std::shared_ptr<Route> RoadGraph::detour(const Route& base, double x, double y, double h, int passed) const {
    if (base.recs.empty() || n_.empty()) return nullptr;
    // target: from the last passed stop to the next one, farther only if there is no other way
    double lo = 0, hi = base.length();
    if (passed >= 0 && !base.stops.empty()) {
        const size_t p = std::min((size_t)passed, base.stops.size() - 1);
        lo = passed ? base.stops[std::min((size_t)passed, base.stops.size()) - 1].s - 20 : 0;
        hi = (size_t)passed >= base.stops.size() ? base.length() : std::max(base.stops[p].s, lo + 30);
    } else { double d; const double s = base.nearest(x, y, 0, base.length(), d); if (s == s) { lo = std::max(0.0, s - 300); hi = std::min(base.length(), s + 1500); } }
    struct Goal { double cost; size_t k; };
    std::unordered_map<uint32_t, Goal> goal;
    for (size_t k = 0; k < base.recs.size(); ++k) {
        const double s = base.recS[k];
        if (s != s || s < lo) continue;
        const RouteRec& r = base.recs[k];
        const Elem* e = m_->find(r.tile, r.id);
        if (!e) continue;
        const uint32_t i = (uint32_t)(e - m_->elems.data());
        const double c = s <= hi ? hi - s : 4000 + (s - hi) * 0.2;
        for (uint32_t q = first_[i]; q < n_.size() && n_[q].elem == i; ++q) if (n_[q].path == r.path) { auto [it, isNew] = goal.try_emplace(q, Goal{c, k}); if (!isNew && c < it->second.cost) it->second = {c, k}; }
    }
    if (goal.empty()) return nullptr;

    struct Best { double g; uint32_t from; };
    constexpr uint32_t NONE = ~0u;
    std::unordered_map<uint32_t, Best> seen;
    using Q = std::pair<double, uint32_t>;
    std::priority_queue<Q, std::vector<Q>, std::greater<>> open;
    double total = 1e18; uint32_t end = NONE;                  // g: way up to the END of the lane
    std::vector<Start> from = starts(x, y, h);
    for (Start s : starts(x, y, h + PI)) { s.off += 80; from.push_back(s); }   // turn around right here: last choice (costs 480 m)
    for (auto& s : from) {
        const double g = n_[s.n].len - s.along + s.off * 6;
        if (const auto it = goal.find(s.n); it != goal.end()) { const double at = base.recS[it->second.k] + s.along;   // if it passed the stop, the route further ahead counts
            const double c = s.off * 6 + (at <= hi + 15 ? std::max(0.0, hi - at) : 4000 + (at - hi) * 0.2); if (c < total) { total = c; end = s.n; } }
        auto [it, isNew] = seen.try_emplace(s.n, Best{g, NONE});
        if (isNew || g < it->second.g) { it->second = {g, NONE}; open.push({g, s.n}); }
    }
    bool direct = end != NONE;                                 // bus is already on the route lane
    std::vector<std::pair<uint32_t, float>> out;
    for (size_t steps = 0; !open.empty() && steps < 400000; ++steps) {
        const auto [g, i] = open.top(); open.pop();
        if (g >= total || g > 40000) break;
        if (g > seen[i].g) continue;
        next(i, out);
        for (auto& [q, extra] : out) {
            const double at = g + extra;                       // arrival at the start of q
            const double c = at + n_[q].len;
            auto [it, isNew] = seen.try_emplace(q, Best{c, i});
            if (!isNew && c >= it->second.g) continue;
            it->second = {c, i};
            open.push({c, q});
            if (const auto t = goal.find(q); t != goal.end() && at + t->second.cost < total) { total = at + t->second.cost; end = q; direct = false; }
        }
    }
    if (end == NONE) return nullptr;
    std::vector<RouteRec> E;
    if (!direct) {
        size_t guard = 0;
        for (uint32_t i = seen[end].from; i != NONE && ++guard < 20000; i = seen[i].from) E.push_back(rec(i));
        std::reverse(E.begin(), E.end());
    }
    uint32_t s0 = end;                                         // start of the chain: lane of the bus
    for (size_t guard = 0; !direct && seen[s0].from != NONE && guard < 20000; ++guard) s0 = seen[s0].from;
    double along = 0, off = 1e9;
    for (auto& q : from) if (q.n == s0 && q.off < off) { off = q.off; along = q.along; }
    auto r = rejoin(*m_, base, std::move(E), goal[end].k);
    if (r) r->startS = std::min(along, r->length());
    return r;
}

// test: drive away from the route
std::shared_ptr<Route> RoadGraph::wander(const Route& avoid, double x, double y, double h, double len) const {
    auto s = starts(x, y, h);
    if (s.empty()) return nullptr;
    uint32_t i = std::min_element(s.begin(), s.end(), [](auto& a, auto& b) { return a.off < b.off; })->n;
    std::unordered_set<uint64_t> used;
    for (auto& r : avoid.recs) if (const Elem* e = m_->find(r.tile, r.id)) used.insert((uint64_t)(e - m_->elems.data()) << 16 | r.path);
    std::vector<RouteRec> E{rec(i)};
    std::vector<std::pair<uint32_t, float>> o;
    bool left = false;
    for (double run = 0; run < len && E.size() < 400;) {
        link(i, o = {});
        if (o.empty()) break;
        // prefer lanes off the route until we left it, then the straightest one
        std::stable_sort(o.begin(), o.end(), [&](auto& a, auto& b) {
            auto c = [&](uint32_t q) { return (used.count((uint64_t)n_[q].elem << 16 | n_[q].path) ? 10 : 0) + turn(n_[q].hb - n_[i].hb); };
            return c(a.first) < c(b.first);
        });
        i = o[0].first;
        left |= !used.count((uint64_t)n_[i].elem << 16 | n_[i].path);
        if (left) run += n_[i].len;
        E.push_back(rec(i));
    }
    return left ? rejoin(*m_, avoid, std::move(E), avoid.recs.size()) : nullptr;
}
}
