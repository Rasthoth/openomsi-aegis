// udp format (PLAN.md part 4): typed packets of the 4 plugins. invalid number = NAN
#pragma once
#include "json.h"
#include <cmath>
#include <map>

enum Src { SRC_MH, SRC_ADAS, SRC_IBIS, SRC_DISP, SRC_CTL, SRC_COUNT };
extern const char* const kSrcName[SRC_COUNT];

struct StopItem { std::string name, role; };          // role: prev, curr, next1..
struct Car { long long id = 0; double x = 0, y = 0, h = 0, v = 0, w = 0, l = 0; std::string kind; bool brake = false; };
struct Card { double id = 0, ttl = 0, rem = 0; std::string level, cat, title, msg; double ts = 0; };   // ts: send time of the server

// latest data of all plugins
struct Telemetry {
    struct Fast {
        double spd = 0, dist = NAN, nm = NAN;
        std::string gear, turbo;
        int  rpm = 0, hp = 0, thr = 0, brk = 0;
        bool rev = false, bl = false, br = false, hz = false, hb = false, sb = false, stop = false, open = false, boost = false, over = false;
        int  elec = -1, engOn = -1, evReady = -1;    // -1: not in the packet (old recordings)
        std::vector<double> doors;
        std::vector<int> dreq;                        // 0 none, 1 exit, 2 stroller/wheelchair
    } fast;
    struct Slow {
        bool veh = false, hud = false, duty = false, done = false, atStop = false, ev = false, ready = false;
        bool park = false, low = false, high = false, fog = false, salon = false;
        std::string file, line, dest, hvac, hv, clock, sys;   // hv: "cool", "heat" or empty
        std::vector<StopItem> chain;
        int  passed = 0, total = 0, left = 0, tickets = 0, early = 0, late = 0, pax = -1, cap = -1, fuel = -1, maxRpm = 0;
        double delay = NAN, air = NAN, eng = NAN, cabin = NAN, outT = NAN, km = 0, lim = NAN;
    } slow;
    struct Alert { int radar = 0, door = 0, ww = 0, appr = 0, eng = 0, air = 0, turbo = 0, cabin = 0, fuel = 0, stop = 0; } alert;
    struct Adas {
        bool on = false, asr = false, ar = false;
        int  lvl = 0, kind = 0, act = 0, mode = 1, target = 1, dist = 1, brain = 0, bl = 0, br = 0, tl = 0, tr = 0, ldw = 0, comf = 0, art = -1, dir = 0;   // dir: where the danger is, degrees, left is minus. tl/tr: next to the rear part
        double ttc = NAN, g = NAN;
    } adas;
    struct Glosa { int code = 0, dist = 0, sec = -1, vrec = 0; } glosa;
    struct Ibis {
        bool veh = false, login = false, duty = false, search = false;
        std::string vis, bus, device, kind, primary, note, line, tour, trip, hof, q, hat, rota, ziel, umlauf, from, to, alt, hint;
    } ibis;
    struct Ego { double x = NAN, y = NAN, z = 0, hdg = 0, steer = 0, kj = 0; int crashes = 0; std::vector<double> artic; } ego;
    struct Radio { bool muted = false, tts = false; std::vector<Card> cards; } radio;
    // map and trip told by the game, feeds the map engine
    struct World { std::string map; int date = 0; double tile = 0; std::string bus; unsigned rev = 0; } world;
    struct Trip { std::string name, track; bool reverse = false; struct Stop { int id = 0; double x = NAN, y = NAN; }; std::vector<Stop> stops; unsigned rev = 0; } trip;
    // AEGIS Navi, told by aegis_navi.lua. style 0 Pist 1 Cizgi, pos 0..5 like reading: top left .. bottom right, day/night: hue (navi_colors.h), sun: height in degrees
    struct Navi { bool on = false; int style = 1, pos = 4, day = 0, night = 6, hide = 0; double size = 1, sun = NAN; unsigned long long ms = 0; } navi;
    // big warning of aegis_road.lua, the words come translated. level 1 red .. 3 yellow, dir: arrow -1 left 1 right, close: a plain arrow to the side
    struct Sign { bool on = false, good = false, close = false; int level = 3, dir = 0; double metres = 100, sun = NAN; std::string title, dist, text; unsigned long long ms = 0; } sign;
    void readSign(const Json& j, unsigned long long nowMs);
    std::vector<Car> cars;
    unsigned carsRev = 0, fastRev = 0, egoRev = 0, radioRev = 0;   // goes up with every new packet

    // counters per source
    struct Link { long long seq = -1; unsigned count = 0, lost = 0; unsigned long long lastMs = 0; } link[SRC_COUNT];
    unsigned bad = 0;                                 // broken or unknown packets

    // j: parsed envelope. returns the source, -1 if unknown
    int apply(const Json& j, unsigned long long nowMs);
private:
    long long carSeq_ = -1;
    int carGot_ = 0;
    std::vector<Car> carBuf_;
};

// compares values with the "hud" packet (texts on screen) of the same round
class Verify {
public:
    // call AFTER the packet went into Telemetry, new differences are added to news
    void onPacket(const Telemetry& t, int src, const Json& j, std::vector<std::string>& news);
    unsigned checks = 0, diffs = 0, skipped = 0;
    std::map<std::string, std::pair<unsigned, unsigned>> fields;   // field -> (checks, differences)
private:
    void mh(const Telemetry& t);
    void adas(const Telemetry& t);
    void ibis(const Telemetry& t);
    void radio(const Telemetry& t);
    void check(const char* field, bool ok, const std::string& want);
    void has(const char* field, const std::string& want);
    int  at(const std::string& s, int from = 0) const;
    std::vector<std::string> x_, c_;
    std::vector<std::string>* news_ = nullptr;
    long long need_[SRC_COUNT] = {-1, -1, -1, -1, -1};             // last data packet before the hud one
    unsigned lostAt_[SRC_COUNT] = {};
};
std::string sfmt(const char* f, ...) __attribute__((format(printf, 1, 2)));
