# Changelog

What is new, changed, fixed or removed in every version of AEGIS, newest on top. The setup of each version is on the [releases page](https://github.com/Rasthoth/openomsi-aegis/releases).

## 0.9.8 - 2026-12-31

### Added
- **Invisible obstacles, `aegis_road.lua`:** some house models have a forgotten part that nobody sees but the bus hits. When one stands on your way, a sign of light warns you from about 100 m, with a sound of its own. The obstacle gets a box and green lines show the way past it. The sign has its own place on the screen, so it also works with the cockpit and the navigation off.
- **Driver assistants, switch "Brake for the sides of the bus"** under **Alt+L → Driver assistants**. **On** brakes as before. With **Warning only** the bus still brakes for everything its front would hit, what would only touch the side just gives the warning.
- This changelog.

### Changed
- **Driver assistants know narrow streets.** They measure the room left and right of the bus by themselves, on every map. There an oncoming car that keeps its lane (dual brain), a post you already steer away from and people standing at the edge get a bit more slack.
- **Lane assistant:** short pause between two sounds.

### Fixed
- **Driver assistants:** no more full brake in a bend for an oncoming car that follows its own lane and only passes close (dual brain).
- **Driver assistants:** ramps you can drive on are no longer taken for walls.
- **Driver assistants:** a parked car that drove off while you were far away is no longer an obstacle.
- **Blind spot:** the hazard lights no longer set off the warning.

### Removed
- **Kerbs, `aegis_kerb.lua`:** taken out for now.

## 0.9.7 - 2026-12-31

### Added
- **Navigation:** every part can be switched off on its own under **Alt+L → Navigation**: speed, speed limit, delay, turns, next stop, traffic lights and other vehicles. **Simple** leaves only the road, the turns and the next stop, **Everything** brings all parts back.

## 0.9.6.2 - 2026-12-31

### Changed
- **Driver assistants:** a long vehicle is no longer trusted to stay inside its lane in a bend.

### Fixed
- **Driver assistants:** no more emergency brake for a vehicle that passes beside you or comes towards you in its own lane.
- **C2 buses:** indicator, hazard lights, lamps and stop brake of C2 mods with their own names are shown now.
- **Doors:** the articulated MAN A23 with sliding doors shows all three doors instead of two.

## 0.9.6.1 - 2026-12-30

### Changed
- The README describes the navigation, with pictures.

### Fixed
- **IBIS:** better choice of the destination when the depot file (HOF) writes it differently than the timetable.
- **IBIS:** long hints are no longer cut off in the navigation.
- **Navigation:** the sign shows the name of the destination before the IBIS is set, not only its number.
- **Cockpit:** shows "heating" while the auxiliary heater or the roof unit heats, also on buses that switch their automatic climate on by themselves.
- **Climate panel:** on hybrid buses the cooling goes on while the diesel is stopped at a bus stop.
- **Update message:** recognises versions with four numbers.

## 0.9.6 - 2026-12-30

### Added
- **Navigation, `aegis_navi.lua`:** see-through, on **F11** instead of the cockpit. Two designs, six positions, three sizes, twelve colours.
- A switch for every warning sound and for every assistant in **Alt+L**.
- Warnings of the assistants while the cockpit is off: an arc or a pill over the road.
- **Web map:** remove a vehicle that blocks the road.
- **Kerbs, `aegis_kerb.lua`:** first version.

### Changed
- **IBIS helper rewritten:** it makes a clean table of the depot file, looks up line, route and destination there and checks the stops. It tells you when a line is not in the file instead of guessing.

### Fixed
- **Traffic lights:** the cockpit shows the light on your own way, not the one of a side road. Gates are no longer taken for lights.
- The stop request lamp stays on until everybody who wanted to get off is out.
- Many fixes for the driver assistants, the dispatcher and the web map.

## 0.9.5 - 2026-12-29

### Changed
- `aegis_cockpit.exe` and `aegis_fm_bridge.exe` have file details (name, version, maker, license).
- The README explains the virus warnings and links to the source code of all three programs.
- The music bridge can be built from a fresh copy of its source folder.

## 0.9.4 - 2026-12-29

### Fixed
- **IBIS:** route codes on maps that give their timetables a name instead of the line number, such as Ahlheim 5.
- **IBIS:** depot runs no longer show a wrong line.
- **Dispatcher:** says your line instead of the name of the timetable.

## 0.9.3 - 2026-12-29

### Added
- A message in the game when a new version is out. Nothing is installed by itself.
- **Driver assistants** also know posts, walls and other solid things of the map.

### Changed
- **Driver assistants rewritten:** single brain, dual brain that also knows the lanes, or mixed, where two of three votes decide. The distance and what they may do (brake, warning only, off) can be changed with keys.
- The emergency brake is on after a fresh install.

### Fixed
- Climate, dispatcher, web page, map reading and overlay.

## 0.9.2 - 2026-12-28

### Changed
- **Driver assistants** start in the calmest mode, warning only.
- The setup cleans up after itself.

## 0.9.1 - 2026-12-28

### Changed
- The setup has a progress window and does not write files again that are already the same.

## 0.9.0 - 2026-12-28

First version: cockpit overlay, driver assistants, radio, climate, IBIS and dispatcher in 8 languages.
