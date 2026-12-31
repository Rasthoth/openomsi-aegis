// AEGIS Navi: only the navigation, see through, in one of six places. told by aegis_navi.lua, drawn here because map, route and lights are already here
// two designs: Pist (runway lights, big) and Cizgi (one thin line, small)
#pragma once
#include "model.h"
#include "navi_colors.h"
#include "style.h"

struct NaviBox { float x, y, w, h; };                 // part of the screen, design units

// a point in front of the bus, metres relative to the bus: x east, y north
struct NaviPt { float x = 0, y = 0, d = 0, h = 0; bool brk = false; };       // d: along the way, h: heading (rad), brk: gap before it
struct NaviStop { float d = 0; std::string name; bool next = false; };
struct NaviMatrix { struct Dot { float x, y, r; }; std::vector<Dot> dot; float w = 0, cut = 0; std::string text; bool ok = false; };    // the sign of the bus as lamps

class Navi {
public:
    enum { PIST, CIZGI };
    enum { SPEED = 1, LIMIT = 2, LATE = 4, TURN = 8, STOP = 16, LIGHT = 32, CARS = 64 };         // parts the player can switch off, same order as in aegis_navi.lua
    void step(const CockpitFrame& f, const Telemetry::Navi& want, bool on);
    bool visible() const { return slide_ > 0.002f; }
    bool busy() const { return busy_; }
    float size() const { return size_; }
    float width() const { return U_; }
    NaviBox box() const;                              // where the window has to be, units of the screen (see place)
    NaviBox part() const;                             // what is really used of it at the moment
    void place(float U, float V) { U_ = U; V_ = V; }  // size of the screen in units
    void draw(Gfx& g, const CockpitFrame& f);         // called for both passes, in screen units
    void look(int style, int pos, float size) { style_ = style; pos_ = pos; size_ = size; }    // at once, for pictures
    bool whole = false;                               // for pictures: the window is the whole screen
    unsigned lamps = 0, lines = 0;                    // drawn in the last frame
private:
    struct Q { float x, y, z; };                      // on screen, z: units per metre
    // ---- navi.cpp
    void way(const CockpitFrame& f);
    void camera(float cx, float by, float yaw, float F, float rk);
    Q    at(float x, float y, float z = 0) const;     // metres relative to the bus -> screen
    bool front(float x, float y, float& v) const;     // in front of the camera
    NaviPt P(float d, float lat = 0) const;           // place on the way
    Q    on(float d, float lat = 0, float z = 0) const { const NaviPt p = P(d, lat); return at(p.x, p.y, z); }
    const NaviPal& tone(float d) const;               // the new colour comes down the road from far away
    bool  closed() const { return (light_ == 3 || light_ == 4) && lightA_ > 0.3f; }      // a red light ahead
    bool  has(int part) const { return !(hide_ & part); }
    float fade(const Q& q) const;                     // Pist: 0 at the edge of the picture and where the numbers stand
    float danger(const CockpitFrame& f) const;
    float toD(double s) const { return (float)(s - from_) + leadLen_; }
    // every visible piece of a road outline: fn(a, b, metres since the line began, new line)
    template <class F> void roads(const CockpitFrame& f, float reach, F fn) const {
        if (!f.nav.ready()) return;
        for (auto& t : *f.nav.w.roads) for (auto& q : t->lines) {
            const float ox = (float)(t->ox - f.ex), oy = (float)(t->oy - f.ey);
            if (std::hypot(ox + q.x, oy + q.y) - q.r > reach) continue;
            float run = 0, va = 0, vb = 0;
            NaviPt a{ox + t->pts[q.first].x, oy + t->pts[q.first].y}, b;
            bool fa = front(a.x, a.y, va), open = false;
            for (uint32_t i = 1; i < q.count; ++i, a = b, fa = vb > 5, va = vb) {
                b = {ox + t->pts[q.first + i].x, oy + t->pts[q.first + i].y};
                const float L = std::hypot(b.x - a.x, b.y - a.y);
                const bool fb = front(b.x, b.y, vb);
                a.d = run; run += L; b.d = run;
                if ((!fa && !fb) || std::min(std::hypot(a.x, a.y), std::hypot(b.x, b.y)) - L > reach) { open = false; continue; }
                NaviPt u = a, w = b;
                auto cut = [&](NaviPt& p, const NaviPt& o, float vp, float vo) { const float k = (5.01f - vp) / (vo - vp); p = {p.x + (o.x - p.x) * k, p.y + (o.y - p.y) * k, p.d + (o.d - p.d) * k}; };
                if (!fa) { cut(u, b, va, vb); open = false; }
                if (!fb) cut(w, a, vb, va);
                fn(u, w, !open);
                open = fb;
            }
        }
    }
    // lamps, bars, texts
    void glow(Gfx& g, float x, float y, float r, Col c, float a) const;
    void led(Gfx& g, float x, float y, float r, Col c, float a, float gl = 1);
    void bar(Gfx& g, const Q* p, int n, float w, Col c, float a, float gl = 1) const;
    void shape(Gfx& g, const Q* p, int n, Col c) const;
    float txt(Gfx& g, const std::string& s, float x, float y, float size, int weight, Col c, float a, Align al = LEFT, float maxW = 0, float emit = 0) const;
    float wid(Gfx& g, const std::string& s, float size, int weight, float maxW = 0) const;
    void triangle(Gfx& g, float x, float y, float s, Col c, float a) const;
    struct Say { std::string big, small; };
    Say  warning(const CockpitFrame& f) const;
    std::string sides(const CockpitFrame& f) const;
    struct Turn { bool on = false, now = false; float d = 0; std::string dist, unit, sub; float a = 0; };
    struct Late { bool on = false; std::string t, word; Col c; };
    Turn turn(const CockpitFrame& f) const;
    Late late(const CockpitFrame& f) const;
    std::string stopText(const CockpitFrame& f) const;
    // ---- navi_cizgi.cpp / navi_pist.cpp
    void cizgi(Gfx& g, const CockpitFrame& f);
    void cizgiMap(Gfx& g, const CockpitFrame& f, float cx, float by, float A, float dim);
    void cizgiText(Gfx& g, const CockpitFrame& f, float cx, float by, float a, float dim);
    void cizgiStart(Gfx& g, const CockpitFrame& f, float cx, float by, float A);
    void cizgiArrow(Gfx& g, const CockpitFrame& f, float cx, float by, float A);
    void pist(Gfx& g, const CockpitFrame& f);
    void pistBus(Gfx& g, const CockpitFrame& f, float A);
    void pistRing(Gfx& g, const CockpitFrame& f, float cx, float by, float A);
    void pistStops(Gfx& g, const CockpitFrame& f, float cx, float by, float A);
    void pistDeck(Gfx& g, const CockpitFrame& f, float cx, float by, float A, float dim);
    void pistStart(Gfx& g, const CockpitFrame& f, float cx, float by);
    void sign(const std::string& line, const std::string& dest);

    int   style_ = CIZGI, pos_ = 4, hide_ = 0;
    float size_ = 1, U_ = 1536, V_ = 864;
    // clocks (s): e since it came, c since the ibis fields came, g since they went (-1: they are there), run since the engine runs the first time
    // > 20: no ceremony, it came while driving
    float e_ = 0, c_ = 0, g_ = -1, run_ = -1, last_ = -1, slide_ = 0, now_ = 0, dt_ = 0;
    bool  busy_ = false, was_ = false;
    // camera
    float pit_ = 0.5f, R_ = 48, hd_ = 0, roll_ = 0;
    struct { float cx, by, ch, sh, cy, sy, ct, st, D, H, F, cr, sr, oy; } cam_{};
    // the way in front of us
    std::vector<NaviPt> way_;
    std::vector<NaviStop> stops_;
    struct Bend { float a, b; };
    std::vector<Bend> bends_;
    bool  route_ = false, sure_ = false;              // there is a line to draw, and it is the right one
    float leadLen_ = 0, reach_ = 0;
    double from_ = 0;
    std::string nextName_; int next_ = 0;
    float stopT_ = 9, lim_ = 0, limT_ = 9, goT_ = 9, lightA_ = 0, ask_ = 0, held_ = 0, flagA_ = -1;
    int   light_ = 0;                                 // 1 green, 2 green ends, 3 4 red, 5 light ahead, 6 barrier
    float lightD_ = 0, lightSec_ = -1;
    float flagX_[3] = {}, flagY_[3] = {}; std::string flagN_[3];
    // colours
    static constexpr int kSteps = 64;
    NaviPal cur_[kSteps + 1], old_[kSteps + 1];
    mutable NaviPal mixed_;
    int   day_ = -1, night_ = -1;
    float palT_ = -1, mixT_ = 1;
    NaviMatrix sign_;
};

// fields of the ibis, shared with the cockpit
struct IbisCell { std::string l, v; float cap; bool hot; char kind; };       // kind: L line, R route, D destination, B block, W direction, I driver, V device, T time, N no trip
std::vector<IbisCell> ibisCells(const CockpitFrame& f, size_t& half);
std::string naviMeters(float d);
std::string naviDest(const CockpitFrame& f);          // name of the destination: what the bus shows, before the ibis is set the one of the trip
