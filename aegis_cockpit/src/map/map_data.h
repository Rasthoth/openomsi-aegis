// parsed map: road parts of each tile and the spline/junction definitions they use
// knows nothing about drawing. world position is double, inside a tile float
#pragma once
#include "omsi_files.h"
#include <memory>
#include <unordered_map>

namespace omsi {
struct Pt { double x = 0, y = 0; };
// one lane. spline: x = offset from the center. junction: arc relative to the object
struct PathDef { float x, y, hdg, rad, len, width; uint8_t type, dir, turn, light; };   // light 1 traffic light at the start, 2 one that is never red (helper, no lamp), 3 a gate or bollard, 4 wired to the light of the cars by mistake. type 0 car 1 people 2 rail, dir 0 forward 1 back 2 both, turn 1 straight 2 left 3 right
struct Asset { uint32_t first, count; float left, right, reach; uint8_t spline, cars, pad[2]; };   // left/right: road edges, reach: junction radius
struct Elem { int32_t id; uint32_t asset; float x, y, hdg, len, rad; uint32_t mirror; };
struct Tile { int32_t tx, ty; uint32_t first, count; };       // parts are sorted by id

// the whole map
struct MapData {
    std::wstring dir;
    std::string  name;
    bool   world = false, lht = false, fromCache = false;
    double size = 300;                                        // tile size (m)
    std::vector<Tile> tiles;                                  // same order as [map] in global.cfg, routes use this order
    std::vector<Elem> elems;
    std::vector<Asset> assets;
    std::vector<PathDef> paths;
    std::vector<std::string> assetRel;
    std::vector<Stamp> assetStamp;
    std::vector<std::wstring> chrono;                         // active chrono folders in order
    std::vector<std::string> offLines;                        // [deactivate_lines]
    int    date = 0;
    unsigned missing = 0, deleted = 0, added = 0;             // definitions not found, chrono changes
    double ms = 0;
    std::unordered_map<uint64_t, uint32_t> grid;              // (tx,ty) -> tile

    static uint64_t cell(int x, int y) { return (uint64_t)(uint32_t)x << 32 | (uint32_t)y; }
    void index();
    const Elem* find(uint32_t tile, int id) const;
    Pt   origin(uint32_t tile) const { return {tiles[tile].tx * size, tiles[tile].ty * size}; }
    // lane curve in world coordinates, in driving direction. false: no lane
    struct Lane { std::vector<Pt> p; double len = 0; float width = 3; uint8_t type = 0, dir = 0, turn = 0; bool junction = false; };
    bool lane(uint32_t tile, const Elem& e, uint32_t path, Lane& out, double step = 6) const;
    // parts around a point: fn(tile, part)
    template <class F> void nearby(double x, double y, double r, F fn) const {
        const int x0 = fl((x - r - 150) / size), x1 = fl((x + r + 150) / size), y0 = fl((y - r - 150) / size), y1 = fl((y + r + 150) / size);
        for (int ty = y0; ty <= y1; ++ty) for (int tx = x0; tx <= x1; ++tx) {
            const auto it = grid.find(cell(tx, ty));
            if (it == grid.end()) continue;
            const Tile& t = tiles[it->second];
            const double ox = tx * size - x, oy = ty * size - y;
            for (uint32_t i = t.first; i < t.first + t.count; ++i) {
                const Elem& e = elems[i];
                const double k = r + e.len + assets[e.asset].reach, dx = ox + e.x, dy = oy + e.y;
                if (dx * dx + dy * dy < k * k) fn(it->second, e);
            }
        }
    }
private:
    static int fl(double v) { const int i = (int)v; return i - (v < i); }
};
// tile size is not in the files. [worldcoordinates] maps use the mercator size at the latitude of the first tile
double tileSize(bool world, int firstTileY);

struct ChronoSet { std::vector<std::wstring> dirs; std::vector<std::string> off; int total = 0; };
ChronoSet activeChrono(const std::wstring& mapDir, int date);  // date: yyyymmdd, 0 = no chrono

// from the cache if valid, else from the files (useCache false: always files) and renews the cache. stop: gives up, returns nullptr
std::shared_ptr<MapData> loadMap(const std::wstring& dir, int date, const Roots& roots, const std::wstring& cacheDir, const volatile bool& stop, bool useCache = true);
bool assetsChanged(const MapData& m, const Roots& roots, const volatile bool& stop);
}
