// prepares map, route and road lines in the background, drawing only reads the finished result
#pragma once
#include "reroute.h"
#include <condition_variable>
#include <functional>
#include <map>
#include <mutex>
#include <thread>

namespace omsi {
struct PtF { float x, y; };
// road outline of one tile, meters from the tile corner
struct RoadTile {
    struct Line { float x, y, r; uint32_t first, count; };     // bounding circle for fast skipping
    double ox = 0, oy = 0;
    std::vector<Line> lines;
    std::vector<PtF> pts;
};
RoadTile buildRoads(const MapData& m, uint32_t tile);

// bus left the route: asks for a new path from x, y, h (radians) to the next stop
struct Reroute { unsigned seq = 0; double x = NAN, y = NAN, h = 0; int passed = -1; };

// finished data for the drawing
struct NavWorld {
    std::shared_ptr<const MapData> map;
    std::shared_ptr<const Route> route;
    std::shared_ptr<const std::vector<std::shared_ptr<const RoadTile>>> roads;
    std::shared_ptr<const Route> detour;                       // rerouted path, answer to detourSeq (empty if none was found)
    unsigned detourSeq = 0;
    bool loading = false;
    unsigned rev = 0;
};

// background worker
class MapService {
public:
    void start(const std::wstring& dataDir);
    void stop();
    ~MapService() { stop(); }
    // map: "maps/X/global.cfg" or folder, empty = found by trip and position. tile > 0: tile size told by the game
    void world(const std::string& map, int date, double tile);
    void trip(const TripRequest& q);
    void pos(double x, double y);
    void reroute(const Reroute& q);                            // each seq is done once
    NavWorld get() const;
    bool settle(int ms);                                       // waits until the work is done (tests, pictures)
private:
    struct Want { std::string map; int date = 0; double tile = 0; TripRequest trip; double x = NAN, y = NAN; Reroute re; };
    void run();
    bool step(const Want& w);                                  // true: more work left
    std::wstring locate(const Want& w) const;
    void crossCheck() const;                                   // number of active chronos in game.log
    void publish(const std::function<void(NavWorld&)>& f);
    std::wstring dir_, cache_;
    Roots roots_;
    std::thread th_;
    mutable std::mutex mx_;
    std::condition_variable cv_, done_;
    Want want_;
    NavWorld pub_;
    bool dirty_ = false, busy_ = false;
    volatile bool quit_ = false;
    // worker thread only
    std::shared_ptr<MapData> map_;
    std::wstring mapDir_;
    int  mapDate_ = 0;
    bool checked_ = true, missing_ = false;
    TripRequest routeFor_;
    const MapData* routeMap_ = nullptr;
    std::shared_ptr<Route> route_;
    std::unique_ptr<RoadGraph> graph_;                         // built when first needed
    unsigned reDone_ = 0;
    std::map<uint32_t, std::shared_ptr<const RoadTile>> tiles_;
    std::vector<uint32_t> shown_;
};
}
