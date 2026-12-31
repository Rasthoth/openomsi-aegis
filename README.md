# AEGIS for OpenOMSI

A set of plugins for **OpenOMSI**: a glass style cockpit overlay, a see-through navigation, driver assistants, an IBIS helper, a climate panel, web radio in the cabin, a dispatcher that talks to you on the radio, and a live web map.

Everything speaks **8 languages** (English, Türkçe, Deutsch, Polski, Čeština, Magyar, Français, Русский). You switch the language in one menu, in the game, and all plugins follow at once.

![Cockpit, Dome style](docs/cockpit_dome.png)

![Cockpit, Crescent style](docs/cockpit_crescent.png)

**New: the see-through navigation.** It takes the place of the cockpit when you press **F11**. The pictures have a black background so you can see it well. In the game there is nothing behind it, only the road. More about it under [Navigation](#navigation).

![Navigation, Runway design](docs/navigation_runway.png)

![Navigation, Thin line design](docs/navigation_line.png)

> [!WARNING]
> **The driver assistants (ADAS) warn with a sound and brake by themselves.** In three recorded drives, **86 to 89 % of the brakes and 67 to 71 % of the warning sounds were right**. Press **Alt+F8** for warning only or **F8** to switch them off. Test results and the best mode: [Driver assistants](#driver-assistants).

> [!IMPORTANT]
> **VIRUSTOTAL AND SOME ANTIVIRUS PROGRAMS, MICROSOFT DEFENDER INCLUDED, MAY SHOW A WARNING FOR THE SETUP AND THE TWO EXE FILES INSIDE IT. AS FAR AS WE KNOW THESE ARE FALSE ALARMS: THE FILES ARE NEW, NOT SIGNED, AND GET REPORTED BY AN AUTOMATIC GUESS. THE FULL SOURCE CODE OF ALL THREE IS IN THIS REPOSITORY. LOOK AT IT, OR BUILD THEM YOURSELF.**
>
> Source code: [cockpit](aegis_cockpit/src), [music bridge](aegis_fm_bridge/aegis_fm_bridge.cpp), [setup](installer/setup.cpp). How to build: [Building it yourself](#building-it-yourself). The repository itself has no exe files, they are only in the [releases](https://github.com/Rasthoth/openomsi-aegis/releases).

## Contents

- [Why this exists](#why-this-exists)
- [What is inside](#what-is-inside)
- [What you need](#what-you-need)
- [Installation](#installation)
- [Update and uninstall](#update-and-uninstall)
- [First drive](#first-drive)
- [Keys](#keys)
- [Navigation](#navigation)
- [Driver assistants](#driver-assistants)
- [Languages](#languages)
- [Radio stations](#radio-stations)
- [Dispatcher and web map](#dispatcher-and-web-map)
- [Ports and connections](#ports-and-connections)
- [What is saved on your PC](#what-is-saved-on-your-pc)
- [Problems and answers](#problems-and-answers)
- [Building it yourself](#building-it-yourself)
- [Known limits](#known-limits)
- [Game settings](#game-settings)
- [Tested version](#tested-version)
- [License](#license)
- [Credits](#credits)

## Why this exists

I made these plugins only for myself at first, in Turkish, to enjoy driving more. Later I added more languages, because I wanted the community to have them too. That is why this repository is open.

- **Before the languages were added**, I tested everything in the game, the dispatcher included, and drove with that version and its older HUD for about a week.
- **The version with 8 languages is newer.** It passed automatic tests, several shorter drives and two drives of more than an hour, with the dispatcher too.
- **It is ready to use.** If you find a mistake, please open an issue.

## What is inside

| File | What it does |
|---|---|
| `aegis_settings.lua` | The settings menu (**Alt+L**): language, keys, assistants, warning sounds, navigation, state of the connections, address of the web map |
| `aegis_cockpit.lua` + `aegis_cockpit.exe` | The cockpit overlay at the bottom of the screen: speed, limit, gear, rpm, torque, pedals, lamps, doors, stops, delay, clocks and a small map with your route. Two styles, Dome and Crescent |
| `aegis_navi.lua` | A see-through navigation that takes the place of the cockpit: your route, the next stop with its name, turns, traffic lights, speed, limit, delay and the warnings of the assistants. Two designs, six positions, three sizes, twelve colours. It needs `aegis_cockpit.lua`, whose program draws it |
| `motor_hud.lua` | Reads the bus and the trip for all others. Also has its own classic bar, shown when the overlay is off or not running |
| `aegis_adas.lua` + `aegis_adas1.lua` + `aegis_adas2.lua` | Driver assistants: collision warning and emergency brake for vehicles, pedestrians and solid things of the map such as posts and walls. Two brains decide, one that only looks at what is there now and one that also knows the lanes, or both together with a referee. Also blind spot warning (with the rear part of articulated buses), lane departure warning, green light advice, wheel spin and harsh driving notes, and guide lines on the road while you turn slowly or drive back |
| `aegis_road.lua` | Shows invisible obstacles on the road. Some houses of some maps have forgotten points without any size far away from them, a bus crashes into them out of nowhere. The cockpit finds them while it reads the map. In front of you there is a red box round the obstacle, green lines where the bus gets past and, from 100 m on, a big flashing triangle of light with the distance, without a box and in the style of the navigation: yellow, orange, red, green once you will get past. It stands at the top middle, or at the bottom middle when the navigation is up there. `aegis_cockpit.exe` draws the sign, so it also shows with the cockpit and the navigation switched off. It has its own sound with its own switch on the sounds page. Nothing of the map is changed |
| `aegis_ibis.lua` | Shows the driver number, the PIN and the line and route codes to type into the IBIS for your trip |
| `aegis_ac.lua` | Climate panel with thermostat and a Webasto style engine preheater |
| `aegis_fm.lua` + `aegis_fm_bridge.exe` | Web radio, Spotify and YouTube Music. The sound sits in the cabin: it gets muffled when you look from outside and leaks through open doors and windows |
| `aegis_dispatch.lua` + `aegis_dispatch/` | The dispatcher: spoken radio messages about traffic, delays, connections and bus trouble, plus a live web map |
| `aegis_keys.lua` | A card with all shortcuts (**Alt+H**), always with the keys you have set |

The plugins work without each other. Missing parts are simply not shown. You do not have to set up buses or maps: the plugins read the files of the active bus and map by themselves, so new add-ons are picked up on their own.

The plugins only **read** your OMSI 2 folder. They never write to vehicles or maps.

## What you need

| For | You need |
|---|---|
| Everything | Windows 10 or 11 (64 bit), OpenOMSI, and an installed OMSI 2 (OpenOMSI needs it too) |
| Web radio | [ffmpeg](https://ffmpeg.org) and an internet connection |
| Spotify / YouTube Music | The Spotify app, or YouTube Music installed as an app from the browser |
| Dispatcher voice and web map | [Python](https://www.python.org) 3.9 or newer and an internet connection for the voices |
| Building the cockpit yourself | [MSYS2](https://www.msys2.org) with the UCRT64 compiler. Not needed for playing |

Python and ffmpeg are optional. Without them you only lose the dispatcher or the web radio.

## Installation

1. Close the game.
2. Download `AEGIS-Setup-x.y.z.exe` from the [releases page](https://github.com/Rasthoth/openomsi-aegis/releases) and start it.
3. The setup finds OpenOMSI by itself. Check the folder and click **Install**.
4. Start the game and allow the plugins. OpenOMSI asks for permission because two plugins start a helper program: `aegis_cockpit.exe` draws the overlay, `aegis_fm_bridge.exe` plays the music. Allow both. The game remembers the exact files, so **it asks again after every update**. That is normal.

The setup needs no administrator rights and speaks the same 8 languages as the plugins. It carries all files inside. Only if ffmpeg (web radio) or Python (dispatcher) is missing, it offers to download them with `winget`, the package manager of Windows. Untick the box if you do not want that. After such a download, restart the launcher of the game.

**Windows may warn you about an unknown publisher**, because the setup is not signed. Click **More info → Run anyway** if you trust it, or build it yourself, see [Building it yourself](#building-it-yourself).

### Installing by hand

The repository only holds source code, no finished programs. Build the two programs first, see [Building it yourself](#building-it-yourself). Then copy the content of `Plugins` into the `Plugins` folder of OpenOMSI and the folder `aegis_dispatch` next to it. OpenOMSI is normally in `%LOCALAPPDATA%\Programs\openOMSI`. It should look like this:

```text
openOMSI\
├── openomsi.exe
├── Plugins\
│   ├── aegis_settings.lua
│   ├── aegis_cockpit.lua
│   ├── aegis_cockpit.data\
│   │   ├── aegis_cockpit.exe
│   │   └── profiles.json
│   ├── aegis_fm.lua
│   ├── aegis_fm.data\
│   │   ├── aegis_fm_bridge.exe
│   │   └── stations.json
│   └── ... all other .lua and .wav files
└── aegis_dispatch\
    ├── start_dispatch.bat
    └── server.py ...
```

For the web radio you need ffmpeg:

```powershell
winget install Gyan.FFmpeg
```

For the dispatcher you need Python from [python.org](https://www.python.org), with **Add python.exe to PATH** ticked. `start_dispatch.bat` installs the packages it needs on its first start.

## Update and uninstall

**New versions:** when you start a map, the cockpit asks GitHub once if there is a newer version. If there is one, the game shows a message with its number and what changed. Nothing is downloaded or installed by itself. To switch this off, put an empty file named `no_update_check.txt` into `Plugins\aegis_cockpit.data`.

**What changed:** [CHANGELOG.md](CHANGELOG.md) lists what is new, changed, fixed or removed in every version.

**Update:** close the game, download the new setup from the [releases page](https://github.com/Rasthoth/openomsi-aegis/releases) and start it. Your language, keys and settings are kept, and so is your own station list. If you changed another file of the plugins, the setup puts your version into the folder `aegis_backup` before it installs the new one.

**Uninstall:** open **Settings → Apps** in Windows and remove **AEGIS for OpenOMSI**, or start the setup again and click **Uninstall**. Your settings stay unless you tick the box. Other plugins are not touched.

## First drive

1. If you want the dispatcher, double click `aegis_dispatch\start_dispatch.bat` and leave the window open. You can do this before or after starting the game.
2. Start a map with a bus and a timetable trip. The overlay stays hidden until you sit in a bus and switch the ignition on.
3. Press **Alt+L** and pick your language.
4. Press **I** to see what to type into the IBIS.
5. Press **Alt+H** whenever you forget a key.

## Keys

These are the default keys. You can change every one of them in the game, see below.

| Key | What it does |
|---|---|
| **Alt+L** | Settings and language |
| **Alt+H** | List of all shortcuts |
| **F10** | Cockpit on / off |
| **Ctrl+Alt+F10** | Style: Dome / Crescent |
| **Shift+F10** | Look: standard / night / compact |
| **Ctrl+F10** | Glass: smoked / clear |
| **Ctrl+Shift+F10** | Start / stop a data recording (for bug reports) |
| **F11** | Navigation on / off (instead of the cockpit) |
| **Shift+F11** | Navigation: next position |
| **Ctrl+F11** | Navigation: next design, Runway / Thin line |
| **I** | IBIS card on / off |
| **End** | Mute / unmute the dispatch radio |
| **F8** | All driver assistants on / off |
| **Alt+F8** | Emergency brake: on / warning only / off (blind spot, lane and the other helpers stay on, **F8** switches off everything) |
| **Shift+F8** | Who decides: single brain / dual brain / mixed (two of three votes) |
| **Ctrl+F8** | Warning distance: far / medium / near |
| **Ctrl+Alt+F8** | Warning while the cockpit is off (**F10**): arc / pill / off |
| **U** | Climate panel |
| **Ctrl+R** | Music panel |
| **Ctrl+E** | Play / pause |
| **Ctrl+C** | Source: radio / Spotify / YouTube Music |
| **Ctrl+A**, **Ctrl+D** | Previous / next station or song |
| **Ctrl+Z**, **Ctrl+X** | Volume down / up |

The keys do nothing while you type in a text field.

### Switching the assistants one by one

Press **Alt+L** and click **Driver assistants**. Every assistant has its own row: emergency brake, brake for the sides of the bus, blind spot, lane, guide lines, traffic light advice. Blind spot, lane, collision warning and emergency brake also have **Silent**: you still see the warning, only the sound is off. The choice is saved. **F8** switches everything off and on again without changing it. These rows have no key by default, you can give them one as described below.

**Brake for the sides of the bus** decides what happens when something would only touch the side: an oncoming car that passes very close, a post or a parked car next to you in a tight turn. **On** brakes, **Warning only** gives just the sound. What the front would hit is always braked for.

### Switching the warning sounds one by one

Press **Alt+L** and click **Warning sounds**. Each sound has its own row: speed limit, wrong direction, open door, stop request, brake pressure, engine, turbo, fuel, cabin too cold or too warm, the voice of the dispatcher and the radio chime. **▶** plays it, so you know which one you are switching. The button on the right gives it a key, none is set at first. The first row switches all of them off at once and keeps your choices for later, the sounds of the assistants included.

The sounds of the assistants are on the page **Driver assistants**: collision warning, emergency brake, blind spot and lane can each be set to **Silent**.

Only the sound goes. You still see the warning, and the emergency brake still brakes.

### Warning while the cockpit is off

With **F10** the cockpit goes away, but urgent warnings still show up over the road: a vehicle, person or obstacle ahead, the emergency brake, the blind spot and leaving the lane. Without a danger there is nothing on the screen. **Ctrl+Alt+F8** or the row in the menu picks the picture: **Arc** (the bright part points to the danger), **Pill** (a short line of text) or **Off**. Sound and brake work the same in all three.

### Changing a key

1. Press **Alt+L** and click **Keys**. The menu is also in the pause menu, in case its own key does not work for you.
2. Pick a group, then click the key you want to change.
3. Press the new key. Hold Ctrl, Shift or Alt for a combination. **Esc** cancels.

**No key** switches a shortcut off, **Default** brings the old key back and **Reset all keys** does that for all of them. Changes work at once, no restart needed. They are saved in `Plugins\aegis_settings.data\keys.txt`.

The game hears the key too while you pick it. If you try a key that opens the doors, the doors open. Best do it while parked.

Letters and signs are named by their place on a US keyboard, as the game does it. On a German keyboard, the key labelled Z shows up as Y.

### Warning about keys that are used twice

If the new key is already taken, the menu tells you by whom and lets you pick another one or use it anyway. Keys that clash are yellow in the list. New clashes, for example after installing another plugin, are also shown once as a message in the game.

| Checked | How |
|---|---|
| Other AEGIS keys | Always |
| Keys of the game and of the current bus | The game gives the list |
| Fixed keys of OpenOMSI, such as Ctrl+S or Shift+N | From a built-in list, made for version 0.3.59 |
| Other Lua plugins | `aegis_cockpit.exe` looks for key names in their files when it starts. It only reads them |

It cannot see everything: compiled plugins (`.dll`, `.oop`), plugins that put their key names together while running, and other programs such as Discord or a screen recorder are not checked.

## Navigation

Press **F11** to drive with the navigation instead of the cockpit. It is off at first. Nothing lies behind it, you see the road through it.

**It was tested in the game** with OpenOMSI 0.3.64.

It shows your route with the turns, the name of the next stop and how far it is, a stop request, traffic lights, your speed and the limit, the delay and the warnings of the driver assistants.

There are two designs, **Ctrl+F11** changes between them:

- **Runway**: the bigger one, with your bus, the road and the other vehicles. Looks best in a corner.
- **Thin line**: the small and calm one. Fits in the middle of the screen too.

When you get into the bus, the navigation slides in from its edge of the screen and shows what to type into the IBIS. Once the engine runs, only the navigation stays.

![Navigation when you get into the bus](docs/navigation_start.png)

In **Alt+L** under *Navigation* you pick:

| Setting | Choices |
|---|---|
| What it shows | **Everything**, **Simple** (only the road, the turns and the next stop), or switch every part on its own: speed, speed limit, delay, turns, next stop, traffic lights, other vehicles |
| Design | Runway, Thin line |
| Position | Top or bottom, each left, middle or right (**Shift+F11** goes to the next one) |
| Size | Three sizes |
| Colour | Twelve colours, one for the day and one for the night |

At sunrise and sunset the two colours flow into each other. Warnings, red lights and green lights move a little away from the colour you picked, so they always stand out.

![The twelve colours](docs/navigation_colors.png)

You drive with the speedometer of your bus and do not want a second one on the screen? Switch off *Speed* and *Speed limit*. The warnings of the driver assistants always show, and so does the vehicle they warn you about.

**F10** hides and shows whichever of the two is on. The navigation needs `aegis_cockpit.lua`, whose program draws it.

## Driver assistants

### Which mode is the best?

**We recommend the dual brain.** Press **Shift+F8** until it says dual brain, or pick it in **Alt+L**. The choice is saved. At first the mixed mode is on.

| Mode | How it decides |
|---|---|
| Single brain | Only looks at what is around the bus right now |
| **Dual brain** (best in our tests) | Sees the same and also knows the lanes of the map, so it knows better where the others are going |
| Mixed | Both brains and a referee vote, two of three win |

**Narrow streets and bends:** the assistants measure the room left and right of the bus by themselves, on every map. Where it is narrow, things that only stand close get a bit more slack. The dual brain also sees when an oncoming car follows its own lane through a bend and does not brake for it.

**The sides of the bus:** if you do not want a brake for things that would only touch the side, set **Brake for the sides of the bus** to **Warning only** in **Alt+L → Driver assistants**. It still brakes for what is in front. An oncoming car that would only clip a corner counts as the side.

### What the tests showed

**The assistants prevented several big crashes in our test drives.** In one of them a car pulled out right in front of the bus at a junction: the emergency brake took it from 57 to 23 km/h in 1.7 seconds and nothing happened. **They also braked wrongly a few times**, for example for a row of concrete barriers along the road or a car that only waited beside a turn. We fixed the mistakes we found, but it can still happen.

Three recorded drives (about 50 minutes) were replayed with version 0.9.3. Right means: without the brake, the bus would have hit something or passed it with less than 1 m.

| | Single brain | Dual brain |
|---|---|---|
| Right brakes | 57 of 66 (86 %) | **56 of 63 (89 %)** |
| Right warning sounds | 65 of 97 (67 %) | **65 of 91 (71 %)** |

If only real contact counts, it is 71 and 74 % of the brakes. Pedestrians were only checked in short recorded moments, and the mixed mode was not measured by itself. The same drives were used to tune the assistants, so the numbers can differ on other maps.

### A wrong brake or warning? Please report it

The assistants keep a black box, about 15 seconds of what they saw. With it we can replay the moment and fix it.

1. **After a wrong emergency brake or a crash** the black box is saved by itself. **After a wrong warning, or when a warning was missing,** press **Ctrl+Shift+F8** right away, within 15 seconds.
2. Open the folder of OpenOMSI and take the newest `box_..txt` file (sort by date) from **both** folders:
   - `Plugins\aegis_adas1.data`
   - `Plugins\aegis_adas2.data`
3. [Open an issue](https://github.com/Rasthoth/openomsi-aegis/issues/new), drop the two files into it and write:
   - the **name of the map**
   - the **name of the bus**
   - which mode was on, and in one sentence what happened and what would have been right

The first line of the file is the folder of your map. If your Windows name is in it, you can delete that part with a text editor before you send it.

## Languages

Press **Alt+L** or use the AEGIS line in the pause menu. **Same as the game** follows the language of OpenOMSI. Any other choice stays fixed. The change is instant and also reaches the overlay, the web map and the voice of the dispatcher.

The voice of the dispatcher can also be set by itself on the web page, for example a German dispatcher with English panels.

**Fix a translation:** all texts are in `lang\strings.txt`, one line per text, in the order `en ¦ tr ¦ de ¦ pl ¦ cs ¦ hu ¦ fr ¦ ru`. Change it and run:

```powershell
python -X utf8 tools/build_lang.py
```

The tool writes the texts into all plugins and tells you if something is missing. The texts of the overlay are compiled in, so build the cockpit again if you changed one of those. The spoken sentences of the dispatcher are in `aegis_dispatch\aegis_audio.py` and `aegis_dispatch\radio_lang.py`.

Corrections from native speakers are very welcome.

## Radio stations

There are 76 stations from 11 countries: Turkey, Germany, Austria, Switzerland, United Kingdom, USA, Poland, Czechia, Hungary, France and Russia. Open the music panel with **Ctrl+R** and pick a country, it does not depend on the language of the plugins.

**Add your own station:** open `Plugins\aegis_fm.data\stations.json` and add a line to the list:

```json
{ "id": "my_station", "country": "DE", "name": "My station", "genre": "Pop", "url": "https://example.com/stream.mp3" }
```

`id` must be unique. `country` is the two letter code of the button in the panel. Close the game before you edit the file.

The streams belong to the radio stations. They can move or go offline at any time, and some only work in their own country.

## Dispatcher and web map

Start `aegis_dispatch\start_dispatch.bat`. The window shows the address of the web map, normally <http://127.0.0.1:8090>. The settings menu in the game (**Alt+L**) shows it too.

The web page has the live map, the trip with all stops, warnings, the message history and the voice settings.

The voices come from Microsoft Edge text to speech. **The spoken sentences are sent to that online service**, and finished sentences are kept in `aegis_dispatch\cache`. Without internet you still see the messages as text.

**A vehicle blocks the road?** Click it on the map and press **Remove** (or the Del key). It disappears from the game, a timetable bus too. This only works in a browser on the PC that runs the game, other devices can only watch.

**On your phone or a second PC:** use `start_dispatch_lan.bat` instead. It opens the page for your whole network, without a password. Only do this at home, not in a public, school or dormitory network. The normal `start_dispatch.bat` is only reachable from your own PC.

## Ports and connections

You do not have to set anything. If a port is already in use, the program takes the next free one and tells the plugins.

| Connection | First choice | If it is taken |
|---|---|---|
| Game → cockpit overlay | UDP 19870 | the next free one of 20 |
| Game → dispatcher | UDP 19850 | the next free one of 20 |
| Game → music bridge | UDP 19860 | the next free one, up to 19869 |
| Web map | TCP 8090 | the next free one of 20 |

The cockpit also opens one connection to `api.github.com` per start, to look for a new version. It sends no data about you or your game, but GitHub sees your IP address, as with every web page. How to switch it off is under [Update and uninstall](#update-and-uninstall).

All ports in the table only listen on your own PC (`127.0.0.1`). The one exception is the web map when you start it with `start_dispatch_lan.bat`. The OpenOMSI and OMSI 2 folders are found automatically, also in other Steam libraries.

## What is saved on your PC

AEGIS saves its files only on your own PC. There is no account, and none of these files is sent anywhere. Every plugin writes into its own folder `Plugins\<name>.data`, the dispatcher into `aegis_dispatch`. The folders of your buses and maps are only read, never changed.

| What | Where | How much |
|---|---|---|
| **Settings:** language, keys, sounds, assistants, look of the cockpit and the navigation, last radio station | small text files in the `.data` folders, `aegis_dispatch\audio_prefs.json` | a few lines each |
| **Black box of the assistants:** about 15 seconds around a crash, an emergency brake or your own mark (**Ctrl+Shift+F8**). Position, speed, steering and the vehicles and people around the bus | `box_01.txt` to `box_24.txt` in `aegis_adas1.data` and `aegis_adas2.data` | 24 files each, then the oldest one is replaced |
| **Event lists:** warnings, brakes, crashes | `events.txt` in the folders of the assistants | grow slowly, delete them whenever you like |
| **Recording of a drive:** only when you start it with **Ctrl+Shift+F10**, for bug reports | `aegis_cockpit.data\record_*.jsonl` | about 2 MB a minute, stops at 128 MB |
| **Logs of the cockpit** | `overlay.log` and `phase1_probe.log` in `aegis_cockpit.data` | a new one starts when it is too big, one old one is kept |
| **Things read once, so the next start is faster:** maps, bus profiles, depot files | `aegis_cockpit.data`, `aegis_ibis.data\hof`, `aegis_dispatch\cache` | the cockpit keeps 24 maps |
| **Spoken sentences of the dispatcher** | `aegis_dispatch\cache\tts` | up to 100 MB, then the oldest ones go |

- **Before you share a black box or a recording:** they contain the folder of your map. If your game is inside your user folder, your Windows name is part of it. You can open the files with any text editor and look.
- **What goes to the internet:** the sentences of the dispatcher to the voice service, the question for a new version to GitHub, and the radio stations you listen to. AEGIS sends nothing else while you play.
- **Deleting:** close the game first. You can delete everything in the `.data` folders except the two `.exe` files and `stations.json`. Without the settings files AEGIS starts with its defaults again.
- **Uninstalling** removes the saved maps, depot files and sentences. If you tick the box, the folders `aegis_*.data` with settings, logs and recordings go too.

## Problems and answers

**No overlay in the game.** You must sit in a bus with the ignition on. Press **F10**. Check that you allowed the helper program, then look at the connections in **Alt+L**. The log is `Plugins\aegis_cockpit.data\overlay.log`.

**The game asks for permission again.** The files changed, for example after an update. Allow it again.

**The antivirus stops a file, or the game freezes at the start.** The two `.exe` files are not signed, and some tools do not like unknown programs. Acronis Active Protection has been seen freezing `openomsi.exe` itself. It can also freeze the setup while it copies files. The setup then stays open and does nothing, and goes on when you allow it. Add the OpenOMSI folder to the exceptions of your tool if you trust it. You can also build both yourself, see below.

**The radio says "ffmpeg.exe not found".** Start the setup again and let it download ffmpeg, or run `winget install Gyan.FFmpeg`. Then restart the game and its launcher.

**A station does not play.** The bus needs power, so switch the electrics on. If only one station is silent, its address probably changed.

**The dispatcher does not talk.** `start_dispatch.bat` must be running, the game must run too, and **End** must not have muted it. The voices need internet.

**"Python was not found".** Install Python again and tick **Add python.exe to PATH**.

**The web page does not open.** Use the address in the dispatcher window. The port can be different from 8090 if that one was taken.

## Building it yourself

The repository has no finished programs, only their source code. Everything the setup installs can be built from it. Install [MSYS2](https://www.msys2.org) and then, in the UCRT64 shell:

```bash
pacman -S mingw-w64-ucrt-x86_64-gcc
```

Close the game and run:

```powershell
.\aegis_cockpit\build.bat
```

```powershell
.\aegis_fm_bridge\build.bat
```

The first one builds the overlay, runs a self test and only then replaces `Plugins\aegis_cockpit.data\aegis_cockpit.exe`. The second one builds the music bridge and replaces `Plugins\aegis_fm.data\aegis_fm_bridge.exe`. If MSYS2 is not in `C:\msys64`, set the variable `MSYS2_ROOT` first.

After that you can make the setup too. It needs Python and `g++` in the `PATH`, and puts the result into `installer\build`:

```powershell
python -X utf8 installer\build.py
```

You can see the overlay without the game:

```powershell
.\aegis_cockpit\tools\record.bat demo
```

| Folder | Content |
|---|---|
| `Plugins` | What goes into the game |
| `aegis_dispatch` | Dispatcher server (Python) and web page |
| `aegis_cockpit` | Source code of the overlay (C++20, Direct2D) |
| `aegis_fm_bridge` | Source code of the music bridge (C++20) |
| `installer` | Source code of the setup |
| `lang` | All texts in 8 languages |
| `tools` | Puts the texts and the shared key code (`keys.lua`) into the plugins |

## Known limits

- **The driver assistants** can still warn about a post beside a bend that you would have missed anyway. What the tests showed is under [Driver assistants](#driver-assistants).
- **Parked cars are worked out, not known.** The game does not tell plugins which parking places are taken, so the assistants follow the rule of the game. They can miss a parked car or see one that is not there.
- If the emergency brake is wrong, let go of the throttle and press it again: it stays off for 4 seconds.
- The texts in Polish, Czech, Hungarian, French and Russian have not been checked by native speakers yet.
- The warning about keys does not see compiled plugins and other programs.
- The emergency brake is made for the game. It can brake too early or miss something.
- Some buses do not offer every value. Fields without data stay empty.

## Game settings

**Needed:**

| Setting | Value |
|---|---|
| Lua plugins | Not disabled (`disable_plugins=0`) |
| Permission for `aegis_cockpit` and `aegis_fm` to start their helper program | Allowed |

**Recommended, this is what the plugins were tested with:**

| Setting | Value | Why |
|---|---|---|
| Graphics API | DirectX 12 (`graphics_api=dx12`) | Only this one was tested with the overlay |
| Fullscreen | On (`fullscreen=1`) | The overlay lies on top of the game window. If you cannot see it, try windowed mode |
| Navigator | On, bottom left (`navigator=1`, `navigator_corner=bottom-left`) | The classic bar starts right next to it |
| Interface scale | 1 (`ui_scale=1`) | The panels were measured with it |
| VSync | Off (`vsync=0`) | |
| FPS limit | 144 (`max_fps=144`) | The overlay itself draws 30 to 60 pictures per second |
| Realistic road physics | On (`realistic_road_physics=1`) | OpenOMSI 0.3.60 and newer do not have this setting any more |

You find these in the settings of the OpenOMSI launcher. The names in brackets are the ones in `%USERPROFILE%\.openomsi\settings.cfg`.

## Tested version

Tested with **OpenOMSI 0.3.64** on Windows 11, before that with 0.3.59. Later versions have **not been tested yet**.

## License

[GNU General Public License, version 3](LICENSE) or newer. You can use, change and share it freely. If you share a changed version, you must share its source code under the same license too.

## Credits

- **Rasthoth**: idea, design, testing
- **Gemini Neon**, also made the warning sounds
- **Claude Opus 5.6**

This is a fan project. It is not connected to the makers of OMSI 2 or OpenOMSI, nor to Webasto, Spotify, YouTube, Microsoft or the radio stations. All names belong to their owners.
