#include "model.h"
#include "text.h"
#include <algorithm>

// ease in/out
static double ease(double p) { p = std::clamp(p, 0.0, 1.0); return p < 0.5 ? 4 * p * p * p : 1 - std::pow(-2 * p + 2, 3) / 2; }
static double wrap180(double d) { d = std::fmod(d + 180, 360); return d < 0 ? d + 180 : d - 180; }
constexpr double kRad = 3.14159265358979 / 180;

// smooth follow, same at any frame rate
static float follow(float v, double goal, double dt, double tau) {
    if (std::isnan(goal)) return NAN;
    if (std::isnan(v)) return (float)goal;
    return (float)(v + (goal - v) * (1 - std::exp(-dt / tau)));
}

// all texts go through one rule, the same text is not worked on twice
void CockpitModel::tidy() {
    if (texts_.size() > 400) texts_.clear();
    auto memo = [&](std::string& s, char kind, auto&& f) {
        if (s.size() < 2) return;
        auto [it, isNew] = texts_.try_emplace(kind + s);
        if (isNew) it->second = f(s);
        s = it->second;
    };
    auto& s = f_.slow; auto& b = f_.ibisData;
    if (!turkish_) { turkish_ = looksTurkish(s.dest) || looksTurkish(b.from) || looksTurkish(b.to); for (auto& c : s.chain) turkish_ = turkish_ || looksTurkish(c.name); }
    const char k = turkish_ ? 't' : 'p';
    auto place = [&](const std::string& v) { return tidyPlace(v, turkish_); };
    memo(s.dest, k, place);
    for (auto& c : s.chain) memo(c.name, k, place);
    for (auto* v : {&b.ziel, &b.from, &b.to, &b.device}) memo(*v, k, place);
}

// one frame of the model
void CockpitModel::step(const Telemetry& t, const ModelInput& in) {
    const double dt = std::clamp(in.dt, 0.0, 0.25);
    f_.now += (float)dt;
    f_.slow = t.slow; f_.alert = t.alert; f_.adas = t.adas; f_.glosa = t.glosa; f_.ibisData = t.ibis;
    tidy();
    move_ = 0;
    const float g0 = f_.glass, c0 = f_.compact, b0 = f_.bright;
    f_.glass = follow(f_.glass, in.clearGlass ? 1 : 0, dt, 0.22);
    f_.compact = follow(f_.compact, in.look == 2 ? 1 : 0, dt, 0.16);
    f_.bright = follow(f_.bright, in.look == 1 ? 0.62 : 1, dt, 0.2);
    if (std::fabs(f_.glass - (in.clearGlass ? 1 : 0)) < 0.004f) f_.glass = in.clearGlass ? 1 : 0;
    if (std::fabs(f_.compact - (in.look == 2 ? 1 : 0)) < 0.004f) f_.compact = in.look == 2 ? 1 : 0;
    // radio runs in real time, speech goes on while the game is paused
    static const AudioState none{true, false, false, false, false, 0, 0};
    radio_.step(t.radio, t.radioRev, in.audio ? *in.audio : none, dt, f_.radio);
    f_.lit.talk = follow(f_.lit.talk, f_.radio.speaking ? 1 : 0, dt, 0.18);
    move_ += std::fabs(f_.glass - g0) + std::fabs(f_.compact - c0) + std::fabs(f_.bright - b0);
    f_.pulse = 0.5f - 0.5f * (float)std::cos(f_.now * 2 * 3.14159265 * 1.1);
    // game hangs or plugin silent: scene freezes instead of closing. hiding is up to main
    const auto& mh = t.link[SRC_MH];
    f_.stale = !mh.count || !t.fastRev || (!in.paused && in.nowMs > mh.lastMs + 2500);
    if (f_.stale && mh.count && t.fastRev) { f_.lively = false; return; }
    if (!in.paused) {
        const double m = move_;
        values(t, dt); adas(t, in, dt); road(t, dt);
        static const omsi::NavWorld none;
        nav_.step(in.nav ? *in.nav : none, f_.hasEgo, f_.ex, f_.ey, f_.hdg, t.slow.duty ? t.slow.passed : -1, dt);
        f_.nav = nav_.state();
        if (f_.dome < 0.01f) move_ = m;              // invisible gauges dont raise the frame rate
    }
    stages(t, in);
    f_.lively = move_ > 0.0025;
}

// ---- state machine ----
void CockpitModel::stages(const Telemetry& t, const ModelInput& in) {
    const double dt = in.paused ? 0 : std::clamp(in.dt, 0.0, 0.25);
    const auto& fa = t.fast;
    const bool data = t.slow.veh && t.fastRev;

    // old recordings have no elec/eng_on, guess from rpm and ibis
    if (fa.engOn >= 0) eng_ = fa.engOn == 1;
    else eng_ = eng_ ? fa.rpm > 60 : fa.rpm > 100;
    const bool run  = data && (eng_ || fa.evReady == 1 || (fa.evReady < 0 && t.slow.ready));
    const bool elec = data && (run || (fa.elec >= 0 ? fa.elec == 1 : t.slow.salon || t.ibis.veh || t.ibis.login || fa.rpm > 0));

    Stage s = f_.stage;
    offT_ = elec ? 0 : offT_ + dt;
    if (!elec) { if (offT_ > 0.35) s = Stage::Off; }
    else if (run) { stallT_ = 0; s = Stage::Drive; }
    else if (s == Stage::Drive) {
        // buses with start-stop stay in gear at stops, so the timer only runs in N or with the hand brake
        if (fa.gear == "N" || fa.gear.empty() || fa.hb) stallT_ += dt; else stallT_ = 0;
        if (stallT_ >= kStallHold) s = Stage::Ibis;
    } else s = Stage::Ibis;

    if (s != f_.stage) {
        if (s == Stage::Drive) {
            // no greeting if we start in the middle of a drive
            const bool greet = !(first_ && std::fabs(fa.spd) > 3);
            bootT_ = greet ? 0 : -1;
            wantSweep_ = greet;
        }
        f_.stage = s;
    }
    if (data) first_ = false;

    const std::string& vis = t.ibis.vis;
    f_.brief = s == Stage::Drive && bootT_ < 0 && (vis == "manual" || vis == "auto_trip");
    const bool ibisOn = s == Stage::Ibis || f_.brief, driveOn = s == Stage::Drive && !f_.brief;

    // order: ibis fades -> notch rises -> wings open, closing is the other way
    auto run1 = [&](double& p, bool up, double tu, double td) {
        const double q = p;
        p = std::clamp(p + (up ? dt / tu : -dt / td), 0.0, 1.0);
        move_ += std::fabs(p - q) * 4;
    };
    const bool quick = f_.brief || bootT_ < 0;
    run1(pWing_, driveOn && pDome_ > 0.62, quick ? 0.55 : 0.95, 0.42);
    run1(pDome_, driveOn ? pIbis_ < 0.35 : pWing_ > 0.45, quick ? 0.55 : 0.85, 0.5);
    run1(pIbis_, ibisOn && pDome_ < 0.45, 0.6, 0.4);
    f_.ibis = (float)ease(pIbis_); f_.dome = (float)ease(pDome_); f_.wings = (float)ease(pWing_);

    if (wantSweep_ && pWing_ > 0.18) { wantSweep_ = false; sweepT_ = 0; }
    if (sweepT_ >= 0) { sweepT_ += dt; move_ += 0.1; if (sweepT_ > 1.7) sweepT_ = -1; }
    f_.sweep = sweepT_ < 0 ? -1.f : (float)(sweepT_ / 1.7);

    // rpm bar greeting: 0 -> full -> idle
    float bar = std::clamp(f_.rpm / std::max(1.f, f_.maxRpm), 0.f, 1.f);
    if (bootT_ >= 0) {
        if (pWing_ > 0.45) bootT_ += dt;
        move_ += 0.1;
        const double b = bootT_ / 1.7;
        if (b >= 1) bootT_ = -1;
        else if (b < 0.45) bar = (float)ease(b / 0.45);
        else bar = (float)(1 + (bar - 1) * ease((b - 0.45) / 0.55));
        if (pWing_ <= 0.45) bar = 0;
        if (s != Stage::Drive) bootT_ = -1;
    }
    f_.rpmBar = bar;
}

// ---- gauges ----
static int gearRank(const std::string& g) {
    if (g == "R") return -1;
    if (g.empty() || g == "N") return 0;
    return g.size() > 1 ? 1 + std::atoi(g.c_str() + 1) : 1;
}

// smooth all values
void CockpitModel::values(const Telemetry& t, double dt) {
    const auto& a = t.fast; const auto& s = t.slow;
    // visible change = 60 fps
    auto go = [&](float& v, double goal, double tau, double vis) {
        const float q = v;
        v = follow(v, goal, dt, tau);
        if (!std::isnan(q) && !std::isnan(v)) move_ += std::fabs(v - q) / vis * 0.05;
    };
    go(f_.spd, std::fabs(a.spd), 0.10, 1);
    go(f_.rpm, a.rpm, 0.085, 170);                    // idle shaking does not need 60 fps
    go(f_.nm, std::isnan(a.nm) ? 0 : a.nm, 0.12, 1e6);
    go(f_.hp, a.hp, 0.12, 1e6);
    go(f_.thr, a.thr / 100.0, 0.06, 0.05);
    go(f_.brk, a.brk / 100.0, 0.06, 0.05);
    f_.hasNm = !std::isnan(a.nm);
    f_.hasTurbo = !a.turbo.empty();
    if (f_.hasTurbo) {                               // "81%" or "1.2 bar"
        char* e = nullptr;
        const double v = std::strtod(a.turbo.c_str(), &e);
        go(f_.turbo, v, 0.12, 1e6);
        while (*e == ' ') ++e;
        f_.turboUnit = e;
    }
    // scale: a bit above the rev limiter, rounded to 100
    const float top = s.maxRpm > 0 ? (float)std::ceil(s.maxRpm * 1.06 / 100) * 100 : 2400.f;
    f_.maxRpm = follow(f_.maxRpm, top, dt, 0.3);

    if (a.gear != f_.gear) {
        f_.gearDir = gearRank(a.gear) >= gearRank(f_.gear) ? 1 : -1;
        f_.gearOld = f_.gear; f_.gear = a.gear; gearP_ = 0;
    }
    if (gearP_ < 1) { gearP_ = std::min(1.0, gearP_ + dt / 0.26); move_ += 0.1; }
    f_.gearT = (float)(1 - std::pow(1 - gearP_, 3));

    const bool on[L_COUNT] = {a.bl, a.br, s.park, s.low, s.high, s.fog, s.salon, a.hb, a.sb, a.stop, t.adas.asr};
    for (int i = 0; i < L_COUNT; ++i) {              // like a bulb: fast on, slow off
        const float q = f_.lamp[i];
        f_.lamp[i] = follow(q, on[i], dt, on[i] ? 0.035 : 0.10);
        move_ += std::fabs(f_.lamp[i] - q) * 0.1;
    }
    f_.doors.resize(a.doors.size());
    for (size_t i = 0; i < f_.doors.size(); ++i) {
        auto& d = f_.doors[i];
        go(d.open, std::clamp(a.doors[i], 0.0, 1.0), 0.07, 0.02);
        const int k = i < a.dreq.size() ? a.dreq[i] : 0;
        if (k) d.kind = k;
        go(d.req, k ? 1 : 0, k ? 0.05 : 0.14, 0.05);
    }
    go(f_.air, s.air, 0.4, 0.05); go(f_.eng, s.eng, 0.6, 1); go(f_.cabin, s.cabin, 0.6, 0.5); go(f_.outT, s.outT, 0.8, 0.5);
    go(f_.fuel, s.fuel >= 0 ? s.fuel : NAN, 0.6, 1);

    double lv = 0;
    if (s.lim > 0) lv = a.over ? 2 : std::fabs(a.spd) >= s.lim - 3 ? 1 : 0;
    go(f_.over, lv, 0.16, 0.1);
    // new stop: jump, dont smooth
    if (std::isnan(a.dist) || std::isnan(f_.dist) || std::fabs(a.dist - f_.dist) > 60) f_.dist = (float)a.dist;
    else go(f_.dist, a.dist, 0.15, 1);
    if (t.alert.air || t.alert.eng || t.alert.radar || t.alert.fuel) move_ += 0.1;   // pulse
}

// ---- assist lights ----
void CockpitModel::adas(const Telemetry& t, const ModelInput& in, double dt) {
    const auto& L = t.link[SRC_ADAS];
    const bool fresh = L.count && in.nowMs <= L.lastMs + 1500;    // plugin silent: dont leave the warning hanging
    const Telemetry::Adas a = fresh && t.adas.on ? t.adas : Telemetry::Adas{};
    f_.adas = a;
    f_.adasOff = L.count && !t.adas.on;
    auto go = [&](float& v, bool on, double up = 0.045, double down = 0.24) {
        v = follow(v, on ? 1 : 0, dt, on ? up : down);
        if (v < 0.004f && !on) v = 0;
        if (v > 0.02f) move_ += 0.1;
    };
    const int side[2] = {a.bl, a.br}, tail[2] = {a.tl, a.tr};
    for (int i = 0; i < 2; ++i) {
        go(f_.lit.near_[i], side[i] == 1, 0.12, 0.35);
        go(f_.lit.risk[i], side[i] >= 2);
        go(f_.lit.tail[i], side[i] >= 2 && tail[i] >= 2, 0.045, 0.6);
        go(f_.lit.lane[i], a.ldw == 3 + i, 0.05, 0.30);
    }
    const int w = a.act == 3 ? 4 : a.lvl >= 2 ? (a.act ? 3 : 2) : a.lvl == 1 ? 1 : 0;
    if (w) f_.warnDir = f_.lit.fcw + f_.lit.brake < 0.05f ? (float)a.dir : follow(f_.warnDir, a.dir, dt, 0.12);   // new: starts at the right place
    go(f_.lit.fcw, w == 1); go(f_.lit.brake, w >= 2, 0.03, 0.30); go(f_.lit.asr, a.asr, 0.05, 0.30);
    if (w) { f_.warn = w; f_.warnKind = a.kind; f_.ttc = std::isnan(a.ttc) ? 0 : (float)a.ttc; }
}

// ---- road: position comes at 10 Hz, traffic at 5 Hz, fill the frames in between ----
void CockpitModel::road(const Telemetry& t, double dt) {
    if (std::isnan(t.ego.x) || std::isnan(t.ego.y)) { f_.hasEgo = false; f_.cars.clear(); return; }
    if (t.egoRev != egoRev_) {
        egoRev_ = t.egoRev;
        tx_ = t.ego.x; ty_ = t.ego.y; th_ = t.ego.hdg;
        if (!f_.hasEgo || std::hypot(tx_ - f_.ex, ty_ - f_.ey) > 40) { f_.ex = tx_; f_.ey = ty_; f_.hdg = (float)th_; lastHdg_ = th_; }
        f_.hasEgo = true;
    }
    const double v = t.fast.spd / 3.6, h = f_.hdg * kRad;
    const double mx = std::sin(h) * v * dt, my = std::cos(h) * v * dt;
    f_.ex += mx; f_.ey += my; tx_ += mx; ty_ += my;
    const double k = 1 - std::exp(-dt / 0.18);
    f_.ex += (tx_ - f_.ex) * k; f_.ey += (ty_ - f_.ey) * k;
    f_.hdg = (float)(f_.hdg + wrap180(th_ - f_.hdg) * (1 - std::exp(-dt / 0.14)));
    f_.hdg = (float)std::fmod(f_.hdg + 360, 360);
    if (dt > 0) {
        f_.yawRate = follow(f_.yawRate, wrap180(f_.hdg - lastHdg_) / dt, dt, 0.35);
        f_.curv = follow(f_.curv, std::fabs(v) > 1.2 ? std::clamp(f_.yawRate * kRad / v, -0.09, 0.09) : 0, dt, 0.3);
    }
    lastHdg_ = f_.hdg;
    if (std::fabs(v) > 0.3) move_ += 0.1;

    if (t.carsRev != carsRev_) {
        carsRev_ = t.carsRev;
        for (auto& c : f_.cars) c.live = false;
        for (auto& n : t.cars) {
            auto it = std::find_if(f_.cars.begin(), f_.cars.end(), [&](const RoadCar& c) { return c.id == n.id; });
            if (it == f_.cars.end()) {
                if (std::hypot(n.x - t.ego.x, n.y - t.ego.y) > 260 || f_.cars.size() > 80) continue;
                f_.cars.push_back({});
                it = f_.cars.end() - 1;
                it->id = n.id; it->x = n.x; it->y = n.y; it->h = n.h;
            }
            it->tx = n.x; it->ty = n.y; it->th = n.h; it->v = n.v; it->brake = n.brake; it->live = true;
            it->w = (float)std::clamp(n.w, 0.6, 3.0); it->l = (float)std::clamp(n.l, 0.6, 24.0);
            it->bus = n.kind.find("bus") != std::string::npos;
        }
    }
    const double hr = f_.hdg * kRad, s = std::sin(hr), c = std::cos(hr);
    for (auto& r : f_.cars) {
        const double q = r.h * kRad, d = r.v / 3.6 * dt;
        if (r.live) { r.tx += std::sin(q) * d; r.ty += std::cos(q) * d; }
        r.x += std::sin(q) * d * (r.live ? 1 : 0); r.y += std::cos(q) * d * (r.live ? 1 : 0);
        const double e = 1 - std::exp(-dt / 0.22);
        r.x += (r.tx - r.x) * e; r.y += (r.ty - r.y) * e; r.h += wrap180(r.th - r.h) * e;
        r.a = follow(r.a, r.live ? 1 : 0, dt, 0.25);
        const double dx = r.x - f_.ex, dy = r.y - f_.ey;
        r.rx = (float)(dx * c - dy * s); r.ry = (float)(dx * s + dy * c); r.rh = (float)(wrap180(r.h - f_.hdg) * kRad);
        if (r.v > 1 && std::fabs(r.ry) < 60 && std::fabs(r.rx) < 40) move_ += 0.1;
    }
    std::erase_if(f_.cars, [](const RoadCar& r) { return !r.live && r.a < 0.02f; });
}
