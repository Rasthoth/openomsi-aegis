#include "demo.h"
#include <algorithm>

// 0..1 between a and b
static double ramp(double t, double a, double b) { return std::clamp((t - a) / (b - a), 0.0, 1.0); }
static bool in(double t, double a, double b) { return t >= a && t < b; }

// script of the demo, one step
void Demo::step(double T, unsigned long long now, Telemetry& tel, LinkState& link, AudioState& audio) {
    const int loop = (int)(T / kLength);
    // wait kHold s before the engine starts so the welcome and briefing can be seen
    const double u = T - loop * kLength, t0 = u < 8.5 ? u : std::max(8.5, u - kHold);
    // at 34 s driving is frozen and the assist + radio scenes play for kAssist s (q)
    const double q = t0 >= 34 && t0 < 34 + kAssist ? t0 - 34 : -1, t = t0 < 34 ? t0 : std::max(34.0, t0 - kAssist);
    if (last_ < 0 || loop != loop_) { const int l = loop; *this = Demo(); loop_ = l; last_ = T; }
    const double dt = std::clamp(T - last_, 0.0, 0.1);
    last_ = T;
    const int nd = loop % 3 == 0 ? 4 : loop % 3 == 1 ? 2 : 3;
    static const char* names[] = {"Hauptbahnhof", "Rathausplatz", "Universit\u00e4tsklinikum S\u00fcd", "Herschelstra\u00dfe", "Am Alten Schlachthof", "Betriebshof"};

    // timeline
    const bool elec = in(t, 2, 87), eng = in(t, 9.6, 72) || in(t, 73.6, 80);   // 72-73.6: engine stopped by mistake
    double want = 0;                                  // target speed
    if (in(t, 24, 34)) want = 53.5; else if (in(t, 34, 41)) want = 46; else if (in(t, 41, 47)) want = 46 * (1 - ramp(t, 41, 46.5));
    else if (in(t, 58, 66)) want = 38; else if (in(t, 66, 70)) want = 38 * (1 - ramp(t, 66, 69.5)); else if (in(t, 80.5, 81)) want = 0;
    if (in(q, 20, 24.5)) want = 0;                   // auto brake: full stop
    const double a = std::clamp((want - v_) * (in(q, 20, 24.5) ? 4 : 0.9), in(q, 20, 24.5) ? -26.0 : -9.0, 5.6);
    v_ = std::max(0.0, v_ + a * dt);
    if (want == 0 && v_ < 0.4) v_ = 0;
    const bool rev = in(t, 71, 71.6);

    // gear and rpm
    static const double up[] = {0, 14, 23, 32, 42, 52};
    const bool drive = in(t, 21.5, 47.5) || in(t, 56.5, 70.5);
    int g = 0;
    if (drive && v_ > 0.6) { g = 1; for (int i = 1; i < 5; ++i) if (v_ > up[i] - (gear_ > i ? 3 : 0)) g = i + 1; }
    gear_ = g;
    double r = 0;
    if (in(t, 8.9, 9.6)) r = 190 + 30 * std::sin(t * 40);
    else if (eng) {
        r = 600 + 520 * std::exp(-(t - 9.6) * 1.6) * (t < 14);
        if (g) r = std::clamp(720 + (v_ - (g > 1 ? up[g - 1] : 0)) * (g == 1 ? 78 : 88) + (a > 0.5 ? 260 : 0), 620.0, 2120.0);
        if (in(t, 16, 18.2)) r = 600 + 1850 * std::sin((t - 16) / 2.2 * 3.14159);   // revving in neutral: amber/red range
    }
    rpm_ += (r - rpm_) * (1 - std::exp(-dt / (g ? 0.16 : 0.12)));

    // doors and requests
    double dw[4] = {};
    if (in(t, 11.5, 19)) dw[0] = 1;
    if (in(t, 12.6, 18.4)) dw[1] = 1;
    if (in(t, 48.5, 55)) dw[1] = 1;
    if (in(t, 49.2, 54.5) && nd > 2) dw[2] = 1;
    if (in(t, 48.5, 53) && nd > 3) dw[3] = 1;
    if (in(t, 82, 86)) dw[0] = 1;
    bool open = false;
    for (int i = 0; i < nd; ++i) { door_[i] = std::clamp(door_[i] + (dw[i] > door_[i] ? dt : -dt) / 1.5, 0.0, 1.0); open |= door_[i] > 0.05; }

    // slow values
    if (eng) { eng_ += ((t > 60 ? 106.5 : 88) - eng_) * dt * (t > 60 ? 0.25 : 0.13); air_ = std::min(8.4, air_ + dt * 0.17); }
    cab_ += ((eng ? 21.5 : 11.5) - cab_) * dt * 0.05;
    if (in(t, 12.5, 18.5)) pax_ = (int)(17 * ramp(t, 12.5, 18.5));
    if (in(t, 49.5, 54)) pax_ = 17 - (int)(9 * ramp(t, 49.5, 54)) + (int)(4 * ramp(t, 51, 54));
    const double yaw = in(t, 30, 35) ? 8 : in(t, 62, 65) ? -9 : in(t, 26, 29) ? -2 : 0;
    h_ = std::fmod(h_ + yaw * dt * (v_ / 45) + 360, 360);
    const double hr = h_ * 3.14159265 / 180, m = v_ / 3.6 * dt * (rev ? -1 : 1);
    x_ += std::sin(hr) * m; y_ += std::cos(hr) * m; km_ += std::fabs(m) / 1000;
    const int stop = t < 24 ? 0 : t < 57 ? 1 : 2;     // active stop
    if (t < 24) dist_ = 0; else if (in(t, 24, 24.1)) dist_ = 262; else if (in(t, 57, 57.1)) dist_ = 105;
    if (q < 0) dist_ = std::max(0.0, dist_ - std::fabs(m));

    // traffic
    if (npc_.empty()) npc_ = {{1, -3.6, 92, -48, false, 4.6, true}, {2, 0, 34, 50, false, 4.7, true}, {3, -3.6, 160, -44, true, 12, true}, {4, 3.4, -14, 55, false, 4.3, true}, {5, -3.6, 210, -50, false, 4.4, true}, {6, 0, 62, 50, false, 5, true}, {7, 6.4, 40, 0, false, 4.5, true}, {8, 6.4, 47, 0, false, 4.2, true}};
    for (auto& n : npc_) {
        double nv = n.v;
        if (n.id == 2 || n.id == 6) nv = std::max(0.0, v_ + (n.s < (n.id == 2 ? 17 : 34) ? 6 : -1.5) * (v_ > 1 ? 1 : 0));
        n.s += (nv - v_) / 3.6 * dt;
        if (n.s < -45) n.s += 220; else if (n.s > 230) n.s -= 250;
    }

    // send packets at the real rates
    link.everHb = true; link.lastHbMs = now; if (T >= slowAt_) link.hbCount += 2; link.gameFps = 72; link.vehicle = "DEMO";
    link.glass = in(t, 40, 47) || in(t, 58, 61);
    link.look = 0;
    for (int i = 0; i < SRC_COUNT; ++i) { tel.link[i].count++; tel.link[i].lastMs = now; }
    if (T >= fastAt_) {
        fastAt_ = T + 0.04;
        Telemetry::Fast f;
        f.elec = elec; f.engOn = eng; f.evReady = 0;
        f.spd = std::round(v_ * 100) / 100 * (rev ? -1 : 1); f.rpm = (int)rpm_; f.thr = (int)(100 * std::clamp(a / 5.6, 0.0, 1.0)); f.brk = (int)(100 * std::clamp(-a / 9.0, 0.0, 1.0));
        if (in(t, 16, 17.4)) f.thr = 85;
        if (v_ < 0.1 && !in(t, 10, 21)) f.brk = drive || in(t, 47, 57) ? 24 : 0;
        f.nm = eng ? std::round(f.thr * 9.6 - (g && a < 0 ? 180 : 0) + 60) : 0; f.hp = (int)(std::max(0.0, f.nm) * f.rpm / 7127);
        f.turbo = sfmt("%d%%", (int)(f.thr * std::clamp(rpm_ / 1700, 0.0, 1.0))); f.boost = f.thr > 70;
        f.gear = rev ? "R" : g ? sfmt("D%d", g) : drive ? "D" : "N"; f.rev = rev;
        const bool blink = std::fmod(t, 0.68) < 0.34;
        f.bl = blink && (in(t, 21.5, 26) || in(t, 56.5, 60)); f.br = blink && in(t, 42.5, 47.5);
        f.hb = t < 21 || t > 79; f.sb = in(t, 47, 57); f.stop = in(t, 37.5, 50); f.open = open; f.over = v_ > 51;
        f.dist = dist_;
        f.doors.assign(door_, door_ + nd); f.dreq.assign(nd, 0);
        if (in(t, 37.5, 49)) { f.dreq[1] = 1; if (nd > 2 && t > 39.5) f.dreq[2] = 2; }
        tel.fast = f; ++tel.fastRev;
        tel.alert = {f.over ? 1 : 0, 0, 0, f.dist < 120 && v_ > 1, eng_ > 103, air_ < 6.5 && elec, 0, cab_ < 14 ? -2 : 0, 0, f.stop};
        auto& A = tel.adas; A.brain = 3; A.dist = 2;
        A.on = elec; A.mode = t < 50 ? 1 : 2; A.target = 1; A.dist = 2; A.asr = in(t, 24.4, 26.2);
        A.bl = in(q, 1, 3) ? 1 : in(q, 3, 6) ? 2 : 0;
        A.br = in(q, 7, 10) ? 2 : 0; A.tr = A.br;     // next to the rear part
        A.ldw = in(q, 11, 13.5) ? 3 : in(q, 14, 16) ? 4 : 2;
        A.lvl = in(q, 17, 18.7) ? 1 : in(q, 18.7, 20) ? 2 : in(q, 20, 22) ? 3 : 0;
        A.kind = A.lvl ? 1 : 0; A.act = in(q, 20, 22) ? 1 : in(q, 22, 24.5) ? 3 : 0;
        A.dir = A.lvl ? 14 : 0;
        A.ttc = A.lvl ? std::max(0.3, 2.4 - (q - 17) * 0.55) : NAN;
        tel.glosa = {};
        if (in(t, 26, 30)) tel.glosa = {1, (int)(190 - (t - 26) * 14), (int)(12 - (t - 26)), 0};
        else if (q < 0 && in(t, 34, 38)) tel.glosa = {3, (int)(160 - (t - 34) * 12), 14, 42};
        else if (in(t, 38, 41)) tel.glosa = {4, (int)(110 - (t - 38) * 11), (int)(9 - (t - 38)), 0};
        auto& b = tel.ibis;
        b = {};
        b.veh = true; b.login = true; b.duty = true; b.device = "Krauth / IVU"; b.primary = "\u015eof\u00f6r No: 21052   |   PIN: 15067";
        b.hat = "10"; b.line = "10"; b.rota = "01"; b.ziel = "101"; b.umlauf = "1003"; b.from = "Hauptbahnhof"; b.to = "Herschelstra\u00dfe"; b.q = "EXACT";
        b.vis = in(t, 62.5, 66.5) ? "manual" : t < 24 ? "auto_spawn" : "hidden";
    }
    if (T >= slowAt_) {
        slowAt_ = T + 0.5;
        Telemetry::Slow s;
        s.veh = true; s.hud = true; s.duty = true; s.line = "10"; s.maxRpm = 2250;
        s.atStop = stop == 0 ? in(t, 0, 24) : in(t, 47, 57);
        s.passed = stop; s.total = 25; s.left = 25 - stop;
        static const char* role[] = {"prev", "curr", "next1", "next2", "next3"};
        for (int i = stop ? 0 : 1; i < 5; ++i) { const int k = stop - 1 + i; if (k < 6) s.chain.push_back({names[k], role[i]}); }
        s.pax = pax_; s.cap = 104; s.fuel = 73; s.air = air_; s.eng = eng_; s.cabin = cab_; s.outT = 6.5 - t * 0.055; s.hvac = cab_ < 17 ? "Is\u0131tma" : "Klima"; s.hv = cab_ < 17 ? "heat" : "cool";
        s.delay = t < 24 ? t - 20 : 20 + (t - 24) * 3.4; s.km = km_; s.lim = t > 21 ? (t > 57 ? 30 : 50) : NAN;
        s.low = t > 10; s.park = in(t, 3, 10); s.salon = in(t, 4, 30); s.high = in(t, 31, 34); s.fog = in(t, 60, 70);
        const int c = 45150 + (int)t; s.clock = sfmt("%02d:%02d:%02d", c / 3600, c / 60 % 60, c % 60); s.sys = "21:47";
        tel.slow = s;
    }
    // radio: card first, speech 1 s later (the second one overlaps the collision warning)
    {
        static const Card c1{1, 9, 9, "INFO", "transfer", "CONNECTION", "Connection: line 5 will be at Rathausplatz in ~40 s", 100};
        static const Card c2{2, 9, 9, "WARN", "traffic", "TRAFFIC JAM", "Slow traffic ahead \u00b7 avg 12 km/h in ~320 m (7 vehicles)", 200};
        static const Card c3{3, 9, 9, "CRIT", "health", "BRAKE AIR LOW", "Brake air pressure 5.2 bar \u00b7 Wait for the compressor", 300};   // while the briefing is open
        const bool late = in(t, 63, 67.5);
        const int k = late ? 3 : q < 8 ? 0 : q < 15.5 ? 1 : q < 27 ? 2 : 0;
        if (k != cards_) { cards_ = k; tel.radio.tts = true; tel.radio.cards.clear(); if (k == 2) tel.radio.cards.push_back(c2); if (k == 3) tel.radio.cards.push_back(c3); else if (k) tel.radio.cards.push_back(c1); ++tel.radioRev; }
        audio = {};
        audio.known = audio.ok = audio.tts = true;
        audio.playing = in(q, 9, 15) || in(q, 16.2, 25.5) || in(t, 63.6, 67.5);
        audio.feedTs = late || t > 67 ? 301 : q < 9 ? 0 : q < 16.2 ? 101 : 201;
    }
    if (T >= egoAt_) { egoAt_ = T + 0.1; tel.ego.x = x_; tel.ego.y = y_; tel.ego.hdg = h_; ++tel.egoRev; }
    if (T >= carAt_) {
        carAt_ = T + 0.2;
        tel.cars.clear();
        for (auto& n : npc_) {
            Car c;
            c.id = n.id; c.h = std::fmod(h_ + (n.v < 0 ? 180 : 0), 360); c.v = n.id == 2 || n.id == 6 ? v_ : std::fabs(n.v); c.l = n.l; c.w = n.bus ? 2.55 : 1.85;
            c.kind = n.bus ? "timetable_bus" : "car"; c.brake = (n.id == 2 || n.id == 6) && a < -1;
            c.x = x_ + std::cos(hr) * n.lane + std::sin(hr) * n.s; c.y = y_ - std::sin(hr) * n.lane + std::cos(hr) * n.s;
            tel.cars.push_back(c);
        }
        ++tel.carsRev;
    }
}

// virtual drive on a real map
Ride::Ride(omsi::NavWorld w, double from, double wrong) : w_(std::move(w)), path_(w_.route), s_(from) {
    if (!(wrong > 0)) return;
    const omsi::Route& b = *w_.route;
    const omsi::RoadGraph g(w_.map);
    for (double at = from + wrong; at < b.length() - 200; at += 25) {   // first place where we can leave the route
        const omsi::Pt p = b.pos(at);
        const auto a = g.wander(b, p.x, p.y, b.heading(at), 130);
        if (!a) continue;
        double d; const double s0 = a->nearest(p.x, p.y, 0, 200, d), e = a->length() - 6;
        const omsi::Pt q = a->pos(e);
        b.nearest(q.x, q.y, 0, b.length(), d);
        if (d < 30) continue;
        int n = 0;
        for (auto& s : b.stops) n += s.s < at;
        const auto c = g.detour(b, q.x, q.y, a->heading(e), n);
        if (!c) continue;
        g_log.line("drive: wrong road at %.0f m, back after %.0f m", at, c->joinAt - c->startS);
        plan_ = {{at, a}, {s0, nullptr}, {e, c}, {c->startS, nullptr}};
        return;
    }
}

// drive one step
void Ride::step(double T, unsigned long long now, Telemetry& tel, LinkState& link, AudioState& audio) {
    if (leg_ + 1 < plan_.size() && s_ >= plan_[leg_].first) {
        path_ = plan_[leg_].second; const double was = s_; s_ = plan_[leg_ + 1].first; leg_ += 2;
        for (auto& n : npc_) n.s += s_ - was;
        passed0_ += stop_; stop_ = 0;
        if (leg_ >= plan_.size()) passed0_ = w_.route->stops.size() - path_->stops.size();
    }
    const bool stray = leg_ == 2 && plan_.size() > 2;          // wrong road: no stops
    const omsi::Route& r = *path_;
    const double dt = last_ < 0 ? 0 : std::clamp(T - last_, 0.0, 0.1), len = r.length();
    const bool first = last_ < 0;
    last_ = T;
    if (first) while (stop_ < r.stops.size() && r.stops[stop_].s < s_ - 5) ++stop_;
    // 50 km/h, slows down for bends, stops and the end
    double want = 50 / 3.6;
    for (double d = 0; d < 70; d += 5) {
        const double a = std::remainder(r.heading(std::min(len, s_ + d + 8)) - r.heading(std::min(len, s_ + d)), 6.283185307) / 8, lim = std::sqrt(1.3 / std::max(std::fabs(a), 1e-3));
        want = std::min(want, std::sqrt(std::max(4.0, lim * lim) + 2 * 1.1 * d));
    }
    if (stray) want = std::min(want, 8.0);
    const double target = stop_ < r.stops.size() ? r.stops[stop_].s : len, gap = target - s_;
    want = std::min(want, std::sqrt(std::max(0.0, 2 * 1.0 * (gap - 0.4))));
    at_ = gap < 1.5 && v_ < 0.5;
    if (at_) { want = 0; wait_ += dt; if (wait_ > 4) { wait_ = 0; at_ = false; ++stop_; if (target > len - 5) done_ = true; } }
    if (T < 1 || done_) want = 0;
    const double a = std::clamp((want - v_) * 2, -2.4, 1.3);
    v_ = std::max(0.0, v_ + a * dt);
    s_ = std::min(len, s_ + v_ * dt);
    const omsi::Pt p = r.pos(s_);
    // body direction averaged over the wheelbase
    const omsi::Pt b = r.pos(std::max(0.0, s_ - 5)), c = r.pos(std::min(len, s_ + 2));
    const double h = std::fmod(std::atan2(c.x - b.x, c.y - b.y) * 57.29577951 + 360, 360);

    if (npc_.empty()) for (int i = 0; i < 14; ++i) npc_.push_back({s_ + 45 + i * 70.0, i % 2 ? -3.4 : 0.0, i % 2 ? 11.0 : 12.0, i % 2 == 1, i % 5 == 3});
    for (auto& n : npc_) {
        n.s += (n.rev ? -n.v : std::min(n.v, n.s - s_ < 22 ? v_ * 0.9 : n.v)) * dt;
        if (n.s < s_ - 40) n.s = s_ + 420; else if (n.s > s_ + 460) n.s = s_ + 30;
    }
    for (int i = 0; i < SRC_COUNT; ++i) { tel.link[i].count++; tel.link[i].lastMs = now; }
    link.everHb = true; link.lastHbMs = now; ++link.hbCount; link.gameFps = 72; link.vehicle = "DRIVE";
    audio = {}; audio.known = true;
    const double kmh = v_ * 3.6;
    if (T >= fastAt_) {
        fastAt_ = T + 0.04;
        Telemetry::Fast f;
        f.elec = f.engOn = 1; f.evReady = 0; f.spd = std::round(kmh * 100) / 100;
        const int g = kmh < 1 ? 0 : std::min(6, 1 + (int)(kmh / 11));
        f.gear = g ? sfmt("D%d", g) : "D"; f.rpm = g ? (int)(900 + std::fmod(kmh, 11) * 75) : 600; f.thr = (int)std::clamp(a * 60, 0.0, 100.0); f.brk = (int)std::clamp(-a * 35, 0.0, 100.0);
        f.nm = f.thr * 9; f.hp = (int)(f.nm * f.rpm / 7127); f.turbo = sfmt("%d%%", f.thr); f.sb = at_; f.open = at_;
        f.dist = std::max(0.0, gap); f.doors = {at_ ? 1.0 : 0, at_ ? 1.0 : 0, 0}; f.dreq = {0, 0, 0};
        for (auto& t : r.turns) if (t.end > s_ && t.s - s_ < 45) { const bool on = std::fmod(T, 0.68) < 0.34; (t.angle < 0 ? f.bl : f.br) = on; break; }
        tel.fast = f; ++tel.fastRev;
        tel.alert = {}; tel.alert.appr = gap < 120 && v_ > 1;
        tel.adas = {}; tel.adas.on = true; tel.adas.brain = 3; tel.adas.dist = 2;
        tel.ibis = {}; tel.ibis.veh = tel.ibis.login = tel.ibis.duty = true; tel.ibis.vis = "hidden"; tel.ibis.trip = r.key;
        tel.ibis.from = w_.route->stops.empty() ? "" : w_.route->stops.front().name; tel.ibis.to = w_.route->stops.empty() ? "" : w_.route->stops.back().name;
    }
    if (T >= slowAt_) {
        slowAt_ = T + 0.5;
        Telemetry::Slow s;
        s.veh = s.hud = s.duty = true; s.maxRpm = 2250; s.atStop = at_; s.passed = (int)(passed0_ + stop_); s.total = (int)w_.route->stops.size(); s.left = s.total - s.passed; s.done = done_;
        static const char* role[] = {"prev", "curr", "next1", "next2", "next3"};
        for (int i = 0; i < 5; ++i) { const int k = s.passed - 1 + i; if (k >= 0 && k < s.total) s.chain.push_back({w_.route->stops[k].name, role[i]}); }
        s.pax = 24; s.cap = 104; s.fuel = 73; s.air = 8.2; s.eng = 88; s.cabin = 21.4; s.outT = 12; s.hvac = "Klima"; s.hv = "cool"; s.delay = 12; s.lim = 50; s.low = true;
        const int c = 45150 + (int)T; s.clock = sfmt("%02d:%02d:%02d", c / 3600, c / 60 % 60, c % 60); s.sys = "21:47";
        tel.slow = s;
    }
    if (T >= egoAt_) { egoAt_ = T + 0.1; tel.ego.x = p.x; tel.ego.y = p.y; tel.ego.hdg = h; ++tel.egoRev; }
    if (T >= carAt_) {
        carAt_ = T + 0.2;
        tel.cars.clear();
        for (size_t i = 0; i < npc_.size(); ++i) {
            const auto& n = npc_[i];
            if (n.s < 0 || n.s > len) continue;
            const omsi::Pt q = r.pos(n.s); const double q0 = r.heading(n.s);
            Car k;
            k.id = 100 + (int)i; k.x = q.x + std::cos(q0) * n.off; k.y = q.y - std::sin(q0) * n.off; k.h = std::fmod(q0 * 57.29577951 + (n.rev ? 540 : 360), 360); k.v = n.v * 3.6;
            k.w = n.bus ? 2.5 : 1.85; k.l = n.bus ? 12 : 4.5; k.kind = n.bus ? "timetable_bus" : "car";
            tel.cars.push_back(k);
        }
        ++tel.carsRev;
    }
}
