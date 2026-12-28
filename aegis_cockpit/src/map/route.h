// trip -> route line: reads .ttp/.ttr or StnLinks.cfg, joins the lanes and finds the turns
#pragma once
#include "map_data.h"
#include <cmath>

namespace omsi {
struct TripStop { int id = 0; std::string name; double x = NAN, y = NAN; };
// what the game tells us about the trip
struct TripRequest {
    std::string trip, track;                                   // duty.tour().track, empty = found by trip name
    bool reverse = false;
    std::vector<TripStop> stops;                               // stops given by the game (if any)
    bool operator==(const TripRequest& o) const;
};
struct RoutePt { double x, y, s; bool brk; };                  // brk: gap to the previous point is unknown, not drawn
enum class Turn : uint8_t { None, Turn, Round, Back };          // turn, roundabout, u-turn
struct Maneuver { double s = 0, end = 0; float angle = 0; Turn kind = Turn::None; };   // angle: deg, + right, net angle for a roundabout
struct RouteStop { double s = 0, x = 0, y = 0; int id = 0; std::string name; };
struct RouteRec { uint32_t tile; int id; uint32_t path; bool cut = false; };   // cut: not connected to the previous entry (stop link missing)
struct RouteMark { size_t entry; double pos; TripStop stop; };  // place of the stop: entry + distance inside it
struct Route {
    std::string key, source;                                   // source: ttr / StnLinks
    std::vector<RoutePt> p;
    std::vector<Maneuver> turns;
    std::vector<RouteStop> stops;
    std::vector<RouteRec> recs;                                // lane entries the route is made of
    std::vector<double> recS;                                  // where each entry starts (m), NAN = not found
    std::vector<RouteMark> marks;
    const Route* base = nullptr;                               // for a rerouted path: the real route it joins
    double startS = 0;                                         // bus position on this route when it was asked for
    double joinAt = 0, joinBase = 0;                           // where it joins the real route: on this one and on the real one (m)
    // quality: entries, solved, pairs, joined within 0.5 m, lane changes, bridges, breaks
    unsigned entries = 0, solved = 0, pairs = 0, joined = 0, shifts = 0, bridged = 0, breaks = 0, moved = 0, links = 0, linksMissing = 0;
    double length() const { return p.empty() ? 0 : p.back().s; }
    size_t at(double s) const;                                 // first point of the part that contains s
    Pt     pos(double s) const;
    double heading(double s) const;                            // radians, clockwise from north
    // closest place in [a,b]. with hdg (radians) the wrong directions are skipped
    double nearest(double x, double y, double a, double b, double& dist, double hdg = NAN) const;
};
std::shared_ptr<Route> buildRoute(const MapData& m, const TripRequest& q);
// joins the given lane entries with the real route after entry k
std::shared_ptr<Route> rejoin(const MapData& m, const Route& base, std::vector<RouteRec> E, size_t k);
std::vector<std::string> listTrips(const MapData& m);           // TTData + active chrono (for tests)
}
