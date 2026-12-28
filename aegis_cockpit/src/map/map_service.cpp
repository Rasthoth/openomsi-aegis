#include "map_service.h"
#include "../state.h"
#include <algorithm>
#include <chrono>
#include <cmath>
#include <set>

namespace omsi {
// ---- road outline: lane edges, without the ones that lie on another lane ----
RoadTile buildRoads(const MapData& m, uint32_t ti) {
    RoadTile o;
    const Pt org = m.origin(ti);
    o.ox = org.x; o.oy = org.y;
    struct Seg { float ax, ay, bx, by, hw; int lane; };
    std::vector<Seg> segs;
    std::unordered_map<uint64_t, std::vector<uint32_t>> grid;
    constexpr float CELL = 14;
    auto cellOf = [](float v) { return (int)std::floor(v / CELL); };
    struct Own { std::vector<PtF> p; float hw; int lane; };
    std::vector<Own> own;
    int lanes = 0;
    MapData::Lane l;
    m.nearby(org.x + m.size / 2, org.y + m.size / 2, m.size * 0.72 + 20, [&](uint32_t t, const Elem& e) {
        const Asset& a = m.assets[e.asset];
        if (!a.cars) return;
        for (uint32_t k = 0; k < a.count; ++k) {
            if (m.paths[a.first + k].type != 0 || !m.lane(t, e, k, l) || l.len < 0.3) continue;
            const float hw = std::clamp(l.width / 2, 1.2f, 3.5f);
            Own w{{}, hw, ++lanes};
            for (auto& q : l.p) w.p.push_back({(float)(q.x - org.x), (float)(q.y - org.y)});
            for (size_t i = 1; i < w.p.size(); ++i) {
                const PtF p = w.p[i - 1], q = w.p[i];
                const float len = std::hypot(q.x - p.x, q.y - p.y);
                const int n = std::max(1, (int)(len / (CELL * 0.8f)));
                for (int j = 0; j < n; ++j) {                  // long parts go into several cells
                    const float u = (float)j / n, v = (float)(j + 1) / n;
                    const Seg s{p.x + (q.x - p.x) * u, p.y + (q.y - p.y) * u, p.x + (q.x - p.x) * v, p.y + (q.y - p.y) * v, hw, lanes};
                    const uint32_t id = (uint32_t)segs.size();
                    segs.push_back(s);
                    for (int cy = cellOf(std::min(s.ay, s.by) - hw); cy <= cellOf(std::max(s.ay, s.by) + hw); ++cy)
                        for (int cx = cellOf(std::min(s.ax, s.bx) - hw); cx <= cellOf(std::max(s.ax, s.bx) + hw); ++cx) grid[MapData::cell(cx, cy)].push_back(id);
                }
            }
            if (t == ti) own.push_back(std::move(w));
        }
    });
    auto covered = [&](float x, float y, int lane) {
        const auto it = grid.find(MapData::cell(cellOf(x), cellOf(y)));
        if (it == grid.end()) return false;
        for (uint32_t i : it->second) {
            const Seg& s = segs[i];
            if (s.lane == lane) continue;
            const float vx = s.bx - s.ax, vy = s.by - s.ay, q = vx * vx + vy * vy;
            const float t = q > 0 ? std::clamp(((x - s.ax) * vx + (y - s.ay) * vy) / q, 0.f, 1.f) : 0, dx = x - s.ax - t * vx, dy = y - s.ay - t * vy;
            if (dx * dx + dy * dy < s.hw * s.hw) return true;
        }
        return false;
    };
    std::vector<PtF> run;
    auto close = [&] {
        float len = 0;
        for (size_t i = 1; i < run.size(); ++i) len += std::hypot(run[i].x - run[i - 1].x, run[i].y - run[i - 1].y);
        if (run.size() > 1 && len > 3) {
            // drop points on a straight line
            const uint32_t first = (uint32_t)o.pts.size();
            o.pts.push_back(run[0]);
            for (size_t i = 1; i + 1 < run.size(); ++i) {
                const PtF a = o.pts.back(), b = run[i], c = run[i + 1];
                const float cr = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x), n = std::hypot(b.x - a.x, b.y - a.y) * std::hypot(c.x - b.x, c.y - b.y);
                if (std::fabs(cr) > 0.012f * n || std::hypot(b.x - a.x, b.y - a.y) > 60) o.pts.push_back(b);
            }
            o.pts.push_back(run.back());
            float x0 = 1e9f, y0 = 1e9f, x1 = -1e9f, y1 = -1e9f;
            for (size_t i = first; i < o.pts.size(); ++i) { x0 = std::min(x0, o.pts[i].x); x1 = std::max(x1, o.pts[i].x); y0 = std::min(y0, o.pts[i].y); y1 = std::max(y1, o.pts[i].y); }
            o.lines.push_back({(x0 + x1) / 2, (y0 + y1) / 2, std::hypot(x1 - x0, y1 - y0) / 2, first, (uint32_t)o.pts.size() - first});
        }
        run.clear();
    };
    for (auto& w : own) for (float side : {-1.f, 1.f}) {
        for (size_t i = 1; i < w.p.size(); ++i) {
            const PtF p = w.p[i - 1], q = w.p[i];
            const float len = std::hypot(q.x - p.x, q.y - p.y);
            if (len < 1e-3f) continue;
            const float nx = (q.y - p.y) / len * side, ny = -(q.x - p.x) / len * side;
            const int n = std::max(1, (int)std::ceil(len / 2.5f));
            for (int j = i == 1 ? 0 : 1; j <= n; ++j) {
                const float u = (float)j / n, x = p.x + (q.x - p.x) * u, y = p.y + (q.y - p.y) * u;
                bool in = false;                               // next lane can be up to 2 m away
                for (float g : {0.35f, 1.1f, 2.f}) in = in || covered(x + nx * (w.hw + g), y + ny * (w.hw + g), w.lane);
                if (in) { close(); continue; }
                run.push_back({x + nx * w.hw, y + ny * w.hw});
            }
        }
        close();
    }
    return o;
}

// ---- service ----
void MapService::start(const std::wstring& dataDir) {
    dir_ = dataDir;
    cache_ = dataDir.empty() ? L"" : dataDir + L"\\map_cache";
    quit_ = false;
    th_ = std::thread([this] { run(); });
}
void MapService::stop() {
    { std::lock_guard<std::mutex> lk(mx_); quit_ = true; }
    cv_.notify_all();
    if (th_.joinable()) th_.join();
}
// map told by the game
void MapService::world(const std::string& map, int date, double tile) {
    std::lock_guard<std::mutex> lk(mx_);
    if (want_.map == map && want_.date == date && want_.tile == tile) return;
    want_.map = map; want_.date = date; want_.tile = tile; dirty_ = true; cv_.notify_all();
}
// trip told by the game
void MapService::trip(const TripRequest& q) {
    std::lock_guard<std::mutex> lk(mx_);
    if (want_.trip == q) return;
    want_.trip = q; dirty_ = true; cv_.notify_all();
}
// bus position
void MapService::pos(double x, double y) {
    std::lock_guard<std::mutex> lk(mx_);
    if (std::hypot(want_.x - x, want_.y - y) < 40) return;     // NAN: first position goes through
    want_.x = x; want_.y = y; dirty_ = true; cv_.notify_all();
}
// ask for a new path
void MapService::reroute(const Reroute& q) {
    std::lock_guard<std::mutex> lk(mx_);
    if (!q.seq || q.seq == want_.re.seq) return;
    want_.re = q; dirty_ = true; cv_.notify_all();
}
NavWorld MapService::get() const { std::lock_guard<std::mutex> lk(mx_); return pub_; }
bool MapService::settle(int ms) {
    std::unique_lock<std::mutex> lk(mx_);
    return done_.wait_for(lk, std::chrono::milliseconds(ms), [this] { return !dirty_ && !busy_; });
}
void MapService::publish(const std::function<void(NavWorld&)>& f) { std::lock_guard<std::mutex> lk(mx_); f(pub_); ++pub_.rev; }

// worker thread
void MapService::run() {
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
    roots_ = Roots::find(dir_);
    if (roots_.dirs.empty()) g_log.line("map: no OMSI folder found");
    std::unique_lock<std::mutex> lk(mx_);
    while (!quit_) {
        cv_.wait(lk, [this] { return dirty_ || quit_; });
        if (quit_) break;
        const Want w = want_;
        dirty_ = false; busy_ = true;
        lk.unlock();
        bool more = false;
        try { more = step(w); } catch (const std::exception& e) { g_log.line("map ERROR: %s", e.what()); }
        lk.lock();
        busy_ = false;
        dirty_ |= more;
        if (!dirty_) done_.notify_all();
    }
}

// find the map folder
std::wstring MapService::locate(const Want& w) const {
    auto isMap = [](const std::wstring& d) { return stamp(d + L"\\global.cfg").ok(); };
    if (!w.map.empty()) {
        std::string p = lower(w.map).ends_with("global.cfg") ? w.map.substr(0, w.map.size() - 10) : w.map;
        while (!p.empty() && (p.back() == '/' || p.back() == '\\')) p.pop_back();
        if (p.size() > 1 && p[1] == ':') return isMap(join(L"", p)) ? join(L"", p) : L"";
        for (auto& r : roots_.dirs) for (const char* pre : {"", "maps/"}) if (const std::wstring d = join(r, pre + p); isMap(d)) return d;
    }
    // no map told (old recording): find the map that has this trip and tile
    if (w.trip.trip.empty() || w.x != w.x || w.trip.trip.find_first_of("\\/:*?\"<>|") != std::string::npos) return L"";
    for (auto& r : roots_.dirs) for (auto& e : list(r + L"\\maps")) {
        const std::wstring d = r + L"\\maps\\" + e.name;
        if (!e.dir || !stamp(d + L"\\TTData\\" + toWide(w.trip.trip) + L".ttp").ok()) continue;
        Text g;
        if (!g.load(d + L"\\global.cfg")) continue;
        bool wc = false, in = false; double size = 0;
        for (size_t i = 0; i < g.size(); ++i) wc |= g.is(i, "[worldcoordinates]");
        for (size_t i = 0; i < g.size() && !in; ++i) if (g.is(i, "[map]")) {
            if (!size) size = tileSize(wc, (int)g.n(i + 2));
            in = std::floor(w.x / size) == g.n(i + 1) && std::floor(w.y / size) == g.n(i + 2);
        }
        if (in) return d;
    }
    return L"";
}

// compare our chrono count with the one in game.log
void MapService::crossCheck() const {
    std::string b;
    if (!readAll(roots_.home + L"\\game.log", b)) return;
    // "... chrono: N folders active on DATE", the last line counts
    for (size_t e = b.size(); (e = b.rfind("chrono: ", e)) != std::string::npos && e; --e) {
        const std::string s = b.substr(e + 8, 120);
        const size_t k = s.find("active");
        if (s[0] < '0' || s[0] > '9' || k == std::string::npos || k > 40) continue;
        const int n = atoi(s.c_str());
        g_log.line("chrono check: game %d, cockpit %d active folders%s", n, (int)map_->chrono.size(), n == (int)map_->chrono.size() ? "" : "  <-- DIFFERENT");
        return;
    }
}

// do the next piece of work
bool MapService::step(const Want& w) {
    const std::wstring dir = locate(w);
    if (dir.empty()) {
        if (!missing_ && !w.map.empty()) g_log.line("map not found: %s", w.map.c_str());
        missing_ = true;
        if (map_ && !w.map.empty()) { map_.reset(); mapDir_.clear(); routeMap_ = nullptr; route_.reset(); graph_.reset(); tiles_.clear(); shown_.clear(); publish([](NavWorld& p) { p.map.reset(); p.route.reset(); p.roads.reset(); p.detour.reset(); p.loading = false; }); }
        return false;
    }
    missing_ = false;
    auto adopt = [&](std::shared_ptr<MapData> m) {
        if (w.tile > 1 && std::fabs(w.tile - m->size) > 1e-6) {
            if (std::fabs(w.tile - m->size) > 1e-3) g_log.line("tile size: game %.5f, computed %.5f, using the one of the game", w.tile, m->size);
            m->size = w.tile;
        }
        map_ = m; mapDir_ = dir; mapDate_ = w.date; routeMap_ = nullptr; route_.reset(); graph_.reset(); tiles_.clear(); shown_.clear();
        g_log.line("map: %s, %u tiles, %u road pieces, %u definitions (%u missing), chrono %u (-%u +%u), %s %.0f ms", toUtf8(dir.substr(dir.find_last_of(L'\\') + 1)).c_str(),
                   (unsigned)m->tiles.size(), (unsigned)m->elems.size(), (unsigned)m->assets.size(), m->missing, (unsigned)m->chrono.size(), m->deleted, m->added, m->fromCache ? "cache" : "files", m->ms);
        publish([&](NavWorld& p) { p.map = m; p.route.reset(); p.detour.reset(); p.roads.reset(); p.loading = false; });
    };
    if (!map_ || dir != mapDir_ || w.date != mapDate_) {
        publish([](NavWorld& p) { p.loading = true; });
        auto m = loadMap(dir, w.date, roots_, cache_, quit_);
        if (!m) { publish([](NavWorld& p) { p.loading = false; }); if (!quit_) g_log.line("cannot read the map"); return false; }
        checked_ = !m->fromCache;
        adopt(m);
        if (w.date > 0) crossCheck();
        if (!checked_) return true;                            // drawing first, file check in the next round
    }
    if (routeMap_ != map_.get() || !(routeFor_ == w.trip)) {
        routeFor_ = w.trip; routeMap_ = map_.get();
        std::shared_ptr<Route> r;
        if (!w.trip.trip.empty() || !w.trip.track.empty() || w.trip.stops.size() > 1) {
            r = buildRoute(*map_, w.trip);
            g_log.line("route: %s [%s] %.0f m, entries %u/%u, joined %u/%u, lane %u, bridge %u, gaps %u, stops %u, turns %u", w.trip.trip.c_str(), r->source.empty() ? "none" : r->source.c_str(), r->length(),
                       r->solved, r->entries, r->joined, r->pairs, r->shifts, r->bridged, r->breaks, (unsigned)r->stops.size(), (unsigned)r->turns.size());
            if (r->p.empty()) r.reset();
        }
        route_ = r;
        publish([&](NavWorld& p) { p.route = r; p.detour.reset(); });
    }
    if (w.re.seq != reDone_) {
        reDone_ = w.re.seq;
        std::shared_ptr<Route> r;
        if (route_) {
            const auto t = std::chrono::steady_clock::now();
            if (!graph_) graph_ = std::make_unique<RoadGraph>(map_);
            r = graph_->detour(*route_, w.re.x, w.re.y, w.re.h, w.re.passed);
            const double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t).count();
            if (r) g_log.line("reroute: back on the route in %.0f m, stops passed %d, %.0f ms", r->joinAt - r->startS, w.re.passed, ms);
            else g_log.line("reroute: no way found (stops passed %d, %.0f ms), showing the direction line", w.re.passed, ms);
        }
        publish([&](NavWorld& p) { p.detour = r; p.detourSeq = w.re.seq; });
    }
    if (w.x == w.x) {
        std::vector<uint32_t> need;
        const double R = 430, s = map_->size;
        for (int ty = (int)std::floor((w.y - R) / s); ty <= (int)std::floor((w.y + R) / s); ++ty) for (int tx = (int)std::floor((w.x - R) / s); tx <= (int)std::floor((w.x + R) / s); ++tx)
            if (const auto it = map_->grid.find(MapData::cell(tx, ty)); it != map_->grid.end()) need.push_back(it->second);
        std::sort(need.begin(), need.end());
        if (need != shown_) {
            if (tiles_.size() > 60) std::erase_if(tiles_, [&](auto& t) { return !std::binary_search(need.begin(), need.end(), t.first); });
            auto v = std::make_shared<std::vector<std::shared_ptr<const RoadTile>>>();
            for (uint32_t t : need) { if (quit_) return false; auto& p = tiles_[t]; if (!p) p = std::make_shared<RoadTile>(buildRoads(*map_, t)); v->push_back(p); }
            shown_ = need;
            publish([&](NavWorld& p) { p.roads = v; });
        }
    }
    if (!checked_) {                                           // came from the cache: did spline/object files change?
        checked_ = true;
        if (assetsChanged(*map_, roots_, quit_) && !quit_) {
            g_log.line("map files changed, reading again");
            if (auto m = loadMap(dir, w.date, roots_, cache_, quit_, false)) { adopt(m); return true; }
        }
    }
    return false;
}
}
