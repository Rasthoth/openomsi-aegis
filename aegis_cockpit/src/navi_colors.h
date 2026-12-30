// colours of the navigation: every colour is one hue, all shades are made from it in oklch, so none is pale or harsh
#pragma once
#include "gfx.h"

constexpr int kNaviHues = 12;
extern const char* const kNaviHueName[kNaviHues];     // amber, coral, rose, pink, purple, indigo, blue, turquoise, mint, green, gold, silver

struct NaviPal {
    Col main, hi, core, dim, edge, white;             // route and stops, light text of it, dark ring middle, the same for later stops, road edge, route lamps
    Col warn, red, go;                                // keep their meaning, but step aside when the main colour is close
};
NaviPal naviPal(int day, int night, float u);         // u: 0 day .. 1 night, in between the hue walks the shorter way
Col     naviSwatch(int hue);
