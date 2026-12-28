// where the bus is on the route, next turn and distances. no drawing
// off the route it asks for a new path and follows it until it joins the real route
#pragma once
#include "map_service.h"

namespace omsi {
// result for the drawing
struct NavState {
    NavWorld w;
    std::shared_ptr<const Route> route;                        // route we follow: the real one or a rerouted path
    bool   onRoute = false;                                    // we are on it (turn info is valid)
    bool   detour = false;                                     // following a rerouted path
    bool   uturn = false;                                      // path starts the other way: turn around first
    double s = 0;                                              // place on the route (m)
    float  off = 0;                                            // distance to the route (m)
    Turn   kind = Turn::None;                                  // next maneuver
    float  angle = 0, toTurn = NAN;                            // deg (+ right), m until it starts
    bool   turning = false;                                    // inside the maneuver
    float  age = 0;                                            // how long it is shown (s)
    float  toEnd = NAN;
    float  back = NAN, backDir = 0;                            // off route: distance and direction back (relative, radians)
    // line starts at the bus: lead is the curve from bus to route, leadTo where the route goes on
    std::vector<Pt> lead;
    double leadTo = 0;
    float  fresh = 99;                                         // s since the line changed (redrawn from the bus forward)
    bool   guess = false;                                      // no path found, lead only shows the direction
    bool   ready() const { return w.map && w.roads; }
};
// tracks the bus
class Navigator {
public:
    // hdg in deg. passed: stops passed (-1 none), helps when a route uses the same road twice
    void step(const NavWorld& w, bool ego, double x, double y, double hdg, int passed, double dt);
    const NavState& state() const { return s_; }
    const Reroute& want() const { return ask_; }               // goes to MapService::reroute
private:
    enum Mode { Lost, Base, Alt };
    double locate(double x, double y, double h, int passed) const;
    void   connect(double x, double y, double h, bool back);
    void   guess(double x, double y, double h, int passed);
    NavState s_;
    Reroute ask_;
    Mode mode_ = Lost;
    const Route* cur_ = nullptr;
    const Route* alt_ = nullptr;
    double lost_ = 9, retry_ = 0, shown_ = -2, seen_ = 0, wait_ = 0;
};
}
