// rerouting on the road graph: shortest way from the bus lane to the next stop
// the result is a new Route joined with the rest of the real one, so turns and stops just work
#pragma once
#include "route.h"

namespace omsi {
// road graph of a map
class RoadGraph {
public:
    explicit RoadGraph(std::shared_ptr<const MapData> m);
    const MapData* map() const { return m_.get(); }
    size_t size() const { return n_.size(); }
    // hdg in radians. passed: stops passed (-1 none). nullptr if nothing found
    std::shared_ptr<Route> detour(const Route& base, double x, double y, double hdg, int passed) const;
    // test: path from the bus lane that prefers roads off the route
    std::shared_ptr<Route> wander(const Route& avoid, double x, double y, double hdg, double len) const;
    // ways a vehicle at x, y can take along the lanes, from a little behind it. blink: -1 left, 1 right, 0 none
    // off: how far it is beside its lane. empty if it is on no lane
    std::vector<std::vector<Pt>> ahead(double x, double y, double hdg, double len, int blink, double& off) const;
private:
    struct Node { uint32_t tile, elem; uint16_t path; bool rev; Pt a, b; float ha, hb, len; };
    struct Start { uint32_t n; double along, off; };
    std::vector<Start> starts(double x, double y, double hdg) const;
    void next(uint32_t n, std::vector<std::pair<uint32_t, float>>& o) const;   // next lanes and extra cost
    void link(uint32_t n, std::vector<std::pair<uint32_t, float>>& o) const;
    static uint64_t key(double x, double y) { return MapData::cell((int)std::floor(x / 8), (int)std::floor(y / 8)); }
    RouteRec rec(uint32_t n) const;
    std::shared_ptr<const MapData> m_;
    std::vector<Node> n_;
    std::vector<uint32_t> first_;                              // part -> first node
    std::unordered_map<uint64_t, std::vector<uint32_t>> at_;   // lane starts in 8 m cells
};
}
