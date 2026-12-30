#include "map_data.h"
#include "../state.h"
#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstring>
#include <thread>

namespace omsi {
constexpr double PI = 3.14159265358979323846, RAD = PI / 180;
constexpr uint32_t kVersion = 6;                               // raise when the format or the parser changes

// tile size for world coordinate maps, else 300 m
double tileSize(bool world, int ty) { return world ? 40075016.686 / 65536 / std::cosh(PI * (ty + 1.5) / 32768) : 300; }

void MapData::index() { grid.clear(); for (uint32_t i = 0; i < tiles.size(); ++i) grid.emplace(cell(tiles[i].tx, tiles[i].ty), i); }

// find an object by tile and id
const Elem* MapData::find(uint32_t t, int id) const {
    if (t >= tiles.size()) return nullptr;
    auto a = elems.begin() + tiles[t].first, b = a + tiles[t].count;
    auto i = std::lower_bound(a, b, id, [](const Elem& e, int v) { return e.id < v; });
    return i != b && i->id == id ? &*i : nullptr;
}

// build one lane in world coordinates
bool MapData::lane(uint32_t t, const Elem& e, uint32_t k, Lane& o, double step) const {
    const Asset& a = assets[e.asset];
    if (k >= a.count) return false;
    const PathDef& d = paths[a.first + k];
    const Pt org = origin(t);
    double x = org.x + e.x, y = org.y + e.y, h = e.hdg * RAD, len = e.len, r = e.rad;
    const double ch = std::cos(h), sh = std::sin(h);
    o.dir = d.dir;
    if (a.spline) {
        // mirrored spline: lanes go to the other side and run the other way
        const double off = e.mirror ? -d.x : d.x;
        if (e.mirror && o.dir < 2) o.dir ^= 1;
        x += off * ch; y -= off * sh;
        if (std::fabs(r) > 1e-4) { const double q = r - off; len *= q / r; r = q; } else r = 0;
    } else {
        x += d.x * ch + d.y * sh; y += d.y * ch - d.x * sh;
        h += d.hdg * RAD; len = d.len; r = d.rad;
    }
    len = std::fabs(len);
    const double bend = std::fabs(r) > 1e-4 ? std::fabs(len / r) : 0;
    const int n = std::clamp((int)std::ceil(std::max(bend / (6 * RAD), bend > 0.002 ? len / step : 1)), 1, 90);
    o.p.resize(n + 1);
    for (int i = 0; i <= n; ++i) {
        const double s = len * i / n;
        if (std::fabs(r) > 1e-4) { const double q = h + s / r; o.p[i] = {x + r * (std::cos(h) - std::cos(q)), y + r * (std::sin(q) - std::sin(h))}; }
        else o.p[i] = {x + s * std::sin(h), y + s * std::cos(h)};
    }
    if (o.dir == 1) std::reverse(o.p.begin(), o.p.end());
    o.len = len; o.width = d.width; o.type = d.type; o.turn = d.turn; o.junction = !a.spline;
    return true;
}

// ---- chrono ----
// folders can sit in folders. same order as the game: what is inside comes first, names sorted in capitals
static void chronoDirs(const std::wstring& dir, std::vector<std::wstring>& o, int depth = 0) {
    auto up = [](std::wstring s) { for (auto& c : s) c = towupper(c); return s; };
    auto l = list(dir);
    std::sort(l.begin(), l.end(), [&](const Entry& a, const Entry& b) { return up(a.name) < up(b.name); });
    if (depth < 8) for (auto& e : l) if (e.dir) chronoDirs(dir + L"\\" + e.name, o, depth + 1);
    for (auto& e : l) if (!e.dir && !_wcsicmp(e.name.c_str(), L"Chrono.cfg")) o.push_back(dir);
}
ChronoSet activeChrono(const std::wstring& dir, int date) {
    ChronoSet o;
    std::vector<std::wstring> all;
    chronoDirs(dir + L"\\Chrono", all);
    for (auto& d : all) {
        Text t;
        if (!t.load(d + L"\\Chrono.cfg")) continue;
        ++o.total;
        if (date <= 0) continue;
        std::vector<std::pair<int, int>> span;                 // one file can have several date ranges
        std::vector<std::string> off;
        for (size_t i = 0; i < t.size(); ++i) {
            if (t.is(i, "[startdate]")) span.push_back({(int)t.n(i + 1), 99999999});
            else if (t.is(i, "[enddate]")) { const int v = (int)t.n(i + 1, 99999999); if (span.empty() || span.back().second != 99999999) span.push_back({0, v}); else span.back().second = v; }
            else if (t.is(i, "[deactivate_lines]")) { const int n = std::clamp((int)t.n(i + 1), 0, 5000); for (int k = 0; k < n; ++k) off.emplace_back(t[i + 2 + k]); i += 1 + n; }
        }
        bool on = false;
        for (auto& s : span) on |= date >= s.first && date <= s.second;
        if (!on) continue;
        o.dirs.push_back(d);
        o.off.insert(o.off.end(), off.begin(), off.end());
    }
    return o;
}

// ---- parsing ----
namespace {
struct RawElem { int id; bool spline, mirror; std::string rel; float x, y, h, len, rad; };

// read one tile file. diff = chrono tile (only changes)
void parseTile(const Text& t, bool diff, std::vector<RawElem>& out, std::vector<int>& del) {
    int sel = 0; bool has = false;
    struct Road { int at; double start; };                     // at: index in out (-1 = unreadable), start: distance from the start of the chain
    struct Hung { int id; size_t line, road; double side, along, turn; };
    std::vector<Road> roads;
    std::vector<Hung> hung;
    for (size_t i = 0; i < t.size(); ++i) {
        if (t[i].empty() || t[i][0] != '[') continue;
        const bool sp = t.is(i, "[spline]") || t.is(i, "[spline_h]");
        double id, v[5];
        if (sp) roads.push_back({-1, t.n(i + (t.is(i, "[spline]") ? 18 : 19))});
        if (sp && t.num(i + 3, id) && t.num(i + 6, v[0]) && t.num(i + 8, v[1]) && t.num(i + 9, v[2]) && t.num(i + 10, v[3]) && t.num(i + 11, v[4])) {
            RawElem e{(int)id, true, false, lower(t[i + 2]), (float)v[0], (float)v[1], (float)std::fmod(v[2], 360), (float)v[3], (float)v[4]};
            for (size_t k = i + 12; k < i + 30 && k < t.size() && (t[k].empty() || t[k][0] != '['); ++k) if (t.is(k, "mirror")) { e.mirror = true; break; }
            roads.back().at = (int)out.size();
            out.push_back(std::move(e)); has = false; i += 11;
        } else if (t.is(i, "[object]") && t.num(i + 3, id) && t.num(i + 4, v[0]) && t.num(i + 5, v[1]) && t.num(i + 7, v[2])) {
            out.push_back({(int)id, false, false, lower(t[i + 2]), (float)v[0], (float)v[1], (float)std::fmod(v[2], 360), 0, 0}); has = false; i += 7;
        } else if (!diff && t.is(i, "[splineattachement]") && t.num(i + 3, id) && t.num(i + 4, v[0]) && v[0] >= 0 && t.num(i + 5, v[1]) && t.num(i + 7, v[2]) && t.num(i + 8, v[3])) {
            hung.push_back({(int)id, i + 2, (size_t)v[0], v[1], v[2], v[3]}); has = false; i += 8;
        } else if (diff && (t.is(i, "[selobject]") || t.is(i, "[selspline]"))) { has = t.num(i + 1, id); sel = has ? (int)id : 0; }
        else if (diff && t.is(i, "[delete]") && has) del.push_back(sel);
    }
    // object hanging on a road: the road is given as the n-th spline of the tile
    // the distance counts from the start of the chain of connected roads
    for (auto& a : hung) {
        if (a.road >= roads.size() || roads[a.road].at < 0) continue;
        const RawElem& s = out[roads[a.road].at];
        const double d = a.along - roads[a.road].start, h = s.h * RAD, r = s.rad;
        if (d < -1 || d > std::fabs(s.len) + 1) continue;      // outside of the road: place unknown
        const bool bent = std::fabs(r) > 1e-4;
        const double q = bent ? h + d / r : h;
        const double x = s.x + (bent ? r * (std::cos(h) - std::cos(q)) : d * std::sin(h)) + a.side * std::cos(q);
        const double y = s.y + (bent ? r * (std::sin(q) - std::sin(h)) : d * std::cos(h)) - a.side * std::sin(q);
        out.push_back({a.id, false, false, lower(t[a.line]), (float)x, (float)y, (float)std::fmod(q / RAD + a.turn, 360), 0, 0});
    }
}

// a bus lane goes helper -> bus light. a few junctions have the light of the cars behind the helper by mistake:
// that light belongs to lanes without a helper too, and the junction has another one that is only used behind this helper
void wrongLights(std::vector<PathDef>& p, const std::vector<std::pair<size_t, int>>& uses) {
    std::vector<std::array<int, 3>> u;                        // lane, light, helper before it (-1 none)
    for (auto& [k, l] : uses) {
        if (p[k].light != 1) continue;
        int h = -1;
        for (auto& [k2, l2] : uses) {
            const PathDef& a = p[k2];
            if (a.light != 2 || a.type != p[k].type) continue;
            const double q = a.hdg * RAD, r = a.rad, e = std::fabs(r) > 1e-4 ? q + a.len / r : q;
            const double x = a.x + (e != q ? r * (std::cos(q) - std::cos(e)) : a.len * std::sin(q)), y = a.y + (e != q ? r * (std::sin(e) - std::sin(q)) : a.len * std::cos(q));
            if (std::hypot(x - p[k].x, y - p[k].y) < 1) h = l2;
        }
        u.push_back({(int)k, l, h});
    }
    auto only = [&](int l) { for (auto& q : u) if (q[1] == l && q[2] < 0) return false; return true; };
    for (auto& q : u) {
        if (q[2] < 0 || only(q[1])) continue;
        for (auto& w : u) if (w[2] == q[2] && only(w[1])) { p[q[0]].light = 4; break; }
    }
}

struct RawAsset { std::vector<PathDef> p; bool found = false; Stamp st; };
// read the lanes of a spline or junction
void parseAsset(const std::string& rel, const Roots& roots, RawAsset& o) {
    const std::wstring p = roots.resolve(rel);
    Text t;
    if (p.empty() || !t.load(p)) return;
    o.found = true; o.st = stamp(p);
    const bool sco = rel.size() > 4 && rel.compare(rel.size() - 4, 4, ".sco") == 0;
    std::vector<uint8_t> red;                                 // per light of the junction: is it ever red
    std::vector<std::pair<size_t, int>> uses;                 // lane, light
    bool script = false, anim = false, reads = false, ground = false;
    for (size_t i = 0; i < t.size(); ++i) {
        if (sco && t.is(i, "[script]")) script = true;
        else if (sco && t.is(i, "[newanim]")) anim = true;
        else if (sco && t.is(i, "[trafficlight]")) reads = true;
        else if (sco && t.is(i, "[surface]")) ground = true;
        if (sco && t.is(i, "[traffic_light]")) red.push_back(0);
        else if (sco && t.is(i, "[phase]") && !red.empty()) { if (t.n(i + 1, 9) < 6) red.back() = 1; }
        else if (sco && t.is(i, "[use_traffic_light]") && !o.p.empty()) uses.push_back({o.p.size() - 1, (int)t.n(i + 1, -1)});
        if (!t.is(i, "[path]") && !t.is(i, "[path_2]")) continue;
        if (!t[i + 1].empty() && t[i + 1][0] == '{') continue; // format help inside the file ("{type}"), not a lane
        // keep broken entries too, routes use the lane number
        PathDef d{};
        d.type = 255;
        auto u8 = [&](size_t k, int lo, int hi, int def) { return (uint8_t)std::clamp((int)t.n(k, def), lo, hi); };
        if (sco) {
            double v[6];
            bool ok = true;
            const size_t at[6] = {i + 1, i + 2, i + 4, i + 5, i + 6, i + 10};
            for (int k = 0; k < 6; ++k) ok &= t.num(at[k], v[k]);
            if (ok) { d = {(float)v[0], (float)v[1], (float)v[2], (float)v[3], (float)v[4], (float)v[5], u8(i + 9, 0, 9, 0), u8(i + 11, 0, 2, 0), u8(i + 12, 0, 3, 0), 0}; }
        } else {
            double off, w;
            if (t.num(i + 2, off) && t.num(i + 4, w)) { d.x = (float)off; d.width = (float)w; d.type = u8(i + 1, 0, 9, 0); d.dir = u8(i + 5, 0, 2, 0); }
        }
        o.p.push_back(d);
    }
    // bus lanes often have a hidden light before the real one, it only feels the bus and is always green
    // an object that moves something with its own light program is a gate or a bollard, there is no lamp
    const bool gate = script && anim && (reads || !ground);
    for (auto& [k, l] : uses) if (l >= 0 && l < (int)red.size()) o.p[k].light = gate ? 3 : red[l] ? 1 : 2;
    if (!gate) wrongLights(o.p, uses);
}

// run fn for 0..n on a few threads
template <class F> void parallel(size_t n, const volatile bool& stop, F fn) {
    std::atomic<size_t> next{0};
    auto run = [&] { SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL); for (size_t i; !stop && (i = next++) < n;) fn(i); };
    std::vector<std::thread> th;
    for (unsigned k = 1; k < std::clamp(std::thread::hardware_concurrency() / 3, 1u, 4u); ++k) th.emplace_back(run);
    run();
    for (auto& t : th) t.join();
}

struct TileFile { int tx, ty; std::wstring name; };
struct Head { bool world = false, lht = false; std::string name; std::vector<TileFile> tiles; uint64_t sig = 0; };

// global.cfg + folder list, the signature has size and date of every tile
bool readHead(const std::wstring& dir, const ChronoSet& ch, Head& o) {
    Text g;
    if (!g.load(dir + L"\\global.cfg")) return false;
    for (size_t i = 0; i < g.size(); ++i) {
        if (g.is(i, "[map]")) { o.tiles.push_back({(int)g.n(i + 1), (int)g.n(i + 2), toWide(std::string(g[i + 3]))}); i += 3; }
        else if (g.is(i, "[worldcoordinates]")) o.world = true;
        else if (g.is(i, "[lht]")) o.lht = true;
        else if (g.is(i, "[friendlyname]")) o.name = std::string(g[i + 1]);
    }
    uint64_t h = hash(&kVersion, sizeof kVersion);
    const Stamp gs = stamp(dir + L"\\global.cfg");
    h = hash(&gs, sizeof gs, h);
    auto add = [&](const std::wstring& d) {
        for (auto& e : list(d)) if (!e.dir && e.name.size() > 4 && !_wcsicmp(e.name.c_str() + e.name.size() - 4, L".map")) { h = hash(e.name.data(), e.name.size() * 2, h); h = hash(&e.st, sizeof e.st, h); }
    };
    add(dir);
    for (auto& d : ch.dirs) { h = hash(d.data(), d.size() * 2, h); add(d); }
    o.sig = h;
    return !o.tiles.empty();
}

// ---- binary cache ----
struct Out { std::string b; template <class T> void pod(const T& v) { b.append((const char*)&v, sizeof v); }
    template <class T> void vec(const std::vector<T>& v) { pod((uint64_t)v.size()); if (!v.empty()) b.append((const char*)v.data(), v.size() * sizeof(T)); }
    void str(const std::string& s) { pod((uint32_t)s.size()); b += s; } };
struct In { const char* p; const char* e; bool ok = true;
    template <class T> T pod() { T v{}; if ((size_t)(e - p) < sizeof v) { ok = false; return v; } memcpy(&v, p, sizeof v); p += sizeof v; return v; }
    template <class T> void vec(std::vector<T>& v) { const uint64_t n = pod<uint64_t>(); if (!ok || n > (uint64_t)(e - p) / sizeof(T)) { ok = false; return; } v.resize((size_t)n); if (n) memcpy((void*)v.data(), p, (size_t)n * sizeof(T)); p += n * sizeof(T); }
    std::string str() { const uint32_t n = pod<uint32_t>(); if (!ok || n > (size_t)(e - p)) { ok = false; return {}; } std::string s(p, n); p += n; return s; } };
constexpr uint64_t kMagic = 0x3150414D53494745ull;

// write the cache
void saveCache(const std::wstring& file, const MapData& m, uint64_t sig) {
    Out o;
    o.b.reserve(m.elems.size() * sizeof(Elem) + (1 << 20));
    o.pod(kMagic); o.pod(sig); o.pod((uint8_t)m.world); o.pod((uint8_t)m.lht); o.str(m.name); o.pod(m.missing); o.pod(m.deleted); o.pod(m.added);
    o.vec(m.tiles); o.vec(m.elems); o.vec(m.assets); o.vec(m.paths); o.vec(m.assetStamp);
    for (auto& s : m.assetRel) o.str(s);
    o.pod(hash(o.b.data(), o.b.size()));
    CreateDirectoryW(parent(file).c_str(), nullptr);
    if (!writeAll(file, o.b)) { g_log.line("cannot write the map cache"); return; }
    // keep the folder small, delete our oldest files
    auto l = list(parent(file));
    l.erase(std::remove_if(l.begin(), l.end(), [](const Entry& e) { return e.dir || e.name.size() < 6 || e.name.substr(e.name.size() - 5) != L".amap"; }), l.end());
    std::sort(l.begin(), l.end(), [](const Entry& a, const Entry& b) { return a.st.time > b.st.time; });
    for (size_t i = 24; i < l.size(); ++i) DeleteFileW((parent(file) + L"\\" + l[i].name).c_str());
}
// read the cache, false if it is old or broken
bool loadCache(const std::wstring& file, MapData& m, uint64_t sig) {
    std::string b;
    if (!readAll(file, b) || b.size() < 40) return false;
    uint64_t sum;
    memcpy(&sum, b.data() + b.size() - 8, 8);
    In i{b.data(), b.data() + b.size() - 8};
    if (i.pod<uint64_t>() != kMagic || i.pod<uint64_t>() != sig || hash(b.data(), b.size() - 8) != sum) return false;
    m.world = i.pod<uint8_t>(); m.lht = i.pod<uint8_t>(); m.name = i.str(); m.missing = i.pod<unsigned>(); m.deleted = i.pod<unsigned>(); m.added = i.pod<unsigned>();
    i.vec(m.tiles); i.vec(m.elems); i.vec(m.assets); i.vec(m.paths); i.vec(m.assetStamp);
    m.assetRel.resize(i.ok ? m.assets.size() : 0);
    for (auto& s : m.assetRel) s = i.str();
    return i.ok && m.assetStamp.size() == m.assets.size();
}
}  // namespace

// did a spline or object file change since the cache
bool assetsChanged(const MapData& m, const Roots& roots, const volatile bool& stop) {
    for (size_t i = 0; i < m.assetRel.size() && !stop; ++i) if (!(stamp(roots.resolve(m.assetRel[i])) == m.assetStamp[i])) return true;
    return false;
}

// load a map, from the cache if possible
std::shared_ptr<MapData> loadMap(const std::wstring& dir, int date, const Roots& roots, const std::wstring& cacheDir, const volatile bool& stop, bool useCache) {
    LARGE_INTEGER f, a, b;
    QueryPerformanceFrequency(&f); QueryPerformanceCounter(&a);
    auto done = [&](MapData& m) { QueryPerformanceCounter(&b); m.ms = (b.QuadPart - a.QuadPart) * 1000.0 / f.QuadPart; };
    const ChronoSet ch = activeChrono(dir, date);
    Head h;
    if (!readHead(dir, ch, h)) return nullptr;
    auto m = std::make_shared<MapData>();
    uint64_t key = 1469598103934665603ull;
    for (auto& d : ch.dirs) key = hash(d.data(), d.size() * 2, key);
    std::wstring slug = dir.substr(dir.find_last_of(L'\\') + 1), file;
    for (auto& c : slug) if (!iswalnum(c)) c = L'_';
    wchar_t hx[40];
    swprintf(hx, 40, L"_%08x.amap", (unsigned)(key ^ key >> 32));
    file = cacheDir + L"\\" + slug + hx;
    auto finish = [&] {
        m->dir = dir; m->date = date; m->chrono = ch.dirs; m->offLines = ch.off;
        m->size = tileSize(m->world, m->tiles[0].ty);
        m->index();
        done(*m);
    };
    if (useCache && loadCache(file, *m, h.sig) && !m->tiles.empty()) { m->fromCache = true; finish(); return m; }

    *m = MapData();
    m->world = h.world; m->lht = h.lht; m->name = h.name;
    std::vector<std::vector<RawElem>> raw(h.tiles.size());
    std::atomic<unsigned> del{0}, add{0};
    parallel(h.tiles.size(), stop, [&](size_t i) {
        Text t; std::vector<int> d;
        if (t.load(dir + L"\\" + h.tiles[i].name)) parseTile(t, false, raw[i], d);
        for (auto& c : ch.dirs) {                              // a chrono tile is only a diff
            if (!t.load(c + L"\\" + h.tiles[i].name)) continue;
            std::vector<RawElem> n;
            d.clear();
            parseTile(t, true, n, d);
            std::sort(d.begin(), d.end());
            const size_t k = raw[i].size();
            raw[i].erase(std::remove_if(raw[i].begin(), raw[i].end(), [&](const RawElem& e) { return std::binary_search(d.begin(), d.end(), e.id); }), raw[i].end());
            del += (unsigned)(k - raw[i].size()); add += (unsigned)n.size();
            raw[i].insert(raw[i].end(), std::make_move_iterator(n.begin()), std::make_move_iterator(n.end()));
        }
    });
    if (stop) return nullptr;
    // read every definition once
    std::unordered_map<std::string, uint32_t> ids;
    std::vector<std::string> rels;
    for (auto& t : raw) for (auto& e : t) if (ids.emplace(e.rel, (uint32_t)rels.size()).second) rels.push_back(e.rel);
    std::vector<RawAsset> as(rels.size());
    parallel(rels.size(), stop, [&](size_t i) { parseAsset(rels[i], roots, as[i]); });
    if (stop) return nullptr;
    for (size_t i = 0; i < as.size(); ++i) {
        Asset o{(uint32_t)m->paths.size(), (uint32_t)as[i].p.size(), 0, 0, 0, (uint8_t)(rels[i].size() > 4 && rels[i].compare(rels[i].size() - 4, 4, ".sli") == 0), 0, {}};
        m->missing += !as[i].found;
        for (auto& p : as[i].p) {
            if (p.type == 0) {
                if (!o.cars) { o.left = 1e9f; o.right = -1e9f; }
                o.cars = 1;
                o.left = std::min(o.left, p.x - p.width / 2); o.right = std::max(o.right, p.x + p.width / 2);
            }
            o.reach = std::max(o.reach, o.spline ? std::fabs(p.x) + p.width : std::hypot(p.x, p.y) + std::fabs(p.len));
            m->paths.push_back(p);
        }
        m->assets.push_back(o); m->assetRel.push_back(rels[i]); m->assetStamp.push_back(as[i].st);
    }
    for (size_t i = 0; i < raw.size(); ++i) {
        std::vector<Elem> v;
        for (auto& e : raw[i]) { const uint32_t k = ids[e.rel]; if (m->assets[k].count) v.push_back({e.id, k, e.x, e.y, e.h, e.len, e.rad, e.mirror}); }
        std::stable_sort(v.begin(), v.end(), [](const Elem& a, const Elem& b) { return a.id < b.id; });
        m->tiles.push_back({h.tiles[i].tx, h.tiles[i].ty, (uint32_t)m->elems.size(), (uint32_t)v.size()});
        m->elems.insert(m->elems.end(), v.begin(), v.end());
    }
    m->deleted = del; m->added = add;
    if (!cacheDir.empty()) saveCache(file, *m, h.sig);
    finish();
    return m;
}
}
