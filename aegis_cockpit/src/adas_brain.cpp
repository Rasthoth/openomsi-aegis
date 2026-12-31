#include "adas_brain.h"
#include "json.h"
#include "map/obstacles.h"
#include <algorithm>
#include <cmath>

std::atomic<AdasBrain*> g_brain{nullptr};
static constexpr double RAD = 3.14159265358979323846 / 180;

static int blinker(const std::string& s) { return s == "left" ? -1 : s == "right" ? 1 : 0; }
bool RoadSnap::read(const Json& j, RoadSnap& o) {
    if (j.s("t") != "snap") return false;
    o = {j.n("tm"), j.n("x"), j.n("y"), j.n("h") * RAD, j.n("spd"), blinker(j.s("ind")), {}};
    for (auto& c : j.a("veh")) if (c.arr.size() >= 6) o.cars.push_back({(int)c.arr[0].num, c.arr[1].num, c.arr[2].num, c.arr[3].num * RAD, c.arr[4].num, blinker(c.arr[5].str)});
    return true;
}

// lights of the lanes our way really uses: " x y kind" of every stop line, kind like PathDef.light
static std::string lightsOn(const omsi::MapData& m, const std::vector<omsi::Pt>& way) {
    std::string o;
    // distance to our way, end: past its end. a: direction of the way there
    auto off = [&](const omsi::Pt& q, bool& end, omsi::Pt& a) {
        double best = 1e9;
        for (size_t i = 0; i + 1 < way.size(); ++i) {
            const double dx = way[i + 1].x - way[i].x, dy = way[i + 1].y - way[i].y, n = dx * dx + dy * dy;
            if (n < 1e-6) continue;
            const double u = ((q.x - way[i].x) * dx + (q.y - way[i].y) * dy) / n, c = std::clamp(u, 0.0, 1.0);
            const double d = std::hypot(way[i].x + c * dx - q.x, way[i].y + c * dy - q.y);
            if (d < best) { best = d; end = i + 2 == way.size() && u > 1; const double l = std::sqrt(n); a = {dx / l, dy / l}; }
        }
        return best;
    };
    const omsi::Pt mid = way[way.size() / 2];
    omsi::MapData::Lane l;
    m.nearby(mid.x, mid.y, 60, [&](uint32_t t, const omsi::Elem& e) {
        const omsi::Asset& as = m.assets[e.asset];
        if (as.spline) return;
        for (uint32_t k = 0; k < as.count; ++k) {
            const omsi::PathDef& d = m.paths[as.first + k];
            if (!d.light || d.type != 0 || !m.lane(t, e, k, l, 2) || l.p.size() < 2) continue;
            bool end = false; omsi::Pt a;
            if (off(l.p[0], end, a) > 1.5 || end) continue;
            const double dx = l.p[1].x - l.p[0].x, dy = l.p[1].y - l.p[0].y;
            if (dx * a.x + dy * a.y < 0.77 * std::hypot(dx, dy)) continue;
            bool ours = true;                                  // a turning lane starts at the same place but leaves our way
            for (auto& q : l.p) if (off(q, end, a) > 1.5 && !end) { ours = false; break; }
            char b[64];
            if (ours) o.append(b, snprintf(b, sizeof b, " %.2f %.2f %d", l.p[0].x, l.p[0].y, d.light));
        }
    });
    return o;
}

std::string foresee(const omsi::MapData& m, const omsi::RoadGraph& g, const omsi::Route* route, const RoadSnap& s) {
    char b[80];
    std::string o(b, snprintf(b, sizeof b, "H %.2f\n", s.t));
    auto put = [&](const std::vector<omsi::Pt>& p) { for (auto& q : p) o.append(b, snprintf(b, sizeof b, " %.2f %.2f", q.x, q.y)); o += '\n'; };
    double off = 0;
    // our way: the trip if we are on it, else the lanes, up to the place where it is not clear any more
    bool done = false;
    if (route && !route->p.empty()) {
        double d = 1e9;
        const double at = route->nearest(s.x, s.y, 0, route->length(), d, s.h);
        if (at == at && d < 3) {
            std::vector<omsi::Pt> p;
            for (double q = std::max(0.0, at - 6); q <= std::min(route->length(), at + 75); q += 2) p.push_back(route->pos(q));
            if (p.size() > 3) { o += 'R'; put(p); o += 'T' + lightsOn(m, p) + '\n'; done = true; }
        }
    }
    if (!done && s.v > 0.3) {
        auto w = g.ahead(s.x, s.y, s.h, 70, s.blink, off);
        if (!w.empty()) {
            size_t n = w[0].size();
            for (auto& q : w) { size_t i = 0; while (i < n && i < q.size() && std::hypot(q[i].x - w[0][i].x, q[i].y - w[0][i].y) < 0.5) ++i; n = i; }
            w[0].resize(n);
            if (n > 3) { o += 'R'; put(w[0]); o += 'T' + lightsOn(m, w[0]) + '\n'; }
        }
    }
    for (auto& c : s.cars) {
        if (c.v < 0.3 && std::hypot(c.x - s.x, c.y - s.y) > 40) continue;
        const auto w = g.ahead(c.x, c.y, c.h, std::clamp(c.v * 5.5, 20.0, 80.0), c.blink, off);
        if (off < 1.6) for (auto& p : w) { o.append(b, snprintf(b, sizeof b, "L %d", c.id)); put(p); }
    }
    return o + "E\n";
}

void AdasBrain::start(const std::wstring& dataDir, const omsi::MapService* maps, Shared* sh) {
    dir_ = dataDir; maps_ = maps; sh_ = sh;
    th_ = std::thread([this] { try { run(); } catch (const std::exception& e) { g_log.line("adas helper ERROR: %s", e.what()); } });
    g_brain = this;
}
void AdasBrain::stop() {
    if (!th_.joinable()) return;
    g_brain = nullptr;
    { std::lock_guard<std::mutex> lk(mx_); quit_ = true; }
    cv_.notify_all();
    th_.join();
}
void AdasBrain::tell(RoadSnap s) {
    { std::lock_guard<std::mutex> lk(mx_); snap_ = std::move(s); fresh_ = true; }
    cv_.notify_all();
}

// one file for each installed version
void AdasBrain::obstacles(const omsi::MapData& m, const std::string& name) {
    omsi::ObstacleStats st;
    std::string t;
    for (const wchar_t* n : {L"aegis_adas1", L"aegis_adas2", L"aegis_road"}) {
        const bool road = !wcscmp(n, L"aegis_road");
        const std::wstring lua = dir_ + L"\\..\\" + n + L".lua", to = dir_ + L"\\..\\" + n + L".data", file = to + (road ? L"\\ghosts.txt" : L"\\obstacles.txt");
        if (!omsi::stamp(lua).ok()) continue;
        if (t.empty()) t = omsi::buildObstacles(name, m, omsi::Roots::find(dir_), quit_, st);
        if (t.empty()) return;
        const std::string list = road ? "AGH1 " + name + "\n" + st.ghosts : std::string();
        const std::string& text = road ? list : t;
        std::string old;
        if (omsi::readAll(file, old) && old == text) continue;
        CreateDirectoryW(to.c_str(), nullptr);
        if (!omsi::writeAll(file, text)) g_log.line("adas: cannot write %s", road ? "the ghosts" : "the obstacles");
    }
    if (st.haunted) g_log.line("road: %u objects have invisible parts on a road", st.haunted);
    if (!t.empty()) g_log.line("adas: %u solid things, %u parking places (%u in rows), %u without a readable shape, %.0f ms", st.solid, st.parks, st.rows, st.noShape, st.ms);
}

void AdasBrain::run() {
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
    std::shared_ptr<const omsi::MapData> map;
    std::unique_ptr<omsi::RoadGraph> graph;
    std::unique_lock<std::mutex> lk(mx_);
    while (!quit_) {
        cv_.wait_for(lk, std::chrono::milliseconds(1000), [&] { return quit_ || fresh_; });
        if (quit_) break;
        const bool work = fresh_;
        fresh_ = false;
        const RoadSnap s = work ? std::move(snap_) : RoadSnap();
        lk.unlock();
        const omsi::NavWorld nav = maps_->get();
        if (nav.map != map) {
            map = nav.map;
            graph.reset();
            std::string name;
            { std::lock_guard<std::mutex> l(sh_->mx); name = sh_->tel.world.map; }
            if (map && !name.empty()) obstacles(*map, name);
        }
        if (work && map) {
            if (!graph) graph = std::make_unique<omsi::RoadGraph>(map);
            hints_.text(dir_ + L"\\..\\aegis_adas2.data\\hints.txt", foresee(*map, *graph, nav.route.get(), s));
        }
        lk.lock();
    }
}
