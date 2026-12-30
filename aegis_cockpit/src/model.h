// cockpit model without drawing: raw telemetry -> smooth values + start sequence
// styles only read CockpitFrame, they know nothing about udp or timing
#pragma once
#include "map/navigator.h"
#include "radio_band.h"
#include <unordered_map>

enum class Stage { Off, Ibis, Drive };              // Off: no power, Ibis: power on, Drive: engine running / ev ready

// one vehicle on the road view
struct RoadCar {
    long long id = 0;
    double x = 0, y = 0, h = 0, v = 0;               // world position (m), direction (deg), km/h
    float  rx = 0, ry = 0, rh = 0;                   // relative to the bus: right, forward (m), angle (rad)
    float  w = 1.8f, l = 4.5f, a = 0;                // a: fade in 0..1
    bool   bus = false, brake = false, live = false;
    double tx = 0, ty = 0, th = 0;
};

// dashboard lamps
enum Lamp { L_LEFT, L_RIGHT, L_PARK, L_LOW, L_HIGH, L_FOG, L_SALON, L_HB, L_SB, L_STOP, L_ASR, L_COUNT };

// assist lights 0..1, fast on, soft off
struct AdasLights {
    float near_[2] = {}, risk[2] = {}, tail[2] = {}; // blind spot left/right: info, danger, danger at the rear part
    float fcw = 0, brake = 0;                        // distance warning, brake call
    float lane[2] = {}, asr = 0, talk = 0;           // lane left/right, wheel slip, radio talking
    float any() const { return std::fmax(std::fmax(std::fmax(near_[0], near_[1]), std::fmax(risk[0], risk[1])), std::fmax(std::fmax(fcw, brake), std::fmax(std::fmax(lane[0], lane[1]), asr))); }
};

struct DoorView { float open = 0, req = 0; int kind = 0; };   // req: lamp brightness, kind: 1 exit, 2 stroller/wheelchair

// everything a style may draw
struct CockpitFrame {
    // scene, all 0..1 and smoothed
    Stage stage = Stage::Off;
    float ibis = 0, dome = 0, wings = 0;
    float sweep = -1;                                // one light sweep on the outline, -1 = none
    float glass = 0;                                 // 0 dark glass .. 1 clear
    float bright = 1, compact = 0;                   // bright: only dims the content
    float fade = 1;                                  // window visibility (set by Renderer)
    float enter = 1;                                 // new style settling in 0..1 (set by Renderer)
    bool  brief = false;                             // ibis opened with I while driving
    float pulse = 0;                                 // 1.1 Hz breathing for critical warnings
    // driving values
    float spd = 0, rpm = 0, rpmBar = 0, maxRpm = 2300, nm = 0, hp = 0, turbo = 0, thr = 0, brk = 0;
    bool  hasNm = false, hasTurbo = false;
    std::string turboUnit, gear = "N", gearOld = "N";
    float gearT = 1; int gearDir = 1;                // gear change slide 0..1, +1 = up
    float lamp[L_COUNT] = {};
    std::vector<DoorView> doors;
    float air = NAN, eng = NAN, cabin = NAN, fuel = NAN;
    float outT = NAN;                                // outside temp, NAN if the game gives none, then it is hidden
    float over = 0;                                  // speed color: 0 normal, 1 near the limit, 2 over
    float dist = NAN;
    // road view
    float  hdg = 0, yawRate = 0, curv = 0;           // deg, deg/s, 1/m (right is +)
    double ex = 0, ey = 0;
    bool   hasEgo = false;
    std::vector<RoadCar> cars;
    omsi::NavState nav;                              // map, route, next turn
    // texts and raw state
    Telemetry::Slow slow; Telemetry::Alert alert; Telemetry::Adas adas; Telemetry::Glosa glosa; Telemetry::Ibis ibisData;
    AdasLights lit;
    RadioView radio;
    int   warn = 0, warnKind = 0;                    // last collision warning, keeps its text while fading: 1 distance, 2 brake, 3 emergency brake, 4 stopped
    float ttc = 0, warnDir = 0;                      // warnDir: deg, left is minus
    bool  adasOff = false;                           // turned off with F8
    float now = 0;                                   // s
    bool  stale = false;                             // data stopped, dont show the old values
    bool  lively = false;                            // something moves and needs 60 fps
    bool  visible() const { return ibis > 0.001f || dome > 0.001f; }
};

// input besides the telemetry
struct ModelInput {
    double dt = 0;                                   // s
    unsigned long long nowMs = 0;                    // same clock as Telemetry::Link::lastMs
    bool paused = false, clearGlass = false;
    int  look = 0;                                   // 0 normal, 1 night, 2 compact
    const AudioState* audio = nullptr;               // none: use the card time
    const omsi::NavWorld* nav = nullptr;             // none: no map
};

// telemetry in, frame out
class CockpitModel {
public:
    void step(const Telemetry& t, const ModelInput& in);
    const CockpitFrame& frame() const { return f_; }
    const omsi::Reroute& reroute() const { return nav_.want(); }   // goes to MapService::reroute
    const RadioLogic& radio() const { return radio_; }
    static constexpr double kStallHold = 2.8;        // s, protects against stalling by mistake
private:
    void stages(const Telemetry& t, const ModelInput& in);
    void values(const Telemetry& t, double dt);
    void tidy();
    void adas(const Telemetry& t, const ModelInput& in, double dt);
    RadioLogic radio_;
    void road(const Telemetry& t, double dt);
    CockpitFrame f_;
    omsi::Navigator nav_;
    double offT_ = 0, stallT_ = 0, bootT_ = -1, sweepT_ = -1, pIbis_ = 0, pDome_ = 0, pWing_ = 0, gearP_ = 1;
    bool   eng_ = false, first_ = true, wantSweep_ = false;
    unsigned carsRev_ = 0, egoRev_ = 0;
    double tx_ = 0, ty_ = 0, th_ = 0, lastHdg_ = 0;
    double move_ = 0;
    std::unordered_map<std::string, std::string> texts_;
    bool   turkish_ = false;                         // turkish names on this map: capital I becomes a dotless i
};
