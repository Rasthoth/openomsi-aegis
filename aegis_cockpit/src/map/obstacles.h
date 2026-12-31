// what a bus can hit on a map: solid objects and parking places, chosen by the same rules as the game
// the result is one text for the adas plugins, they read only the tiles around the bus
#pragma once
#include "map_data.h"

namespace omsi {
struct ObstacleStats { unsigned tiles = 0, kinds = 0, solid = 0, rows = 0, parks = 0, noShape = 0, through = 0, haunted = 0; double ms = 0; std::string ghosts; };
// format, all numbers relative to the tile corner:
//   head  "AOB2 <tile size> <tiles> <kinds> <map as the game calls it>"
//   "P <parked cars> <m>"                                      settings of the game: most parked cars, how far it loads tiles
//   "K <n> <radius> <low> <high> <x1> <y1> <x2> <y2> ..."      shape as lines, x right, y forward
//   "I <tx> <ty> <offset> <length> <places>"                   where the tile is in the last part (bytes), parking places come first
//   "D" then per object "<kind> <id> <x> <y> <z> <heading> <flags> [draw key]"
// flags: 1 = z is absolute, 2 = the game knows this id (place and presence can be asked), 4 = parking place
// draw: 0..1, the game fills a place when this is below the chance of its tile. key: its own number for the place
// ghosts: invisible leftovers on a road, "G <x> <y> <from> <to height> <id>" and then its ways past, "W <blocked> <x> <y> ..."
std::string buildObstacles(const std::string& name, const MapData& m, const Roots& roots, const volatile bool& stop, ObstacleStats& st);
}
