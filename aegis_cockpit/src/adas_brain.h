// helper of the driver assist plugins: writes down what a bus can hit on the map and, a few times per second,
// where the lanes take us and every vehicle around (the second brain of aegis_adas2)
#pragma once
#include "map/map_service.h"
#include "state.h"
#include <atomic>

// one packet of aegis_adas2
struct RoadSnap {
    struct Car { int id; double x, y, h, v; int blink; };      // h radians, v m/s
    double t = -1, x = 0, y = 0, h = 0, v = 0;
    int blink = 0;
    std::vector<Car> cars;
    static bool read(const struct Json& j, RoadSnap& o);
};
// the answer as text, see tools/adas/foresight.lua. route: the way of the trip if we have one
std::string foresee(const omsi::MapData& m, const omsi::RoadGraph& g, const omsi::Route* route, const RoadSnap& s);

class AdasBrain {
public:
    void start(const std::wstring& dataDir, const omsi::MapService* maps, Shared* sh);
    void stop();
    void tell(RoadSnap s);
    ~AdasBrain() { stop(); }
private:
    void run();
    void obstacles(const omsi::MapData& m, const std::string& name);
    std::wstring dir_;
    LiveFile hints_{32768};
    const omsi::MapService* maps_ = nullptr;
    Shared* sh_ = nullptr;
    std::thread th_;
    std::mutex mx_;
    std::condition_variable cv_;
    RoadSnap snap_;
    bool fresh_ = false;
    volatile bool quit_ = false;
};
extern std::atomic<AdasBrain*> g_brain;                                    // set while it runs, packets go there
