#include "telemetry.h"
#include <cstdarg>
#include <cstdio>
#include <algorithm>

const char* const kSrcName[SRC_COUNT] = {"mh", "adas", "ibis", "disp", "ctl"};

// printf to string
std::string sfmt(const char* f, ...) {
    char b[600];
    va_list a;
    va_start(a, f);
    vsnprintf(b, sizeof b, f, a);
    va_end(a);
    return b;
}

void Telemetry::readSign(const Json& j, unsigned long long nowMs) {
    sign = {j.i("on") != 0, j.i("good") != 0, j.i("close") != 0, std::clamp(j.i("level", 3), 1, 3), std::clamp(j.i("dir"), -1, 1), j.n("m", 100), j.n("sun", NAN), j.s("title"), j.s("dist"), j.s("text"), nowMs};
}

// put one packet into the typed state
int Telemetry::apply(const Json& j, unsigned long long nowMs) {
    const std::string src = j.s("src"), t = j.s("t");
    int k = -1;
    for (int i = 0; i < SRC_COUNT; ++i) if (src == kSrcName[i]) k = i;
    if (k < 0 || j.n("v") != 1 || t.empty() || !j.has("seq")) { ++bad; return -1; }

    Link& L = link[k];
    const long long q = (long long)j.n("seq");
    // seq went back: plugin was reloaded, not a loss
    if (L.seq >= 0 && q > L.seq + 1) L.lost += (unsigned)(q - L.seq - 1);
    L.seq = q;
    L.lastMs = nowMs;
    ++L.count;

    if (k == SRC_MH && t == "fast") {
        Fast f;
        f.spd = j.n("spd"); f.dist = j.n("dist", NAN); f.nm = j.n("nm", NAN);
        f.gear = j.s("gear"); f.turbo = j.s("turbo");
        f.rpm = j.i("rpm"); f.hp = j.i("hp"); f.thr = j.i("thr"); f.brk = j.i("brk");
        f.rev = j.b("rev"); f.bl = j.b("bl"); f.br = j.b("br"); f.hz = j.b("hz"); f.hb = j.b("hb"); f.sb = j.b("sb");
        f.stop = j.b("stop"); f.open = j.b("open"); f.boost = j.b("boost"); f.over = j.b("over");
        f.elec = j.has("elec") ? j.b("elec") : -1; f.engOn = j.has("eng_on") ? j.b("eng_on") : -1; f.evReady = j.has("ev_ready") ? j.b("ev_ready") : -1;
        for (auto& d : j.a("doors")) f.doors.push_back(d.num);
        for (auto& d : j.a("dreq"))  f.dreq.push_back((int)d.num);
        f.dreq.resize(f.doors.size());
        fast = std::move(f);
        ++fastRev;
    } else if (k == SRC_MH && t == "slow") {
        Slow s;
        s.veh = j.b("veh"); s.hud = j.b("hud"); s.duty = j.b("duty"); s.done = j.b("done"); s.atStop = j.b("at_stop");
        s.ev = j.b("ev"); s.ready = j.b("ready");
        s.park = j.b("park"); s.low = j.b("low"); s.high = j.b("high"); s.fog = j.b("fog"); s.salon = j.b("salon");
        s.file = j.s("file"); s.line = j.s("line"); s.dest = j.s("dest"); s.hvac = j.s("hvac"); s.hv = j.s("hv");
        if (!j.has("hv")) s.hv = s.hvac.find("Klima") != std::string::npos ? "cool" : s.hvac.find("Is\u0131t") != std::string::npos ? "heat" : "";   // old recordings
        s.clock = j.s("clock"); s.sys = j.s("sys");
        for (auto& c : j.a("chain")) s.chain.push_back({c.s("n"), c.s("r")});
        s.passed = j.i("passed"); s.total = j.i("total"); s.left = j.i("left");
        s.tickets = j.i("tickets"); s.early = j.i("early"); s.late = j.i("late");
        s.pax = j.i("pax", -1); s.cap = j.i("cap", -1); s.fuel = j.i("fuel", -1); s.maxRpm = j.i("max_rpm");
        s.delay = j.n("delay", NAN); s.air = j.n("air", NAN); s.eng = j.n("eng", NAN); s.cabin = j.n("cabin", NAN);
        s.outT = j.n("out_t", NAN); if (!(s.outT > -70 && s.outT < 70)) s.outT = NAN;
        s.km = j.n("km"); s.lim = j.n("lim", NAN);
        slow = std::move(s);
    } else if (k == SRC_MH && t == "alert") {
        alert = {j.i("radar"), j.i("door"), j.i("ww"), j.i("appr"), j.i("eng"), j.i("air"), j.i("turbo"), j.i("cabin"), j.i("fuel"), j.i("stop")};
    } else if (k == SRC_ADAS && t == "state") {
        Adas a;
        a.on = j.b("on"); a.asr = j.b("asr"); a.ar = j.b("ar");
        a.lvl = j.i("lvl"); a.kind = j.i("kind"); a.act = j.i("act");
        a.mode = j.i("mode", 1); a.target = j.i("target", 1); a.dist = j.i("dist", 1); a.brain = j.i("brain");
        a.bl = j.i("bl"); a.br = j.i("br"); a.tl = j.i("tl"); a.tr = j.i("tr"); a.ldw = j.i("ldw"); a.comf = j.i("comf"); a.art = j.i("art", -1); a.dir = std::clamp(j.i("dir"), -90, 90);
        a.ttc = j.n("ttc", NAN); a.g = j.n("g", NAN);
        adas = a;
    } else if (k == SRC_ADAS && t == "glosa") {
        glosa = {j.i("code"), j.i("dist"), j.i("sec", -1), j.i("vrec")};
    } else if (k == SRC_IBIS && t == "brief") {
        Ibis b;
        b.veh = j.b("veh"); b.login = j.b("login"); b.duty = j.b("duty"); b.search = j.b("search");
        b.vis = j.s("vis"); b.bus = j.s("bus"); b.device = j.s("device"); b.kind = j.s("kind"); b.primary = j.s("primary"); b.note = j.s("note");
        b.line = j.s("line"); b.tour = j.s("tour"); b.trip = j.s("trip"); b.hof = j.s("hof"); b.q = j.s("q");
        b.hat = j.s("hat"); b.rota = j.s("rota"); b.ziel = j.s("ziel"); b.umlauf = j.s("umlauf");
        b.from = j.s("from"); b.to = j.s("to"); b.alt = j.s("alt"); b.hint = j.s("hint");
        ibis = std::move(b);
    } else if (k == SRC_DISP && t == "ego") {
        Ego e;
        e.x = j.n("x", NAN); e.y = j.n("y", NAN); e.z = j.n("z"); e.hdg = j.n("hdg"); e.steer = j.n("steer");
        e.kj = j.n("kj"); e.crashes = j.i("crashes");
        for (auto& a : j.a("artic")) e.artic.push_back(a.num);
        ego = std::move(e);
        ++egoRev;
    } else if (k == SRC_DISP && t == "traffic") {
        // list in parts: keep the old one until all parts are here
        const long long n = (long long)j.n("n");
        if (n != carSeq_) { carSeq_ = n; carGot_ = 0; carBuf_.clear(); }
        for (auto& i : j.a("items")) {
            Car c;
            c.id = (long long)i.n("id"); c.x = i.n("x"); c.y = i.n("y"); c.h = i.n("h"); c.v = i.n("v");
            c.w = i.n("w"); c.l = i.n("l"); c.kind = i.s("k"); c.brake = i.b("b");
            carBuf_.push_back(std::move(c));
        }
        if (++carGot_ >= j.i("total", 1)) { cars.swap(carBuf_); ++carsRev; carBuf_.clear(); carGot_ = 0; carSeq_ = -1; }
    } else if (k == SRC_DISP && t == "radio") {
        Radio r;
        r.muted = j.b("muted"); r.tts = j.b("tts");
        for (auto& c : j.a("cards"))
            r.cards.push_back({c.n("id"), c.n("ttl"), c.n("rem"), c.s("level"), c.s("cat"), c.s("title"), c.s("msg"), c.n("ts")});
        radio = std::move(r);
        ++radioRev;
    } else if (k == SRC_CTL && t == "world") {
        World w;
        w.map = j.s("map"); w.date = j.i("date"); w.tile = j.n("tile"); w.bus = j.s("bus"); w.rev = world.rev + 1;
        world = std::move(w);
    } else if (k == SRC_CTL && t == "trip") {
        Trip w;
        w.name = j.s("name"); w.track = j.s("track"); w.reverse = j.b("rev"); w.rev = trip.rev + 1;
        for (auto& s : j.a("stops")) if (s.arr.size() >= 3) w.stops.push_back({(int)s.arr[0].num, s.arr[1].num, s.arr[2].num});
        trip = std::move(w);
    } else if (k != SRC_CTL && t != "hud") {
        ++bad;
    }
    return k;
}

// ---- verify: write the packet values like the old hud does and look for them in its texts ----
static bool starts(const std::string& s, const std::string& p) { return s.compare(0, p.size(), p) == 0; }
static int  rnd(double v) { return (int)std::floor(v + 0.5); }

// index of a text on screen
int Verify::at(const std::string& s, int from) const {
    for (size_t i = (size_t)from; i < x_.size(); ++i) if (x_[i] == s) return (int)i;
    return -1;
}
// count one check
void Verify::check(const char* field, bool ok, const std::string& want) {
    auto& f = fields[field];
    ++checks; ++f.first;
    if (ok) return;
    ++diffs;
    if (++f.second > 5 || !news_) return;             // max 5 lines per field
    std::string all;
    for (auto& s : x_) { all += all.empty() ? "" : " | "; all += s; }
    news_->push_back(std::string("DOGRULAMA FARKI ") + field + ": paket \"" + want + "\", ekranda: " + all.substr(0, 420));
}
void Verify::has(const char* field, const std::string& want) { check(field, at(want) >= 0, want); }

// compare when a "hud" packet comes
void Verify::onPacket(const Telemetry& t, int src, const Json& j, std::vector<std::string>& news) {
    if (src < 0 || src == SRC_CTL) return;
    const std::string ty = j.s("t");
    const long long q = t.link[src].seq;
    if (ty != "hud") {
        if (ty == "fast" || ty == "state" || ty == "brief" || ty == "radio") need_[src] = q;
        return;
    }
    // a packet was lost in between: skip, it would be misleading
    const bool lost = t.link[src].lost != lostAt_[src];
    lostAt_[src] = t.link[src].lost;
    if (lost || need_[src] != q - 1) { ++skipped; return; }
    x_.clear(); c_.clear();
    for (auto& s : j.a("x")) x_.push_back(s.str);
    for (auto& s : j.a("c")) c_.push_back(s.str);
    c_.resize(x_.size());
    news_ = &news;
    if (src == SRC_MH) mh(t); else if (src == SRC_ADAS) adas(t); else if (src == SRC_IBIS) ibis(t); else radio(t);
    news_ = nullptr;
}

// check motor_hud
void Verify::mh(const Telemetry& t) {
    const auto& f = t.fast; const auto& s = t.slow;
    // fast values
    has("mh.rpm", s.ready && f.rpm < 1 ? "HAZIR" : sfmt("%d", f.rpm));
    has("mh.tork", std::isnan(f.nm) ? "-- Nm" : sfmt("%d Nm", rnd(f.nm)));
    has("mh.guc", sfmt("%d HP", f.hp));
    has("mh.gaz", sfmt("G %d%%", f.thr));
    has("mh.fren", sfmt("F %d%%", f.brk));
    if (!f.turbo.empty()) has("mh.turbo", f.turbo);
    // gear is right after the STOP badge, then P and H
    const int st = at("STOP");
    if (st < 2 || st + 3 >= (int)x_.size()) { check("mh.duzen", false, "STOP"); return; }
    check("mh.vites", x_[st + 1] == f.gear, f.gear);
    check("mh.el freni", (c_[st + 2] != "#FFFFFF30") == f.hb, f.hb ? "P yanik" : "P sonuk");
    check("mh.durak freni", (c_[st + 3] != "#FFFFFF30") == f.sb, f.sb ? "H yanik" : "H sonuk");
    check("mh.stop", (c_[st] != "#FFFFFF12") == f.stop, f.stop ? "STOP yanik" : "STOP sonuk");
    check("mh.sol sinyal", (c_[st - 2] != "#FFFFFF30") == f.bl, f.bl ? "yanik" : "sonuk");
    check("mh.sag sinyal", (c_[st - 1] != "#FFFFFF30") == f.br, f.br ? "yanik" : "sonuk");
    // lights: P L F S IC, doors 1..n come right before
    int p = -1;
    for (int i = st + 4; i + 4 < (int)x_.size(); ++i) if (x_[i] == "P" && x_[i + 1] == "L" && x_[i + 2] == "F") { p = i; break; }
    if (p < 0) { check("mh.duzen", false, "P L F S"); return; }
    const bool li[5] = {s.park, s.low, s.high, s.fog, s.salon};
    static const char* ln[5] = {"mh.park", "mh.kisa far", "mh.uzun far", "mh.sis", "mh.salon"};
    for (int i = 0; i < 5; ++i) check(ln[i], (c_[p + i] != "#FFFFFF38") == li[i], li[i] ? "yanik" : "sonuk");
    const int n = (int)f.doors.size();
    bool cnt = p - n > st && (n == 0 || x_[p - n] == "1") && x_[p - 1] == (n ? sfmt("%d", n) : x_[p - 1]);
    check("mh.kapi sayisi", cnt, sfmt("%d kapi", n));
    for (int i = 0; cnt && i < n; ++i) {
        const std::string& c = c_[p - n + i];
        if (std::fabs(f.doors[i] - 0.05) < 0.006) continue;   // packet has 2 decimals, unclear right at the limit
        const char* want = f.doors[i] > 0.05 ? "acik" : f.dreq[i] == 2 ? "#0284C7" : f.dreq[i] == 1 ? "#F59E0B" : "#FFFFFF10";
        bool idle = c == "#FFFFFF10" || c == "#0284C7" || c == "#F59E0B";
        check("mh.kapi durumu", f.doors[i] > 0.05 ? !idle : c == want, sfmt("kapi %d: %s", i + 1, want));
    }
    // slow values
    if (s.fuel >= 0) { has("mh.yakit", sfmt("%d%%", s.fuel)); check("mh.yakit 0-100", s.fuel <= 100, sfmt("%d", s.fuel)); }
    if (!std::isnan(s.air)) has("mh.hava", sfmt("%.1f bar", s.air));
    if (!std::isnan(s.eng)) has("mh.motor isisi", sfmt("%d\u00b0C", rnd(s.eng)));
    has("mh.kabin", std::isnan(s.cabin) ? "--.-\u00b0C" : sfmt("%.1f\u00b0C", s.cabin));
    if (!s.hvac.empty()) has("mh.klima", s.hvac);
    has("mh.bilet", sfmt("%d", s.tickets));
    has("mh.erken/gec", sfmt("%d/%d", s.early, s.late));
    has("mh.km", sfmt("%.2fkm", s.km));
    if (s.pax >= 0) has("mh.yolcu", s.cap > 0 ? sfmt("%d/%d", s.pax, s.cap) : sfmt("%d", s.pax));
    if (!s.clock.empty()) has("mh.saat", s.clock);
    if (!s.sys.empty()) has("mh.sistem saati", "SYS " + s.sys);
    if (s.lim > 0) {
        const double sp = std::fabs(f.spd);               // packet has 2 decimals, at 49.5 both texts are fine
        const std::string lo = sfmt("RADAR %d/%d", rnd(sp - 0.006), rnd(s.lim)), hi = sfmt("RADAR %d/%d", rnd(sp + 0.006), rnd(s.lim));
        if (f.over) check("mh.hiz siniri", at(lo) >= 0 || at(hi) >= 0, hi);
        else has("mh.hiz siniri", sfmt("%d", rnd(s.lim)));
    }
    if (!std::isnan(s.delay)) {
        const int a = rnd(std::fabs(s.delay));
        has("mh.rotar", sfmt("%s%d:%02d", a == 0 ? "" : s.delay < 0 ? "\u2212" : "+", a / 60, a % 60));
    }
    if (s.duty) {
        if (!s.line.empty()) has("mh.hat", s.line);
        if (s.total > 0) has("mh.durak sayaci", s.done ? sfmt("%d/%d", s.total, s.total) : sfmt("%d/%d \u00b7 Kalan %d", s.passed, s.total, s.left));
        for (auto& c : s.chain) {
            bool ok = false;                          // the hud shortens names with ".." and adds " · 120m" when close
            for (auto& x : x_) {
                std::string b = x.substr(0, x.find(" \u00b7 "));
                if (b == c.name || x == c.name) ok = true;
                else if (b.size() > 2 && b.compare(b.size() - 2, 2, "..") == 0 && starts(c.name, b.substr(0, b.size() - 2))) ok = true;
            }
            check("mh.durak adi", ok || s.done, c.name);
        }
    }
    check("mh.yanlis yon", (at("YANLI\u015e Y\u00d6N") >= 0) == (t.alert.ww != 0), t.alert.ww ? "uyari var" : "uyari yok");
}

// check aegis_adas
void Verify::adas(const Telemetry& t) {
    const auto& a = t.adas; const auto& g = t.glosa;
    static const char* md[] = {"", "TAM", "UYARI", "OFF"};
    static const char* tg[] = {"", "HEPS\u0130", "YAYA", "ARA\u00c7"};
    static const char* ds[] = {"", "UZAK", "NORM", "YAKIN", "SON"};
    if (a.act == 3) has("adas.aeb", "AEB DUR");
    else if (a.lvl == 3) has("adas.aeb", sfmt("%s %.1fs", a.act ? "AEB FREN" : a.kind == 2 ? "YAYA!" : "AC\u0130L!", a.ttc));
    else if (a.lvl == 2) has("adas.aeb", sfmt("%s %.1fs", a.act ? "AEB" : "FCW", a.ttc));
    else if (a.lvl == 1) has("adas.aeb", sfmt("%s %.1fs", a.kind == 2 ? "YAYA" : "FCW", a.ttc));
    else if (a.mode >= 1 && a.mode <= 3 && a.target >= 1 && a.target <= 3 && a.dist >= 1 && a.dist <= 4) {
        has("adas.mod", md[a.mode]);
        if (a.mode != 3) has("adas.profil", std::string(tg[a.target]) + "\u00b7" + ds[a.dist]);
    } else check("adas.mod", false, "gecersiz mod");
    const int L = a.bl == 2 ? 2 : a.ldw == 3 ? 1 : 0, R = a.br == 2 ? 2 : a.ldw == 4 ? 1 : 0;
    has("adas.sol", L == 2 ? "\u25c0 SOL!" : L == 1 ? "\u25c0 \u015eER\u0130T" : "SOL");
    has("adas.sag", R == 2 ? "SA\u011e! \u25b6" : R == 1 ? "\u015eER\u0130T \u25b6" : "SA\u011e");
    has("adas.ldw", a.ldw == 1 ? "LDW STBY" : a.ldw == 3 ? "\u25c0 \u015eER\u0130T" : a.ldw == 4 ? "\u015eER\u0130T \u25b6" : "LDW");
    std::string gl = "--";
    if (g.code == 1 || g.code == 4) gl = g.sec >= 0 ? sfmt("%dm \u00b7 %ds", g.dist, g.sec) : sfmt("%dm", g.dist);
    else if (g.code == 2) gl = g.sec >= 0 ? sfmt("S\u00dcZ\u00dcL %dm\u00b7%ds", g.dist, g.sec) : sfmt("S\u00dcZ\u00dcL %dm", g.dist);
    else if (g.code == 3) gl = g.vrec > 0 ? sfmt("S\u00dcZ\u00dcL ~%d", g.vrec) : sfmt("S\u00dcZ\u00dcL %dm", g.dist);
    has("adas.glosa", gl);
    if (a.ar) has("adas.koruk", a.art >= 0 ? sfmt("AR %d\u00b0", a.art) : "AR");
    check("adas.asr", (at("ASR") >= 0) == a.asr, a.asr ? "ASR var" : "ASR yok");
    if (a.comf > 0) has("adas.konfor", sfmt("%s %.2fG", a.comf == 1 ? "FREN" : a.comf == 2 ? "V\u0130RAJ" : "SARS", a.g));
}

// check aegis_ibis
void Verify::ibis(const Telemetry& t) {
    const auto& b = t.ibis;
    const bool trip = b.vis == "auto_trip";
    if (!trip) { has("ibis.giris", b.primary); has("ibis.cihaz", b.device); }
    else if (b.login) has("ibis.giris", "Cihaz (" + b.device + "): " + b.primary);
    if (!b.duty) { has("ibis.sefer", "Aktif sefer yok"); return; }
    if (b.search && b.q.empty()) { has("ibis.durum", "ARANIYOR..."); return; }
    if (b.q.empty()) return;
    has("ibis.durum", b.search ? "ARANIYOR..." : b.q == "EXACT" ? "TAM E\u015eLE\u015eME" : b.q == "NEAR" ? "YAKIN E\u015eLE\u015eME"
                    : b.q == "ZIEL_ONLY" ? "SADECE Z\u0130EL" : "HOF E\u015eLE\u015eMED\u0130");
    has("ibis.hat", "HAT: " + b.hat);
    has("ibis.rota", "ROTA: " + b.rota);
    has("ibis.ziel", "Z\u0130EL: " + b.ziel);
    if (!b.umlauf.empty()) has("ibis.umlauf", "Umlauf " + b.umlauf);
    if (!b.alt.empty()) has("ibis.alternatif", "Alt: " + b.alt);
}

// check the radio cards
void Verify::radio(const Telemetry& t) {
    for (auto& c : t.radio.cards) {
        has("telsiz.baslik", c.title);
        has("telsiz.mesaj", c.msg);
        has("telsiz.sure", sfmt("%ds", std::max(1, rnd(c.rem))));
    }
}
