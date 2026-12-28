#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""AEGIS dispatch map reader
reads tiles, splines, junctions, stops, traffic lights and TTData of an OMSI 2 map (read only)
the result is cached 2d json. x = east, y = north, heading clockwise"""

import json
import math
import os
import re
import time
from pathlib import Path

from net_setup import steam_omsi_dirs

CACHE_SCHEMA_VERSION = 2

ROAD_SLI_HINTS = (
    "str_", "street", "strasse", "road", "asphalt", "landstr", "autobahn",
    "chaussee", "allee", "weg", "kreuz", "bus", "spur", "lane", "bridge",
    "bruecke", "dam", "tunnel", "cobble", "pflaster", "invis_street",
)
RAIL_SLI_HINTS = ("rail", "gleis", "tram", "schiene", "track", "u-bahn", "s-bahn")
IGNORE_SLI_HINTS = (
    "backdrop", "hedge", "hecke", "wall", "mauer", "fence", "zaun", "curb",
    "bordstein", "gehweg", "sidewalk", "footpath", "wiese", "grass", "tree",
    "wald", "river", "fluss", "wasser", "water", "powerline", "leitung",
    "terrain", "hang", "boeschung", "guardrail", "leitplanke", "markierung",
)
TL_SCO_HINTS = ("ampel", "traffic_light", "trafficlight", "lsa_", "_lsa")
BUSSTOP_SCO_HINTS = ("bus_stop.sco", "busstop.sco", "haltestelle_cube")


def discover_omsi_roots():
    """OMSI 2 / openOMSI content folders in order"""
    roots = []
    seen = set()

    def add_root(p):
        if not p:
            return
        try:
            path = Path(p).resolve()
        except Exception:
            return
        key = str(path).lower()
        if key not in seen and path.is_dir():
            seen.add(key)
            roots.append(path)

    # 1. launcher.json of openOMSI
    home = Path.home()
    launcher_json = home / ".openomsi" / "launcher.json"
    if launcher_json.is_file():
        try:
            data = json.loads(launcher_json.read_text(encoding="utf-8", errors="ignore"))
            add_root(data.get("root"))
            game_exe = data.get("game")
            if game_exe:
                add_root(Path(game_exe).parent)
        except Exception:
            pass

    # 2. folder above aegis_dispatch/
    here = Path(__file__).resolve().parent
    add_root(here.parent)

    # 3. every steam library of this pc
    for candidate in steam_omsi_dirs():
        add_root(candidate)

    return roots


def _read_lines(path: Path):
    """read a text file, handles ansi, utf-8 and utf-16"""
    raw = path.read_bytes()
    if raw.startswith(b"\xff\xfe") or raw.startswith(b"\xfe\xff"):
        text = raw.decode("utf-16", errors="ignore")
    elif raw.startswith(b"\xef\xbb\xbf"):
        text = raw.decode("utf-8-sig", errors="ignore")
    else:
        try:
            text = raw.decode("utf-8")
        except UnicodeDecodeError:
            text = raw.decode("cp1252", errors="ignore")
    return text.splitlines()


def _safe_float(s, default=0.0):
    try:
        v = float(s.strip().replace(",", "."))
        if math.isfinite(v):
            return v
    except Exception:
        pass
    return default


def _safe_int(s, default=0):
    try:
        return int(float(s.strip()))
    except Exception:
        return default


def sample_omsi_arc(x0, y0, hdg_deg, length, radius, max_step=14.0):
    """points along a spline or junction path [[x,y], ...]
    heading clockwise from north, positive radius bends right"""
    if length <= 0.15 or length > 5000.0:
        return None
    h0 = math.radians(hdg_deg)
    if abs(radius) < 1e-4 or abs(radius) > 1e6:
        x1 = x0 + length * math.sin(h0)
        y1 = y0 + length * math.cos(h0)
        return [[round(x0, 1), round(y0, 1)], [round(x1, 1), round(y1, 1)]]

    arc_rad = length / radius
    # broken tight loops
    if abs(arc_rad) > 2.0 * math.pi * 1.1:
        arc_rad = math.copysign(2.0 * math.pi * 1.1, arc_rad)
    n_by_ang = int(math.ceil(abs(math.degrees(arc_rad)) / 6.0))
    n_by_len = int(math.ceil(length / max_step))
    steps = max(2, min(18, max(n_by_ang, n_by_len)))

    cos_h0 = math.cos(h0)
    sin_h0 = math.sin(h0)
    pts = []
    for i in range(steps + 1):
        s = (length * i) / steps
        hs = h0 + s / radius
        px = x0 + radius * (cos_h0 - math.cos(hs))
        py = y0 + radius * (math.sin(hs) - sin_h0)
        pts.append([round(px, 1), round(py, 1)])
    return pts


def resolve_asset(rel_path: str, roots):
    """full path of a spline or object"""
    cleaned = rel_path.strip().replace("/", os.sep).replace("\\", os.sep)
    for root in roots:
        cand = root / cleaned
        if cand.is_file():
            return cand
    return None


def resolve_map_dir(map_name: str, map_path: str, roots):
    """map folder from meta.map_path or meta.map_name"""
    if map_path:
        mp = Path(map_path)
        if mp.is_file():
            return mp.parent
        if mp.is_dir() and (mp / "global.cfg").is_file():
            return mp
        for root in roots:
            cand = root / map_path
            if cand.is_file():
                return cand.parent
            if cand.is_dir() and (cand / "global.cfg").is_file():
                return cand

    if map_name:
        target_low = map_name.strip().lower()
        for root in roots:
            maps_dir = root / "maps"
            if not maps_dir.is_dir():
                continue
            direct = maps_dir / map_name
            if direct.is_dir() and (direct / "global.cfg").is_file():
                return direct
            # compare folder name and [name] / [friendlyname]
            try:
                for sub in maps_dir.iterdir():
                    if not sub.is_dir():
                        continue
                    if sub.name.lower() == target_low and (sub / "global.cfg").is_file():
                        return sub
            except Exception:
                pass
    return None


class AssetClassifier:
    """finds out what a spline or object is, cached"""

    def __init__(self, roots):
        self.roots = roots
        self.sli_cache = {}
        self.sco_cache = {}

    # road, rail or something to ignore
    def classify_sli(self, rel_path: str):
        key = rel_path.strip().lower()
        if key in self.sli_cache:
            return self.sli_cache[key]

        p = resolve_asset(rel_path, self.roots)
        kind = "ignore"
        width = 7.0
        if p is not None:
            try:
                lines = _read_lines(p)
                has_road = False
                has_rail = False
                min_x = 999.0
                max_x = -999.0
                i = 0
                n = len(lines)
                while i < n:
                    if lines[i].strip().lower() == "[path]" and i + 4 < n:
                        ptype = _safe_int(lines[i + 1], -1)
                        px = _safe_float(lines[i + 2], 0.0)
                        pw = _safe_float(lines[i + 4], 3.0)
                        if ptype == 0:
                            has_road = True
                            min_x = min(min_x, px - pw * 0.5)
                            max_x = max(max_x, px + pw * 0.5)
                        elif ptype == 2:
                            has_rail = True
                        i += 5
                        continue
                    i += 1
                if has_road:
                    if "invis" in key or "unsichtbar" in key:
                        kind = "invis"
                        width = 4.0
                    else:
                        kind = "road"
                        if max_x > min_x and (max_x - min_x) < 40.0:
                            width = round(max(3.5, min(22.0, max_x - min_x)), 1)
                elif has_rail:
                    kind = "rail"
                    width = 3.0
            except Exception:
                pass
        else:
            # file missing: guess by name
            if any(h in key for h in IGNORE_SLI_HINTS):
                kind = "ignore"
            elif any(h in key for h in RAIL_SLI_HINTS):
                kind = "rail"
                width = 3.0
            elif any(h in key for h in ROAD_SLI_HINTS):
                kind = "invis" if "invis" in key else "road"
                width = 4.0 if kind == "invis" else 7.5

        res = (kind, width)
        self.sli_cache[key] = res
        return res

    # junction, stop, traffic light or nothing
    def classify_sco(self, rel_path: str):
        key = rel_path.strip().lower()
        if key in self.sco_cache:
            return self.sco_cache[key]

        has_tl = any(h in key for h in TL_SCO_HINTS)
        is_busstop = any(h in key for h in BUSSTOP_SCO_HINTS)
        road_paths = []  # (lx, ly, lhdg, radius, length)

        p = resolve_asset(rel_path, self.roots)
        if p is not None:
            try:
                lines = _read_lines(p)
                n = len(lines)
                i = 0
                while i < n:
                    tag = lines[i].strip().lower()
                    if tag in ("[traffic_lights_group]", "[traffic_light]"):
                        has_tl = True
                    elif tag == "[busstop]":
                        is_busstop = True
                    elif tag == "[path]" and i + 10 < n:
                        lx = _safe_float(lines[i + 1], 0.0)
                        ly = _safe_float(lines[i + 2], 0.0)
                        # lines[i+3] is the height
                        lhdg = _safe_float(lines[i + 4], 0.0)
                        lrad = _safe_float(lines[i + 5], 0.0)
                        llen = _safe_float(lines[i + 6], 0.0)
                        # path type (0 car, 1 people, 2 rail) is at +9 or +10
                        ptype = _safe_int(lines[i + 9], 0)
                        # skip narrow sidewalks
                        pwidth = _safe_float(lines[i + 10], 3.0) if i + 10 < n else 3.0
                        if ptype == 0 and llen >= 1.5 and pwidth >= 1.8:
                            road_paths.append((lx, ly, lhdg, lrad, llen))
                        i += 10
                        continue
                    i += 1
            except Exception:
                pass

        # not too many paths per junction
        if len(road_paths) > 24:
            road_paths = road_paths[:24]

        res = {
            "has_tl": has_tl,
            "is_busstop": is_busstop,
            "paths": road_paths,
        }
        self.sco_cache[key] = res
        return res


def _cluster_traffic_lights(raw_lights, radius=24.0):
    """join lights that are close together to one intersection"""
    if not raw_lights:
        return []
    r2 = radius * radius
    clusters = []  # [sum_x, sum_y, count, label]
    for x, y, lbl in raw_lights:
        placed = False
        for c in clusters:
            cx = c[0] / c[2]
            cy = c[1] / c[2]
            dx = x - cx
            dy = y - cy
            if dx * dx + dy * dy <= r2:
                c[0] += x
                c[1] += y
                c[2] += 1
                placed = True
                break
        if not placed:
            clusters.append([x, y, 1, lbl])

    out = []
    for idx, c in enumerate(clusters, start=1):
        out.append({
            "id": idx,
            "x": round(c[0] / c[2], 1),
            "y": round(c[1] / c[2], 1),
            "poles": c[2],
        })
    return out


def _parse_ttdata(map_dir: Path):
    """stop ids and their lines from TTData/*.ttp"""
    tt_dir = map_dir / "TTData"
    stop_lines = {}  # stop id -> lines
    lines_meta = {}  # line -> last stops
    if not tt_dir.is_dir():
        return stop_lines, lines_meta

    for ttp in tt_dir.glob("*.ttp"):
        try:
            lines = _read_lines(ttp)
        except Exception:
            continue
        cur_line = None
        cur_term = None
        i = 0
        n = len(lines)
        while i < n:
            tag = lines[i].strip().lower()
            if tag == "[trip]" and i + 3 < n:
                # [trip], name, last stop, line
                t_name = lines[i + 1].strip()
                t_term = lines[i + 2].strip()
                t_line = lines[i + 3].strip()
                cur_term = t_term or t_name
                cur_line = t_line or ttp.stem.split("_")[0].split(" ")[0]
                if cur_line:
                    lines_meta.setdefault(cur_line, set())
                    if cur_term:
                        lines_meta[cur_line].add(cur_term)
                i += 4
                continue
            elif tag in ("[station_typ2]", "[station]") and i + 1 < n:
                sid = _safe_int(lines[i + 1], 0)
                if sid > 0:
                    stop_lines.setdefault(sid, set())
                    if cur_line:
                        stop_lines[sid].add(cur_line)
                i += 2
                continue
            i += 1

    return stop_lines, lines_meta


# safe file name
def _slugify(name: str):
    slug = re.sub(r"[^a-zA-Z0-9_-]+", "_", (name or "unknown").strip())
    return slug.strip("_").lower() or "unknown"


# short key of the calibration
def _cal_signature(cal, tile_size):
    if isinstance(cal, dict) and cal.get("sx") is not None and cal.get("sy") is not None:
        return f"cal:{cal.get('tx')},{cal.get('ty')},{round(float(cal.get('wx', 0)), 1)},{round(float(cal.get('wy', 0)), 1)},{round(float(cal['sx']), 2)},{round(float(cal['sy']), 2)}"
    return f"ts:{round(float(tile_size or 300.0), 2)}"


def parse_map_vector(map_name: str, map_path: str, map_friendly: str, tile_size: float, cal: dict, cache_dir: Path):
    """roads, stops, lines and lights of a map, from the cache if it still fits"""
    t0 = time.monotonic()
    roots = discover_omsi_roots()
    map_dir = resolve_map_dir(map_name, map_path, roots)
    slug = _slugify(map_dir.name if map_dir else (map_name or map_friendly))
    cal_sig = _cal_signature(cal, tile_size)

    cache_dir.mkdir(parents=True, exist_ok=True)
    cache_file = cache_dir / f"{slug}.json"

    # cache must have the same version and calibration
    if cache_file.is_file():
        try:
            cached = json.loads(cache_file.read_text(encoding="utf-8"))
            if cached.get("schema") == CACHE_SCHEMA_VERSION and cached.get("cal_sig") == cal_sig:
                cached["from_cache"] = True
                return cached
        except Exception:
            pass

    if map_dir is None:
        return {
            "schema": CACHE_SCHEMA_VERSION,
            "status": "radar_only",
            "map_name": map_name or "Unknown",
            "map_friendly": map_friendly or map_name or "Radar Modu",
            "cal_sig": cal_sig,
            "bounds": None,
            "roads": [],
            "rails": [],
            "stops": [],
            "lights": [],
            "lines": {},
            "stats": {"tiles": 0, "roads": 0, "rails": 0, "stops": 0, "lights": 0, "ms": 0},
            "from_cache": False,
        }

    # tiles from global.cfg
    global_cfg = map_dir / "global.cfg"
    tiles = []
    world_coords = False
    friendly = map_friendly or map_dir.name
    if global_cfg.is_file():
        glines = _read_lines(global_cfg)
        i = 0
        n = len(glines)
        while i < n:
            tag = glines[i].strip().lower()
            if tag == "[friendlyname]" and i + 1 < n and not map_friendly:
                fn = glines[i + 1].strip()
                if fn:
                    friendly = fn
            elif tag == "[worldcoordinates]":
                world_coords = True
            elif tag == "[map]" and i + 3 < n:
                tx = _safe_int(glines[i + 1], 0)
                ty = _safe_int(glines[i + 2], 0)
                tf = glines[i + 3].strip()
                if tf:
                    tiles.append((tx, ty, map_dir / tf))
                i += 4
                continue
            i += 1

    if not tiles:
        for mf in map_dir.glob("tile_*.map"):
            m = re.match(r"tile_(-?\d+)_(-?\d+)\.map$", mf.name, re.I)
            if m:
                tiles.append((int(m.group(1)), int(m.group(2)), mf))

    # how tiles map to world positions
    use_cal = isinstance(cal, dict) and cal.get("sx") is not None and cal.get("sy") is not None
    if use_cal:
        cal_tx = float(cal.get("tx", 0))
        cal_ty = float(cal.get("ty", 0))
        cal_wx = float(cal.get("wx", 0))
        cal_wy = float(cal.get("wy", 0))
        step_x = float(cal["sx"])
        step_y = float(cal["sy"])
    else:
        ts = float(tile_size or (403.05 if world_coords else 300.0))
        cal_tx = cal_ty = cal_wx = cal_wy = 0.0
        step_x = step_y = ts

    # tile position to world
    def tile_to_world(tx, ty, lx, ly):
        return (
            cal_wx + (tx - cal_tx) * step_x + lx,
            cal_wy + (ty - cal_ty) * step_y + ly,
        )

    stop_lines, lines_meta = _parse_ttdata(map_dir)
    tt_stop_ids = set(stop_lines.keys())

    classifier = AssetClassifier(roots)
    roads = []
    rails = []
    stops_map = {}  # id -> {id, name, x, y, lines}
    raw_lights = []

    min_x = 1e18
    min_y = 1e18
    max_x = -1e18
    max_y = -1e18

    # grow the map bounds
    def expand_bounds(pts):
        nonlocal min_x, min_y, max_x, max_y
        for px, py in pts:
            if px < min_x: min_x = px
            if px > max_x: max_x = px
            if py < min_y: min_y = py
            if py > max_y: max_y = py

    parsed_tiles = 0
    for tx, ty, tpath in tiles:
        if not tpath.is_file():
            continue
        try:
            tlines = _read_lines(tpath)
        except Exception:
            continue
        parsed_tiles += 1
        n = len(tlines)
        i = 0
        while i < n:
            tag = tlines[i].strip().lower()
            if tag in ("[spline]", "[spline_h]") and i + 11 < n:
                # [spline] / [spline_h]: +2 path, +3 id, +4 prev, +5 next, +6 x, +7 height, +8 y, +9 heading, +10 length, +11 radius
                sli_rel = tlines[i + 2].strip()
                kind, width = classifier.classify_sli(sli_rel)
                if kind != "ignore":
                    lx = _safe_float(tlines[i + 6], 0.0)
                    ly = _safe_float(tlines[i + 8], 0.0)
                    hdg = _safe_float(tlines[i + 9], 0.0)
                    length = _safe_float(tlines[i + 10], 0.0)
                    radius = _safe_float(tlines[i + 11], 0.0)
                    wx, wy = tile_to_world(tx, ty, lx, ly)
                    pts = sample_omsi_arc(wx, wy, hdg, length, radius)
                    if pts:
                        expand_bounds(pts)
                        if kind == "rail":
                            rails.append(pts)
                        else:
                            roads.append({
                                "p": pts,
                                "w": width,
                                "i": 1 if kind == "invis" else 0,
                            })
                i += 12
                continue

            elif tag == "[object]" and i + 10 < n:
                # [object]: +2 path, +3 id, +4 x, +5 y, +6 height, +7 heading, +8 pitch, +9 bank, +10 label count, +11.. labels
                sco_rel = tlines[i + 2].strip()
                oid = _safe_int(tlines[i + 3], 0)
                lx = _safe_float(tlines[i + 4], 0.0)
                ly = _safe_float(tlines[i + 5], 0.0)
                hdg = _safe_float(tlines[i + 7], 0.0)
                lbl_cnt = _safe_int(tlines[i + 10], 0)
                lbl0 = tlines[i + 11].strip() if (lbl_cnt >= 1 and i + 11 < n) else ""

                info = classifier.classify_sco(sco_rel)
                wx, wy = tile_to_world(tx, ty, lx, ly)

                if info["has_tl"]:
                    raw_lights.append((wx, wy, Path(sco_rel).stem))

                if info["is_busstop"] or oid in tt_stop_ids:
                    sname = lbl0.replace("@", " ").strip() if lbl0 else f"Durak #{oid}"
                    if oid > 0 and oid not in stops_map:
                        stops_map[oid] = {
                            "id": oid,
                            "n": sname,
                            "x": round(wx, 1),
                            "y": round(wy, 1),
                            "lines": sorted(stop_lines.get(oid, ())),
                        }
                        expand_bounds([[wx, wy]])

                if info["paths"]:
                    rad_o = math.radians(hdg)
                    cos_o = math.cos(rad_o)
                    sin_o = math.sin(rad_o)
                    for plx, ply, plhdg, plrad, pllen in info["paths"]:
                        # turn by the object heading
                        swx = wx + plx * cos_o + ply * sin_o
                        swy = wy - plx * sin_o + ply * cos_o
                        pts = sample_omsi_arc(swx, swy, hdg + plhdg, pllen, plrad, max_step=10.0)
                        if pts:
                            expand_bounds(pts)
                            roads.append({"p": pts, "w": 6.5, "i": 0})

                i += 11 + max(0, min(lbl_cnt, 32))
                continue

            i += 1

    lights = _cluster_traffic_lights(raw_lights, radius=24.0)
    stops = list(stops_map.values())
    bounds = None
    if max_x > min_x and max_y > min_y:
        bounds = {
            "min_x": round(min_x, 1),
            "min_y": round(min_y, 1),
            "max_x": round(max_x, 1),
            "max_y": round(max_y, 1),
        }

    elapsed_ms = int((time.monotonic() - t0) * 1000)
    result = {
        "schema": CACHE_SCHEMA_VERSION,
        "status": "ready",
        "map_name": map_name or map_dir.name,
        "map_friendly": friendly,
        "map_dir": str(map_dir),
        "cal_sig": cal_sig,
        "world_coords": world_coords,
        "bounds": bounds,
        "roads": roads,
        "rails": rails,
        "stops": stops,
        "lights": lights,
        "lines": {k: sorted(v) for k, v in sorted(lines_meta.items())},
        "stats": {
            "tiles": parsed_tiles,
            "roads": len(roads),
            "rails": len(rails),
            "stops": len(stops),
            "lights": len(lights),
            "ms": elapsed_ms,
        },
        "from_cache": False,
    }

    try:
        tmp = cache_file.with_suffix(".tmp")
        tmp.write_text(json.dumps(result, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        tmp.replace(cache_file)
    except Exception:
        pass

    return result
