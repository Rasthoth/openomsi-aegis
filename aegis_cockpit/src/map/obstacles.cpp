#include "obstacles.h"
#include "../state.h"
#include <set>
#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstring>
#include <map>
#include <thread>
#include <windows.h>

namespace omsi {
namespace {
constexpr double RAD = 3.14159265358979323846 / 180;
constexpr float kLow = 0.45f, kHigh = 2.95f;                  // the part of a shape that a bus body can touch
struct Seg { float ax, ay, bx, by; };
struct Kind { bool found = false, solid = false, park = false, abs = false, box = false, noShape = false; float r = 0, lo = 0, hi = 0; std::vector<Seg> s; std::vector<std::array<float, 3>> ghost; float cx = 0, cy = 0; };

// ---- shapes ----
// triangles of an .o3d file. false if it is not one or if its author locked it (we leave those alone)
bool readO3d(const std::wstring& path, std::vector<std::array<float, 3>>& v, std::vector<std::array<uint32_t, 3>>& t) {
    std::string b;
    if (!readAll(path, b) || b.size() < 8 || (uint8_t)b[0] != 0x84 || b[1] != 0x19) return false;
    const int ver = (uint8_t)b[2];
    size_t i = 3;
    bool wide = false, ok = true;
    auto raw = [&](void* p, size_t n) { if (i + n > b.size()) { ok = false; memset(p, 0, n); return; } memcpy(p, b.data() + i, n); i += n; };
    auto num = [&](bool four) { uint32_t n = 0; uint16_t s = 0; if (four) raw(&n, 4); else { raw(&s, 2); n = s; } return n; };
    if (ver > 3) { wide = b[3] & 1; ++i; if (num(true) != 0xffffffffu) return false; }
    while (ok && i < b.size()) {
        const uint8_t tag = (uint8_t)b[i++];
        if (tag == 0x17) {
            const uint32_t n = num(ver >= 3);
            if ((size_t)n * 32 > b.size() - i) return false;
            for (uint32_t k = 0; k < n; ++k) { float p[8]; raw(p, 32); v.push_back({p[0], p[2], p[1]}); }   // y is up in the file
        } else if (tag == 0x49) {
            const uint32_t n = num(ver >= 3);
            if ((size_t)n * 8 > b.size() - i) return false;
            for (uint32_t k = 0; k < n; ++k) { const uint32_t p = num(wide), q = num(wide), r = num(wide); num(false); t.push_back({p, q, r}); }
        } else break;                                          // shape is complete, the rest is materials
    }
    for (auto& q : t) for (uint32_t k : q) if (k >= v.size()) return false;
    return ok && !t.empty();
}

// cut the mesh at a few heights and join the pieces that lie on one line
void slice(const std::vector<std::array<float, 3>>& v, const std::vector<std::array<uint32_t, 3>>& t, Kind& o) {
    std::map<std::pair<int, int>, std::vector<std::pair<float, float>>> line;   // direction + distance -> parts on that line
    float x0 = 1e9f, y0 = 1e9f, x1 = -1e9f, y1 = -1e9f, z0 = 1e9f, z1 = -1e9f;
    // a gentle slope that is big enough to drive on is a ramp and no wall. its sides stay
    std::vector<bool> flat(t.size());
    float room = 0;
    for (size_t i = 0; i < t.size(); ++i) {
        const auto &a = v[t[i][0]], &b = v[t[i][1]], &c = v[t[i][2]];
        const float ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2], wx = c[0] - a[0], wy = c[1] - a[1], wz = c[2] - a[2];
        const float nx = uy * wz - uz * wy, ny = uz * wx - ux * wz, nz = std::fabs(ux * wy - uy * wx), all = std::sqrt(nx * nx + ny * ny + nz * nz);
        if (all > 0 && nz > 0.95f * all) { flat[i] = true; room += nz / 2; }
    }
    const bool ramp = room > 30;                               // m2
    for (size_t i = 0; i < t.size(); ++i) for (const float z : {0.46f, 0.75f, 1.15f, 1.65f, 2.25f, 2.9f}) {
        if (ramp && flat[i]) break;
        const auto& q = t[i];
        float p[2][2]; int n = 0;
        for (int k = 0; k < 3 && n < 2; ++k) {
            const auto &a = v[q[k]], &b = v[q[(k + 1) % 3]];
            if ((a[2] < z) == (b[2] < z)) continue;
            const float u = (z - a[2]) / (b[2] - a[2]);
            p[n][0] = a[0] + (b[0] - a[0]) * u; p[n++][1] = a[1] + (b[1] - a[1]) * u;
        }
        if (n < 2) continue;
        for (auto& c : p) { x0 = std::min(x0, c[0]); x1 = std::max(x1, c[0]); y0 = std::min(y0, c[1]); y1 = std::max(y1, c[1]); }
        z0 = std::min(z0, z); z1 = std::max(z1, z);
        const float dx = p[1][0] - p[0][0], dy = p[1][1] - p[0][1];
        if (std::hypot(dx, dy) < 0.02f) continue;
        double a = std::atan2(dy, dx) / RAD;
        a = a < 0 ? a + 180 : a;
        const int ka = (int)std::lround(a / 2) % 90;
        const double c = std::cos(ka * 2 * RAD), s = std::sin(ka * 2 * RAD);
        const int kd = (int)std::lround((-s * (p[0][0] + p[1][0]) + c * (p[0][1] + p[1][1])) / 2 / 0.08);
        const float u = (float)(c * p[0][0] + s * p[0][1]), w = (float)(c * p[1][0] + s * p[1][1]);
        line[{ka, kd}].push_back({std::min(u, w), std::max(u, w)});
    }
    if (z0 > z1) return;                                       // nothing at bus height
    o.lo = z0; o.hi = z1;
    if (x1 - x0 < 1.2f && y1 - y0 < 1.2f) {                    // small thing: a box is enough
        x0 -= 0.02f; y0 -= 0.02f; x1 += 0.02f; y1 += 0.02f;
        o.s = {{x0, y0, x1, y0}, {x1, y0, x1, y1}, {x1, y1, x0, y1}, {x0, y1, x0, y0}};
        return;
    }
    for (auto& [k, part] : line) {
        std::sort(part.begin(), part.end());
        const double c = std::cos(k.first * 2 * RAD), s = std::sin(k.first * 2 * RAD), d = k.second * 0.08;
        auto put = [&](float a, float b) { if (b - a > 0.06f) o.s.push_back({(float)(c * a - s * d), (float)(s * a + c * d), (float)(c * b - s * d), (float)(s * b + c * d)}); };
        float a = part[0].first, b = part[0].second;
        for (auto& q : part) { if (q.first > b + 0.15f) { put(a, b); a = q.first; b = q.second; } b = std::max(b, q.second); }
        put(a, b);
    }
    if (o.s.size() > 160) {                                    // very detailed shape: keep the long lines
        std::nth_element(o.s.begin(), o.s.begin() + 160, o.s.end(), [](const Seg& a, const Seg& b) { return std::hypot(a.bx - a.ax, a.by - a.ay) > std::hypot(b.bx - b.ax, b.by - b.ay); });
        o.s.resize(160);
    }
}

// parts without any size that the author forgot far from the rest. nobody sees them, but the game lets a bus crash into them
void findGhosts(const std::vector<std::array<float, 3>>& v, const std::vector<std::array<uint32_t, 3>>& t, Kind& o) {
    auto dist2 = [](const std::array<float, 3>& a, const std::array<float, 3>& b) { const float x = a[0] - b[0], y = a[1] - b[1], z = a[2] - b[2]; return x * x + y * y + z * z; };
    std::vector<std::array<float, 3>> tiny;
    std::vector<bool> real(v.size());
    float x0 = 1e9f, y0 = 1e9f, x1 = -1e9f, y1 = -1e9f;
    for (auto& q : t) {
        if (std::max({dist2(v[q[0]], v[q[1]]), dist2(v[q[1]], v[q[2]]), dist2(v[q[0]], v[q[2]])}) < 0.0009f) {
            if (tiny.size() < 200 && std::none_of(tiny.begin(), tiny.end(), [&](auto& p) { return dist2(p, v[q[0]]) < 0.01f; })) tiny.push_back(v[q[0]]);
        } else for (uint32_t k : q) {
            real[k] = true;
            x0 = std::min(x0, v[k][0]); x1 = std::max(x1, v[k][0]); y0 = std::min(y0, v[k][1]); y1 = std::max(y1, v[k][1]);
        }
    }
    for (auto& p : tiny) {
        if (p[2] < 0.25f || p[2] > 3.5f) continue;             // under or over a bus
        bool alone = true;
        for (size_t i = 0; i < v.size() && alone; ++i) alone = !real[i] || dist2(p, v[i]) > 1;
        if (alone) o.ghost.push_back(p);
    }
    o.cx = (x0 + x1) / 2; o.cy = (y0 + y1) / 2;
}

// one .sco: can the bus hit it, and where
Kind readKind(const std::string& rel, const Roots& roots) {
    Kind o;
    const std::wstring p = roots.resolve(rel);
    Text t;
    if (p.empty() || !t.load(p)) return o;
    o.found = true;
    bool fixed = false, pole = false, none = false, mesh = false, box = false, small = false;
    double b[6] = {};
    std::string col;
    for (size_t i = 0; i < t.size(); ++i) {
        if (t[i].empty() || t[i][0] != '[') continue;
        if (t.is(i, "[fixed]")) fixed = true;
        else if (t.is(i, "[crashmode_pole]")) pole = true;
        else if (t.is(i, "[nocollision]") || t.is(i, "[surface]")) none = true;
        else if (t.is(i, "[carpark_p]")) o.park = true;
        else if (t.is(i, "[mesh]")) mesh = true;
        else if (t.is(i, "[complexity]")) small = t.n(i + 1) >= 3;   // street details like bollards and stones
        else if (t.is(i, "[absheight]") || t.is(i, "[path]") || t.is(i, "[path_2]")) o.abs = true;
        else if (t.is(i, "[collision_mesh]") && col.empty()) col = std::string(t[i + 1]);
        else if (t.is(i, "[boundingbox]") && !box) { box = true; for (int k = 0; k < 6; ++k) box &= t.num(i + 1 + k, b[k]); }
    }
    auto square = [&](double x, double y, double w, double l) {
        const float x0 = (float)(x - w / 2), x1 = (float)(x + w / 2), y0 = (float)(y - l / 2), y1 = (float)(y + l / 2);
        o.s = {{x0, y0, x1, y0}, {x1, y0, x1, y1}, {x1, y1, x0, y1}, {x0, y1, x0, y0}};
    };
    if (o.park) { square(0, 0, 1.85, 4.6); o.lo = 0.3f; o.hi = 1.5f; }   // usual car, the real one is asked in the game
    else {
        o.solid = (fixed || pole) && !none && mesh;
        if (!o.solid) return o;
        bool known = false;
        if (!col.empty()) {
            std::vector<std::array<float, 3>> v; std::vector<std::array<uint32_t, 3>> f;
            const std::wstring dir = parent(p);
            std::wstring q = join(dir + L"\\model", col);
            if (!stamp(q).ok()) q = join(dir, col);
            if (readO3d(q, v, f)) { slice(v, f, o); findGhosts(v, f, o); known = true; }
        }
        if (!known && box && b[2] > 0.4 && b[5] + b[2] / 2 > 0.4 && b[0] < 400 && b[1] < 400 && b[0] > 0.05 && b[1] > 0.05) {
            square(b[3], b[4], b[0], b[1]);
            o.lo = std::max(kLow, (float)(b[5] - b[2] / 2)); o.hi = std::min(kHigh, (float)(b[5] + b[2] / 2));
            o.box = b[0] > 3 || b[1] > 3;
            known = true;
        }
        if (!known && pole) { square(0, 0, 0.24, 0.24); o.lo = kLow; o.hi = kHigh; known = true; }   // a pole stands on its origin
        if (!known && !col.empty() && small) { square(0, 0, 0.3, 0.3); o.lo = kLow; o.hi = 0.9f; known = true; }   // its author locked the shape: a stone post
        o.noShape = !known && !col.empty();
        if (o.s.empty() || o.lo >= o.hi + 0.01f) { o.s.clear(); o.solid = false; }
    }
    for (auto& s : o.s) o.r = std::max({o.r, std::hypot(s.ax, s.ay), std::hypot(s.bx, s.by)});
    return o;
}

// ---- tiles ----
struct Obj { std::string rel; long long id; double x, y, z, h, draw; uint8_t flags; int64_t key; };
// the draw of the game for a parking place. below 0: always empty
double parkDraw(int64_t pick, int64_t key) {
    if (((uint64_t)pick * 0x9E3779B97F4A7C15ull >> 33) % 4 == 0) return -1;
    uint64_t h = ((uint64_t)key ^ 0x5bd1e9957f4a7c15ull) * 0xd6e8feb86659fd93ull;
    h = (h << 29 | h >> 35) * 0x9e3779b97f4a7c15ull;
    return (double)(h >> 11) / (double)(1ull << 53);
}
int64_t rowKey(int tx, int ty, int64_t row, uint64_t index) {
    uint64_t h = 0xcbf29ce484222325ull;
    for (const uint64_t v : {(uint64_t)(int64_t)tx, (uint64_t)(int64_t)ty, (uint64_t)row, index}) { h = (h ^ v) * 0x100000001b3ull; h ^= h >> 29; }
    return (int64_t)(1ull << 53 | (h & ((1ull << 53) - 1)));
}

struct Road { int64_t id = 0, prev = 0, next = 0; double x = 0, y = 0, z = 0, h = 0, len = 0, r = 0, g0 = 0, g1 = 0, start = 0; bool ok = false; };
void place(const Road& s, double u, double side, double& x, double& y, double& z, double& h) {
    const double h0 = s.h * RAD, q = std::fabs(s.r) > 1e-4 ? h0 + u / s.r : h0;
    x = s.x + (std::fabs(s.r) > 1e-4 ? s.r * (std::cos(h0) - std::cos(q)) : u * std::sin(h0)) + side * std::cos(q);
    y = s.y + (std::fabs(s.r) > 1e-4 ? s.r * (std::sin(q) - std::sin(h0)) : u * std::cos(h0)) - side * std::sin(q);
    z = s.z + (s.g0 * u + (s.len > 0 ? (s.g1 - s.g0) * u * u / (2 * s.len) : 0)) / 100;
    h = q / RAD;
}

void readTile(const Text& t, bool diff, int tx, int ty, std::vector<Obj>& out, std::vector<int64_t>& del) {
    struct Row { size_t line; bool rep; };
    std::vector<Road> roads;
    std::vector<Row> rows;
    int64_t sel = 0;
    double v[6];
    auto nums = [&](size_t i, int n) { bool ok = true; for (int k = 0; k < n; ++k) ok &= t.num(i + k, v[k]); return ok; };
    for (size_t i = 0; i < t.size(); ++i) {
        if (t[i].empty() || t[i][0] != '[') continue;
        if (t.is(i, "[object]") && nums(i + 3, 5)) {
            const int64_t id = (int64_t)v[0];
            out.push_back({lower(t[i + 2]), id, v[1], v[2], v[3], v[4], parkDraw(id, id), 2, id}); i += 7;
        } else if (t.is(i, "[spline]") || t.is(i, "[spline_h]")) {
            Road r;
            if (nums(i + 3, 6)) {
                r.id = (int64_t)v[0]; r.prev = (int64_t)v[1]; r.next = (int64_t)v[2]; r.x = v[3]; r.z = v[4]; r.y = v[5];
                if (nums(i + 9, 5)) { r.h = v[0]; r.len = std::max(0.0, v[1]); r.r = v[2]; r.g0 = v[3]; r.g1 = v[4]; r.ok = true; }
                r.start = t.n(i + (t.is(i, "[spline]") ? 18 : 19));
            }
            roads.push_back(r);
        } else if (!diff && t.is(i, "[splineattachement]")) rows.push_back({i + 2, false});
        else if (!diff && t.is(i, "[splineattachement_repeater]")) rows.push_back({i + 4, true});
        else if (diff && t.is(i, "[selobject]")) sel = (int64_t)t.n(i + 1);
        else if (diff && t.is(i, "[delete]") && sel) del.push_back(sel);
    }
    // rows of objects along a road and the roads after it
    for (auto& w : rows) {
        const size_t i = w.line;
        double id, at, lat, up, along, turn;
        if (!t.num(i + 1, id) || !t.num(i + 2, at) || !t.num(i + 3, lat) || !t.num(i + 4, up) || !t.num(i + 5, along) || !t.num(i + 6, turn)) continue;
        if (at < 0 || at >= roads.size() || !roads[(size_t)at].ok) continue;
        const double step = std::max(0.0, t.n(i + 9)), range = std::max(0.0, t.n(i + 10)), d0 = along - roads[(size_t)at].start;
        if (!w.rep && d0 < -1) continue;                       // starts before its road, the game does not show it
        const std::string rel = lower(t[i]);
        size_t cur = (size_t)at;
        double acc = 0, s = d0;
        int j = 0;
        bool back = false;
        const int last = step > 0 ? std::min(4096, (int)((range + 0.01) / step)) : 0;
        for (int hops = 0; hops < 500 && j <= last; ++hops) {
            const Road& r = roads[cur];
            for (; j <= last && s <= r.len + 0.01; ++j, s += step) {
                if (s < -0.01) continue;
                const double u = std::clamp(s, 0.0, r.len);
                Obj o{rel, (long long)id, 0, 0, 0, 0, 0, (uint8_t)(1 | (j == 0 ? 2 : 0)), rowKey(tx, ty, (int64_t)id, j)};
                place(r, back ? r.len - u : u, back ? -lat : lat, o.x, o.y, o.z, o.h);
                o.z += up; o.h += turn + (back ? 180 : 0);
                o.draw = parkDraw((int64_t)id * 1000003 + j, o.key);
                out.push_back(std::move(o));
                if (step <= 0) { ++j; break; }
            }
            if (step <= 0 && j) break;
            acc += r.len;
            const int64_t to = back ? r.prev : r.next;
            size_t n = roads.size();
            for (size_t k = 0; to && k < roads.size(); ++k) if (roads[k].ok && roads[k].id == to && k != cur) { n = k; break; }
            if (n == roads.size()) break;
            if (roads[n].prev == r.id) back = false; else if (roads[n].next == r.id) back = true;
            cur = n;
            s = d0 + j * step - acc;
        }
    }
}

// how many parked cars the game wants and how far it loads the map, as it wrote it at its start
bool parkRule(const Roots& roots, int& cap, int& radius, std::string& order) {
    std::string b;
    if (!readAll(roots.home + L"\\game.log", b)) return false;
    auto last = [&](const char* word, int& v) {
        const size_t i = b.rfind(word);
        return i != std::string::npos && sscanf_s(b.c_str() + i + strlen(word), "%d", &v) == 1;
    };
    if (!last(" ai_max_parked: ", cap) || !last(" load radius ", radius) || radius <= 0) return false;
    // "placed tile X,Y in": the order of the first tiles decides which cars stay hidden
    std::set<std::pair<int, int>> got;
    const char* word = "tile loading: placed tile ";
    for (size_t i = 0; (i = b.find(word, i)) != std::string::npos;) {
        i += strlen(word);
        int x, y;
        if (sscanf_s(b.c_str() + i, "%d,%d", &x, &y) == 2 && got.insert({x, y}).second) order += " " + std::to_string(x) + "," + std::to_string(y);
    }
    return true;
}

template <class F> void parallel(size_t n, const volatile bool& stop, F fn) {
    std::atomic<size_t> next{0};
    auto run = [&] { SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL); for (size_t i; !stop && (i = next++) < n;) fn(i); };
    std::vector<std::thread> th;
    for (unsigned k = 1; k < std::clamp(std::thread::hardware_concurrency() / 3, 1u, 4u); ++k) th.emplace_back(run);
    run();
    for (auto& t : th) t.join();
}
}  // namespace

std::string buildObstacles(const std::string& name, const MapData& m, const Roots& roots, const volatile bool& stop, ObstacleStats& st) {
    const ULONGLONG t0 = GetTickCount64();
    Text g;
    if (!g.load(m.dir + L"\\global.cfg")) return {};
    struct File { int tx, ty; std::wstring name; };
    std::vector<File> files;
    for (size_t i = 0; i < g.size(); ++i) if (g.is(i, "[map]")) files.push_back({(int)g.n(i + 1), (int)g.n(i + 2), toWide(std::string(g[i + 3]))});
    std::vector<std::vector<Obj>> raw(files.size());
    parallel(files.size(), stop, [&](size_t i) {
        Text t; std::vector<int64_t> del;
        if (t.load(m.dir + L"\\" + files[i].name)) readTile(t, false, files[i].tx, files[i].ty, raw[i], del);
        for (auto& c : m.chrono) if (t.load(c + L"\\" + files[i].name)) {
            std::vector<Obj> add;
            del.clear();
            readTile(t, true, files[i].tx, files[i].ty, add, del);
            std::sort(del.begin(), del.end());
            std::erase_if(raw[i], [&](const Obj& o) { return std::binary_search(del.begin(), del.end(), (int64_t)o.id); });
            raw[i].insert(raw[i].end(), add.begin(), add.end());
        }
    });
    if (stop) return {};
    std::unordered_map<std::string, uint32_t> ids;
    std::vector<const std::string*> rels;
    for (auto& t : raw) for (auto& o : t) if (const auto [it, fresh] = ids.emplace(o.rel, (uint32_t)rels.size()); fresh) rels.push_back(&it->first);
    std::vector<Kind> kinds(rels.size());
    parallel(rels.size(), stop, [&](size_t i) { kinds[i] = readKind(*rels[i], roots); });
    if (stop) return {};

    // a road that runs through a big box says that it is no wall (bridge, gate, station hall)
    auto through = [&](size_t f, const Obj& o, const Kind& k) {
        const double wx = files[f].tx * m.size + o.x, wy = files[f].ty * m.size + o.y, c = std::cos(o.h * RAD), s = std::sin(o.h * RAD);
        bool hit = false;
        MapData::Lane l;
        m.nearby(wx, wy, k.r, [&](uint32_t t, const Elem& e) {
            const Asset& a = m.assets[e.asset];
            for (uint32_t q = 0; a.cars && !hit && q < a.count; ++q) if (m.paths[a.first + q].type == 0 && m.lane(t, e, q, l, 2)) for (auto& p : l.p) {
                const double dx = p.x - wx, dy = p.y - wy, x = dx * c - dy * s, y = dx * s + dy * c;
                if (x > k.s[0].ax && x < k.s[0].bx && y > k.s[1].ay && y < k.s[1].by) { hit = true; break; }
            }
        });
        return hit;
    };
    // ghosts on a road: turned by half around its middle the object keeps its place and they end up behind it. if they are on
    // a road there too it has to go
    auto lanes = [&](double x, double y) {
        double best = 1e9;
        MapData::Lane l;
        m.nearby(x, y, 10, [&](uint32_t t, const Elem& e) {
            const Asset& a = m.assets[e.asset];
            for (uint32_t q = 0; a.cars && q < a.count; ++q) if (m.paths[a.first + q].type == 0 && m.lane(t, e, q, l, 1)) for (auto& p : l.p) best = std::min(best, std::hypot(p.x - x, p.y - y));
        });
        return best;
    };
    for (size_t f = 0; f < files.size() && !stop; ++f) for (auto& o : raw[f]) {
        const Kind& k = kinds[ids[o.rel]];
        if (k.ghost.empty()) continue;
        const double c = std::cos(o.h * RAD), s = std::sin(o.h * RAD), wx = files[f].tx * m.size + o.x, wy = files[f].ty * m.size + o.y;
        double now = 1e9, then = 1e9;
        for (auto& g : k.ghost) {
            const double x = 2 * k.cx - g[0], y = 2 * k.cy - g[1];
            now = std::min(now, lanes(wx + g[0] * c + g[1] * s, wy - g[0] * s + g[1] * c));
            then = std::min(then, lanes(wx + x * c + y * s, wy - x * s + y * c));
        }
        if (now > 2.5) continue;
        char b[160];
        st.ghosts.append(b, snprintf(b, sizeof b, "%lld %lld %.2f %.2f %.2f %.2f %d\n", (long long)o.key, o.id, wx, wy, k.cx, k.cy, then > 3.5 ? 1 : 0));
        ++st.haunted;
    }
    std::vector<int> num(kinds.size(), -1);
    std::string head, index, data, parks;
    std::string order;
    if (int cap, radius; parkRule(roots, cap, radius, order)) {
        head = "P " + std::to_string(cap) + " " + std::to_string(radius) + "\n";
        if (!order.empty()) head += "S" + order + "\n";
    }
    char b[200];
    for (size_t f = 0; f < files.size() && !stop; ++f) {
        const size_t from = data.size();
        unsigned places = 0;
        std::string solid;
        parks.clear();
        for (auto& o : raw[f]) {
            const uint32_t q = ids[o.rel];
            const Kind& k = kinds[q];
            st.noShape += k.noShape;
            if (k.s.empty() || (k.park && o.draw < 0)) continue;
            const bool abs = k.abs || (o.flags & 1);
            if (!abs && (o.x < -1e-3 || o.y < -1e-3 || o.x > m.size + 1e-3 || o.y > m.size + 1e-3)) continue;   // outside of its tile: the game hides it
            if (!k.park && !abs && (o.z + k.lo > 3.1 || o.z + k.hi < 0.4)) continue;
            if (k.box && through(f, o, k)) { ++st.through; continue; }
            if (num[q] < 0) {
                num[q] = (int)st.kinds++;
                head.append(b, snprintf(b, sizeof b, "K %d %.2f %.2f %.2f", num[q], k.r, k.lo, k.hi));
                for (auto& s : k.s) head.append(b, snprintf(b, sizeof b, " %.2f %.2f %.2f %.2f", s.ax, s.ay, s.bx, s.by));
                head += '\n';
            }
            ++(k.park ? st.parks : st.solid);
            st.rows += !(o.flags & 2);
            double h = std::fmod(o.h, 360);
            std::string& to = k.park ? parks : solid;
            to.append(b, snprintf(b, sizeof b, "%d %lld %.2f %.2f %.2f %.1f %d", num[q], o.id, o.x, o.y, o.z, h < 0 ? h + 360 : h, (o.flags & 2) | (abs ? 1 : 0) | (k.park ? 4 : 0)));
            if (k.park) { ++places; to.append(b, snprintf(b, sizeof b, " %.7f %lld", o.draw, (long long)o.key)); }
            to += '\n';
        }
        data += parks + solid;                                 // the parking places first, they are asked from further away
        index.append(b, snprintf(b, sizeof b, "I %d %d %u %u %u\n", files[f].tx, files[f].ty, (unsigned)from, (unsigned)(data.size() - from), places));
        ++st.tiles;
    }
    if (stop) return {};
    st.ms = (double)(GetTickCount64() - t0);
    const std::string first(b, snprintf(b, sizeof b, "AOB2 %.6f %u %u ", m.size, st.tiles, st.kinds));
    return first + name + "\n" + head + index + "D\n" + data;
}
}
