// demo without the game: off -> ibis -> start -> stop -> drive -> stop -> assist + radio -> glass -> key I -> stall guard -> off
#pragma once
#include "map/map_service.h"
#include "state.h"

// virtual trip on a real map: follows the lane, slows at junctions, stops at stops
class Ride {
public:
    // wrong > 0: leaves the route after that many meters, then drives the rerouted path
    explicit Ride(omsi::NavWorld w, double from = 0, double wrong = 0);
    void step(double t, unsigned long long nowMs, Telemetry& tel, LinkState& link, AudioState& audio);
    bool done() const { return done_; }
private:
    struct Npc { double s, off, v; bool rev, bus; };
    omsi::NavWorld w_;
    std::shared_ptr<const omsi::Route> path_;                  // path we drive
    std::vector<std::pair<double, std::shared_ptr<const omsi::Route>>> plan_;   // next paths, used when the current one ends
    double s_ = 0, v_ = 0, last_ = -1, wait_ = 0, fastAt_ = 0, slowAt_ = 0, egoAt_ = 0, carAt_ = 0;
    size_t stop_ = 0, passed0_ = 0, leg_ = 0;
    bool done_ = false, at_ = false;
    std::vector<Npc> npc_;
};

// scripted demo
class Demo {
public:
    static constexpr double kHold = 5, kAssist = 30, kLength = 92 + kHold + kAssist;   // s, then starts over (door count changes: 4, 2, 3)
    // go to time t and update the telemetry at real packet rates
    void step(double t, unsigned long long nowMs, Telemetry& tel, LinkState& link, AudioState& audio);
    static constexpr double kAssistAt = 34 + kHold;            // start of the assist and radio scenes
private:
    struct Npc { long long id; double lane, s, v; bool bus; double l; bool on; };
    double last_ = -1, x_ = 836000, y_ = 4105000, h_ = 24, v_ = 0, km_ = 0, rpm_ = 0, gear_ = 0;
    double door_[4] = {}, eng_ = 34, air_ = 5.9, cab_ = 11.5, dist_ = 0, fastAt_ = 0, slowAt_ = 0, egoAt_ = 0, carAt_ = 0;
    int    pax_ = 0, loop_ = 0, cards_ = 0;
    std::vector<Npc> npc_;
};
