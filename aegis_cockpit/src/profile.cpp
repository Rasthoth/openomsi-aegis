#include "profile.h"
#include "state.h"
#include <algorithm>
#include <charconv>
#include <cmath>
#include <functional>

using omsi::Text;
// number to json text
static std::string js(double v, bool real = true) {
    char b[40];
    auto r = std::to_chars(b, b + sizeof b, v);
    std::string s(b, r.ptr);
    return real && s.find_first_of(".e") == std::string::npos ? s + ".0" : s;
}
static std::string js(const std::string& s) { std::string o = "\""; for (char c : s) { if (c == '"' || c == '\\') o += '\\'; if ((unsigned char)c >= 32) o += c; } return o + "\""; }
static double r3(double v) { char b[40]; snprintf(b, sizeof b, "%.3f", v); return strtod(b, nullptr); }   // round by decimal text
static std::string base(const std::wstring& p) { return omsi::lower(toUtf8(p.substr(p.find_last_of(L'\\') + 1))); }

// read a file once and keep it
const Text& ProfileScanner::text(const std::wstring& p) {
    auto [it, fresh] = texts_.try_emplace(p);
    if (fresh) { ++files; it->second.load(p); }
    return it->second;
}
// find a file next to another one
std::wstring ProfileScanner::at(const std::wstring& dir, std::string_view name) const {
    const std::wstring p = omsi::join(dir, std::string(name));
    if (omsi::stamp(p).ok()) return p;
    for (auto& a : roots_.dirs) if (p.size() > a.size() && !_wcsnicmp(p.c_str(), a.c_str(), a.size()))   // the file can be in the other content root
        for (auto& b : roots_.dirs) if (&a != &b) if (std::wstring q = b + p.substr(a.size()); omsi::stamp(q).ok()) return q;
    return p;
}
// file list behind a tag
std::vector<std::wstring> ProfileScanner::listed(const Text& t, const char* tag, const std::wstring& dir) const {
    std::vector<std::wstring> o;
    for (size_t i = 0; i < t.size(); ++i) {
        double n;
        if (!t.is(i, tag) || !t.num(i + 1, n) || n < 0 || n > 500) continue;
        for (int k = 0; k < (int)n; ++k) if (!t[i + 2 + k].empty()) o.push_back(at(dir, t[i + 2 + k]));
    }
    return o;
}

// PAX_ExitN -> door leaf pair, door var prefix (door_ / door), electric or not
const ProfileScanner::Script& ProfileScanner::script(const std::wstring& p) {
    auto [it, fresh] = scripts_.try_emplace(p);
    Script& s = it->second;
    if (!fresh) return s;
    const Text& t = text(p);
    for (size_t i = 0; i < t.size(); ++i) {
        std::string_view v = t[i];
        v = v.substr(0, v.find('\''));
        const bool gate = v.find('>') != v.npos && v.find("_Open") != v.npos, el = v.find("(") != v.npos && v.size() > 30;
        if (!gate && !el) continue;
        const std::string x = omsi::lower(v);
        if (el) if (const size_t k = x.find("(s.l.visvar_equipment_is_electric)"); k != x.npos && k >= 2) {
            size_t e = x.find_last_not_of(" \t", k - 1);
            if (e != x.npos && e + 1 < k && x[e] == '1' && (e == 0 || x[e - 1] == ' ' || x[e - 1] == '\t')) s.electric = true;
        }
        if (!gate) continue;
        std::string pre; int pair = -1;
        for (size_t k = 0; pair < 0 && (k = x.find("(l.l.door", k)) != x.npos; ++k) {
            size_t q = k + 9;
            const bool us = q < x.size() && x[q] == '_';
            q += us;
            if (q + 1 < x.size() && isdigit((unsigned char)x[q]) && x[q + 1] == ')') { pair = (x[q] - '0') / 2; pre = us ? "door_" : "door"; }
        }
        if (pair < 0) continue;
        for (size_t k = 0; (k = x.find("s.l.pax_exit", k)) != x.npos; ++k)
            if (k + 17 < x.size() + 1 && isdigit((unsigned char)x[k + 12]) && x.compare(k + 13, 5, "_open") == 0) { s.exits[x[k + 12] - '0'].insert(pair); ++s.prefix[pre]; }
    }
    return s;
}

// one .bus part: size (from the model origin), axles, moving door leaves, rear part
const ProfileScanner::Section& ProfileScanner::section(const std::wstring& p) {
    auto [it, fresh] = sections_.try_emplace(p);
    Section& s = it->second;
    if (!fresh) return s;
    const Text& t = text(p);
    const std::wstring dir = omsi::parent(p);
    bool box = false, model = false, back = false;
    for (size_t i = 0; i + 1 < t.size(); ++i) {
        if (!box && t.is(i, "[boundingbox]")) {
            box = true;
            double b[6]; bool ok = true;
            for (int k = 0; k < 6; ++k) ok &= t.num(i + 1 + k, b[k]);
            if (ok && b[1] > 1 && b[1] < 25) { s.box = true; s.front = r3(b[4] + b[1] / 2); s.rear = r3(b[4] - b[1] / 2); }
        } else if (double v; t.is(i, "achse_long") && t.num(i + 1, v)) s.axles.push_back(v);
        else if (!model && t.is(i, "[model]")) {
            model = true;
            const Text& m = text(at(dir, t[i + 1]));
            for (size_t k = 0; k < m.size(); ++k) {              // "door2" under [mouseevent] is a click name, not an animation
                if (m[k].size() < 5 || (m[k][0] | 32) != 'd') continue;
                std::string y = omsi::lower(m[k]);
                if (y.compare(0, 4, "door")) continue;
                y = y.substr(y[4] == '_' ? 5 : 4);
                if (y.empty() || !isdigit((unsigned char)y[0]) || (k && m.is(k - 1, "[mouseevent]"))) continue;
                const std::string e = y.substr(1);
                if (e.empty() || e == "_x" || e == "_y" || e == "_positionx" || e == "_positiony") s.leaves.insert(y[0]);
            }
        } else if (!back && t.is(i, "[couple_back]")) { back = true; const std::wstring n = at(dir, t[i + 1]); if (omsi::stamp(n).ok()) s.next = n; }
    }
    std::sort(s.axles.rbegin(), s.axles.rend());
    return s;
}

// scan a whole bus
std::string ProfileScanner::scan(const std::string& rel) {
    const std::wstring p = roots_.resolve(rel);
    if (p.empty()) return {};
    const Text& L = text(p);
    const std::wstring dir = omsi::parent(p);
    bool cabin = false, scr = false;
    for (size_t i = 0; i < L.size(); ++i) { cabin |= L.is(i, "[passengercabin]"); scr |= L.is(i, "[script]"); }
    if (!cabin || !scr) return {};
    std::map<std::string, std::string> vars;
    for (auto& f : listed(L, "[varnamelist]", dir)) { const Text& t = text(f); for (size_t i = 0; i < t.size(); ++i) if (!t[i].empty()) vars.emplace(omsi::lower(t[i]), std::string(t[i])); }
    if (!vars.count("engine_n")) return {};

    std::vector<const Section*> parts;
    for (std::wstring q = p; !q.empty() && parts.size() < 4; q = parts.back()->next) parts.push_back(&section(q));
    std::map<int, std::set<int>> exits; std::map<std::string, int> prefix; bool electric = false;
    for (auto& f : listed(L, "[script]", dir)) {
        const Script& s = script(f);
        electric |= s.electric;
        for (auto& k : s.prefix) prefix[k.first] += k.second;
        for (auto& k : s.exits) exits[k.first].insert(k.second.begin(), k.second.end());
    }
    std::map<std::string, double> con;
    for (auto& f : listed(L, "[constfile]", dir)) {
        const Text& t = text(f);
        for (size_t i = 0; i + 2 < t.size(); ++i) if (double v; t.is(i, "[const]") && t.num(i + 2, v)) con[omsi::lower(t[i + 1])] = v;
    }
    auto num = [&](const char* k) { const auto i = con.find(k); return i == con.end() ? 0.0 : i->second; };
    auto var = [&](const char* k) { const auto i = vars.find(k); return i == vars.end() ? std::string(k) : i->second; };
    std::string o;
    auto put = [&](const char* k, const std::string& v) { o += (o.empty() ? "{\"" : ",\"") + std::string(k) + "\":" + v; };

    // doors: leaves that really move in the model. pairs = pair number per door (door_2/3 -> 1)
    // prefix: first the one the script uses for passengers, then the one with more leaves
    std::set<int> has[2];
    static const char* const kPre[2] = {"door_", "door"};
    for (auto* s : parts) for (char d : s->leaves) for (int k = 0; k < 2; ++k) if (vars.count(kPre[k] + std::string(1, d))) has[k].insert((d - '0') / 2);
    const int pre = std::pair(prefix["door"], has[1].size()) > std::pair(prefix["door_"], has[0].size());
    const std::vector<int> pairs(has[pre].begin(), has[pre].end());
    if (!pairs.empty()) {
        put("door_var", js(std::string(kPre[pre])));
        std::string s;
        for (int v : pairs) s += (s.empty() ? "" : ",") + std::to_string(v);
        put("pairs", "[" + s + "]");
    }
    // PAX_ExitN -> door number (1 = front). an exit disabled in the script takes the door of its pair, else 0
    if (!exits.empty() && !pairs.empty()) {
        int m[8] = {}; bool any = false;
        for (int n = 0; n < 8; ++n) {
            int c = 0, v = 0;
            if (const auto e = exits.find(n); e != exits.end()) for (int q : e->second) if (const auto w = std::find(pairs.begin(), pairs.end(), q); w != pairs.end()) { ++c; v = (int)(w - pairs.begin()) + 1; }
            if (c == 1) { m[n] = v; any = true; }
        }
        std::string s;
        for (int n = 0; n < 8; ++n) s += (n ? "," : "") + std::to_string(m[n] ? m[n] : m[n ^ 1]);
        if (any) put("exits", "[" + s + "]");
    }
    const double cap = num("engine_tank_capacity"), rpm = num("engine_governed_max_rpm");
    if (cap > 5) put("tank_l", js(cap));
    if (rpm >= 1000 && rpm <= 6000) put("max_rpm", js(std::nearbyint(rpm), false));
    const std::string bus = base(p), folder = base(dir);
    auto batt = [&](const std::string& v, double max, bool ev) {
        put("batt", "{\"var\":" + js(v) + ",\"max\":" + js(max) + ",\"ev\":" + (ev ? "true" : "false") + (ev && vars.count("e_motor_on") ? ",\"ready\":" + js(vars["e_motor_on"]) : "") + "}");
    };
    if (vars.count("elfa2_battery_level")) batt(var("elfa2_battery_level"), 1, false);
    else if (electric && vars.count("battery_tank_content")) batt(var("battery_tank_content"), 250, true);
    else if (folder == "bluebus12" || (folder == "gmc lf12e" && bus.find("electric") != bus.npos)) batt(var("engine_tank_content"), cap != 0 ? cap : 250, true);   // two buses keep the charge in the tank var
    // sizes, each part from its own body_frame origin
    std::string s;
    for (auto* q : parts) { if (!q->box) break; s += (s.empty() ? "{\"front\":" : ",{\"front\":") + js(q->front) + ",\"rear\":" + js(q->rear) + "}"; }
    if (!s.empty()) put("parts", "[" + s + "]");
    const auto& ax = parts[0]->axles;
    if (ax.size() >= 2 && ax[0] - ax[1] > 2) { put("axle_f", js(r3(ax[0]))); put("axle_r", js(r3(ax[1]))); }   // front + drive axle
    return o.empty() ? o : o + "}";
}

// ---- service ----
static std::string keyOf(const std::string& file) { std::string k = omsi::lower(file); for (char& c : k) if (c == '\\') c = '/'; return k; }
// json back to text
static std::string dump(const Json& j) {
    std::string o;
    switch (j.type) {
    case Json::Null: return "null";
    case Json::Bool: return j.num ? "true" : "false";
    case Json::Num:  return js(j.num, false);
    case Json::Str:  return js(j.str);
    case Json::Arr:  for (auto& v : j.arr) o += (o.empty() ? "" : ",") + dump(v); return "[" + o + "]";
    case Json::Obj:  for (size_t i = 0; i < j.arr.size(); ++i) o += (i ? "," : "") + js(j.keys[i]) + ":" + dump(j.arr[i]); return "{" + o + "}";
    }
    return "null";
}

void ProfileService::start(const std::wstring& dataDir) { dir_ = dataDir; quit_ = false; th_ = std::thread([this] { run(); }); }
void ProfileService::stop() {
    { std::lock_guard<std::mutex> lk(mx_); quit_ = true; }
    cv_.notify_all();
    if (th_.joinable()) th_.join();
}
void ProfileService::want(const std::string& f) { std::lock_guard<std::mutex> lk(mx_); if (f.empty()) { want_.clear(); done_.clear(); return; } if (f != want_) { want_ = f; cv_.notify_all(); } }
std::string ProfileService::state() { std::lock_guard<std::mutex> lk(mx_); return state_; }

// worker thread
void ProfileService::run() {
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
    const omsi::Roots roots = omsi::Roots::find(dir_);
    std::unique_lock<std::mutex> lk(mx_);
    while (!quit_) {
        cv_.wait(lk, [this] { return quit_ || (!want_.empty() && want_ != done_); });
        if (quit_) break;
        const std::string file = want_, key = keyOf(file);
        lk.unlock();
        // read again every time we get in (some 10 ms), so the profile is always up to date
        const ULONGLONG t0 = GetTickCount64();
        ProfileScanner sc(roots);
        std::string p, why;
        try { p = sc.scan(file); } catch (const std::exception& e) { why = e.what(); }
        const unsigned ms = (unsigned)(GetTickCount64() - t0);
        const char* what = "no cockpit profile found";
        if (!p.empty()) {
            const std::wstring path = dir_ + L"\\profiles.json";
            std::string text; Json all, neu;
            Json::parse(p, neu);
            if (!omsi::readAll(path, text) || !Json::parse(text, all) || !all.find("buses") || all.find("buses")->type != Json::Obj) { all = Json(); Json::parse("{\"v\":1,\"buses\":{}}", all); }
            Json* b = const_cast<Json*>(all.find("buses"));
            b->type = Json::Obj;
            const Json* old = b->find(key.c_str());
            if (old && dump(*old) == dump(neu)) what = "same as the cache";
            else {
                what = old ? "files changed, cache renewed" : "new bus, added to the cache";
                if (old) *const_cast<Json*>(old) = neu; else { b->keys.push_back(key); b->arr.push_back(neu); }
                if (!omsi::writeAll(path, dump(all))) what = "cannot write the cache, used anyway";
            }
        }
        g_log.line("bus profile: %s -> %s (%u files, %u ms)%s%s", key.c_str(), what, sc.files, ms, why.empty() ? "" : " ERROR: ", why.c_str());
        lk.lock();
        done_ = file;
        if (want_ == file) { ++gen_; state_ = p.empty() ? "" : "{\"file\":" + js(key) + ",\"gen\":" + std::to_string(gen_) + "," + p.substr(1); }
    }
}

// scan every installed bus
int ProfileService::buildAll(const std::wstring& out, const omsi::Roots& roots) {
    ProfileScanner sc(roots);
    std::map<std::string, std::string> all;
    std::function<void(const std::wstring&, const std::string&)> walk = [&](const std::wstring& d, const std::string& rel) {
        for (auto& e : omsi::list(d)) {
            const std::string r = rel + "\\" + toUtf8(e.name);
            if (e.dir) walk(d + L"\\" + e.name, r);
            else if (e.name.size() > 4 && !_wcsicmp(e.name.c_str() + e.name.size() - 4, L".bus") && !all.count(keyOf(r))) if (std::string p = sc.scan(r); !p.empty()) all[keyOf(r)] = p;
        }
    };
    for (auto& r : roots.dirs) walk(r + L"\\Vehicles", "Vehicles");
    std::string o;
    for (auto& k : all) o += (o.empty() ? "" : ",") + js(k.first) + ":" + k.second;
    if (all.empty() || !omsi::writeAll(out, "{\"v\":1,\"buses\":{" + o + "}}")) return 1;
    g_log.line("bus profiles: %u buses, %u files", (unsigned)all.size(), sc.files);
    return 0;
}
