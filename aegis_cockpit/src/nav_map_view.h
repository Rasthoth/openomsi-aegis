// reusable 2.5d navigation view: map + route + traffic + turn arrow
// draws no background, each style passes its own area, camera and colors
#pragma once
#include "gfx.h"
#include "model.h"

// simple camera
struct NavCamera {
    float cx = 768, ey = 139, hor = 47;              // bus position on screen, horizon (design units)
    float scale = 5.6f, dist = 34;                   // units per m next to the bus, camera distance (more = flatter)
    float depth(float y) const { return std::fmax(y + dist, 1.f); }
    D2D1_POINT_2F at(float x, float y) const { const float z = depth(y); return {cx + x * scale * dist / z, hor + (ey - hor) * dist / z}; }
    float per(float y) const { return scale * dist / depth(y); }   // units per m
};
struct NavColors {
    Col road = rgb(0xECEAE6, 0.40f), route = rgb(0xF0762B), routeOff = rgb(0xF0762B, 0.42f), stop = rgb(0x4FE08A);   // stops of our trip
    Col car = rgb(0xE4E3E0, 0.80f), bus = rgb(0xF0DFC4, 0.85f), brake = rgb(0xFF5A4E), self = rgb(0xFFFFFF), selfShade = rgb(0xCFCDC9);
};
// where and how to draw
struct NavLayout {
    NavCamera cam;
    NavColors col;
    float x0 = 0, y0 = 0, x1 = 0, y1 = 0;            // view area, content melts away at the edges and the horizon
    float fadeX = 96, fadeY = 92;                    // full fade distance at the sides and the horizon (from the bus)
    float routeW = 1.5f, reach = 420;                // route width (m), view range (m)
    ID2D1Geometry* mask = nullptr;                   // optional clip mask
};

// the view
class NavMapView {
public:
    void release() {}
    // roads, route, stops, traffic, bus arrow. alpha/tone come from Gfx. false: no map, only traffic and arrow
    bool draw(Gfx& g, const CockpitFrame& f, const NavLayout& l);
    // turn sign: bent arrow, roundabout, u-turn, way back to the route. size: box size
    static void arrow(Gfx& g, const omsi::NavState& n, float x, float y, float size, Col c);
    unsigned lines = 0, culled = 0;                  // lines drawn / skipped in the last frame
private:
    // connection from the bus (if any) + route from..to, reach: max length (m)
    void ribbon(Gfx& g, const CockpitFrame& f, const NavLayout& l, bool lead, double from, double to, float reach, Col c, float glow);
};
