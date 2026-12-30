#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Rasthoth
"""AEGIS dispatch server
web page (http + sse), udp receiver on 127.0.0.1, analytics and radio alerts
ports are picked by net_setup.py: first 8090 and 19850, the next free ones if they are taken
standard library only, never controls the bus"""

import argparse
import itertools
import json
import math
import mimetypes
import os
import queue
import random
import re
import signal
import socket
import sys
import threading
import time
from collections import deque
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse

import radio_lang
from aegis_audio import AegisAudioEngine, clean_stop_name, control_name, int_to_tr
import net_setup
from lang import get_lang, num, set_lang, tr
from map_parser import discover_omsi_roots, parse_map_vector

UDP_HOST = "127.0.0.1"
PORTS = {"udp": 0, "http": 0}       # the ones we really got
SERVER_FILE = net_setup.ServerFile()

BASE_DIR = Path(__file__).resolve().parent
STATIC_DIR = BASE_DIR / "static"
CACHE_DIR = BASE_DIR / "cache"

# ---- limits ----
CONGESTION_CELL_M = 45.0
CONGESTION_TTL_S = 22.0
BUNCHING_DIST_M = 220.0
DELAY_WARN_S = 180   # +3 min
DELAY_CRIT_S = 300   # +5 min
CROWD_WARN_PAX = 12

# radio alerts, no spam
RADIO_MIN_GAP_S = 6.0
RADIO_DEFAULT_TTL_S = 6.5
TRANSFER_PAUSE_S = 20.0         # between two connection messages, big stations have many lines
RADIO_LEVEL_PRIO = {"CRIT": 3, "WARN": 2, "INFO": 1}

_ERR_LOG_LOCK = threading.Lock()
_ERR_LOG_LAST = {}


def _log_err_limited(key: str, msg: str, min_interval_s: float = 10.0):
    """log an error at most once per interval"""
    now = time.time()
    with _ERR_LOG_LOCK:
        last = _ERR_LOG_LAST.get(key, 0.0)
        if (now - last) < min_interval_s:
            return
        _ERR_LOG_LAST[key] = now
    try:
        print(f"[AEGIS-ERR] {msg}", file=sys.stderr, flush=True)
    except Exception:
        pass


def get_local_tz_offset_s():
    """utc offset of this pc in seconds"""
    try:
        lt = time.localtime()
        return int(getattr(lt, "tm_gmtoff", None) if getattr(lt, "tm_gmtoff", None) is not None else (
            -time.altzone if (lt.tm_isdst > 0 and time.daylight) else -time.timezone
        ))
    except Exception:
        return 0


# delay as +m:ss
def fmt_delay_tr(sec):
    if sec is None:
        return "--"
    sign = "-" if sec < 0 else "+"
    a = int(round(abs(sec)))
    return f"{sign}{a // 60}:{a % 60:02d}"


# omsi file as lines
def _read_omsi_lines(path: Path):
    raw = path.read_bytes()
    if raw.startswith(b"\xff\xfe") or raw.startswith(b"\xfe\xff"):
        return raw.decode("utf-16", errors="ignore").splitlines()
    try:
        return raw.decode("utf-8-sig").splitlines()
    except UnicodeDecodeError:
        return raw.decode("cp1252", errors="ignore").splitlines()


# count seats and standing places
def _parse_passengercabin_cfg(cfg_path: Path):
    seated = 0
    standing = 0
    try:
        lines = _read_omsi_lines(cfg_path)
    except Exception:
        return 0, 0
    n = len(lines)
    i = 0
    while i < n:
        if lines[i].strip().lower() == "[passpos]":
            nums = []
            j = i + 1
            while j < n and len(nums) < 4:
                s = lines[j].strip()
                if s.startswith("["):
                    break
                if s != "":
                    try:
                        nums.append(float(s.replace(",", ".")))
                    except ValueError:
                        pass
                j += 1
            if len(nums) >= 4:
                if nums[3] > 0.0:
                    seated += 1
                else:
                    standing += 1
            i = j
            continue
        i += 1
    return seated, standing


def resolve_bus_capacity(bus_file: str):
    """capacity of the bus with its trailer"""
    if not bus_file:
        return None
    cleaned = bus_file.strip().replace("/", os.sep).replace("\\", os.sep)
    roots = discover_omsi_roots()
    main_path = None
    for root in roots:
        cand = root / cleaned
        if cand.is_file():
            main_path = cand
            break
    if main_path is None:
        return None

    bus_dir = main_path.parent
    total_seated = 0
    total_standing = 0
    visited = set()
    queue_files = [main_path]

    while queue_files and len(visited) < 5:
        cur = queue_files.pop(0)
        key = str(cur.resolve()).lower()
        if key in visited or not cur.is_file():
            continue
        visited.add(key)
        try:
            lines = _read_omsi_lines(cur)
        except Exception:
            continue
        n = len(lines)
        for i in range(n):
            tag = lines[i].strip().lower()
            if tag == "[passengercabin]":
                j = i + 1
                while j < n and lines[j].strip() == "":
                    j += 1
                if j < n:
                    rel_cfg = lines[j].strip().replace("/", os.sep).replace("\\", os.sep)
                    if rel_cfg and not rel_cfg.startswith("["):
                        cfg_path = bus_dir / rel_cfg
                        if cfg_path.is_file():
                            st, sd = _parse_passengercabin_cfg(cfg_path)
                            total_seated += st
                            total_standing += sd
            elif tag == "[couple_back]":
                j = i + 1
                while j < n and lines[j].strip() == "":
                    j += 1
                if j < n:
                    rel_tr = lines[j].strip().replace("/", os.sep).replace("\\", os.sep)
                    if rel_tr and not rel_tr.startswith("["):
                        tr_path = bus_dir / rel_tr
                        if tr_path.is_file():
                            queue_files.append(tr_path)

    total = total_seated + total_standing
    if total <= 0:
        return None
    return {
        "bus_file": bus_file,
        "total": total,
        "seated": total_seated,
        "standing": total_standing,
        "sections": len(visited),
    }


class RadioAlertEngine:
    """decides when the dispatcher says something
    writes alerts.json only when there is a new alert"""

    def __init__(self, default_data_dir: Path):
        self.data_dir = default_data_dir
        self.file = None                   # net_setup.LiveFile of alerts.json
        self.next_id = 1
        self.history = deque(maxlen=5)     # last 5 alerts
        self.removals = deque(maxlen=8)    # vehicles the web page wants off the road
        self.pending = []                  # (prio, ts, alert)
        self.cooldowns = {}                # (category, key) -> end time
        self.last_emit_ts = 0.0
        self.last_transfer_ts = -1e9
        self.initialized_dir = None
        self.bus_cap = None                # {bus_file, total, seated, standing}
        self.tts_active = False            # python speaks, lua stays quiet

        # state of the triggers
        self.traffic_jam_sec = 0.0
        self.asr_hits = deque(maxlen=16)
        self.air_low_sec = 0.0
        self.eng_hot_sec = 0.0
        self.speeding_sec = 0.0
        self.sched_latched = {"late_3": False, "late_5": False, "early_90": False}
        self.last_crash_seen = None
        self.trip = None                   # (line, tour, terminus) and the first stop of it
        self.trip_first = None
        self.trip_running = False          # True after the first stop
        self.clock_last = None             # (game clock, real time) of the last check
        self.clock_jump_ts = -1e9          # when the player last moved the game clock
        self.air_was_ok = False            # tank was full once with this bus

    def new_bus(self):
        self.air_was_ok = False
        self.air_low_sec = 0.0

    # folder where lua reads alerts.json
    def set_data_dir(self, path_str):
        if not path_str:
            return
        try:
            p = Path(path_str)
            if p != self.data_dir or self.initialized_dir != p:
                self.data_dir = p
                self.initialized_dir = p
                # start clean so lua gets no old alerts
                self._write_atomic()
        except Exception:
            pass

    def set_bus_cap(self, cap_dict):
        if cap_dict == self.bus_cap:
            return
        self.bus_cap = cap_dict
        if self.initialized_dir is not None or self.data_dir is not None:
            self._write_atomic()

    def set_tts_active(self, active: bool):
        active = bool(active)
        if active == self.tts_active:
            return
        self.tts_active = active
        if self.initialized_dir is not None or self.data_dir is not None:
            self._write_atomic()

    # write alerts.json in one go
    def _write_atomic(self):
        try:
            target = self.data_dir / "alerts.json"
            if self.file is None or self.file.path != target:
                if self.file is not None:
                    self.file.close()
                self.file = net_setup.LiveFile(target)
            payload = {
                "tz_offset_s": get_local_tz_offset_s(),
                "updated_ts": round(time.time(), 2),
                "tts_active": bool(self.tts_active),
                "bus_cap": self.bus_cap,
                "alerts": list(self.history),
                "remove": [r for r in self.removals if time.time() - r["ts"] < 12.0],
            }
            self.file.write(payload)
            return True
        except Exception:
            return False

    # lua takes the vehicle off the road and tells us if it worked
    def remove_vehicle(self, vid):
        now = time.time()
        self.removals.append({"k": f"{int(now * 1000)}-{vid}", "id": vid, "ts": round(now, 2)})
        return self._write_atomic()

    # add an alert if it is not on cooldown
    def enqueue(self, now, level, category, target_key, title, message, cooldown_s, ttl=RADIO_DEFAULT_TTL_S, x=None, y=None, speech_meta=None):
        ckey = (category, str(target_key))
        if self.cooldowns.get(ckey, 0.0) > now:
            return False
        # same alert is already waiting
        for _, _, item in self.pending:
            if item["_ckey"] == ckey:
                return False
        prio = RADIO_LEVEL_PRIO.get(level, 1)
        self.pending.append((
            prio,
            now,
            {
                "level": level,
                "category": category,
                "title": title,
                "message": message,
                "ttl": round(float(ttl), 1),
                "_ckey": ckey,
                "_cd": float(cooldown_s),
                "_x": x,
                "_y": y,
                "_speech_meta": speech_meta,
            },
        ))
        return True

    def flush_due(self, now):
        """send at most one alert, 6 s apart"""
        if not self.pending:
            return None
        # drop alerts older than 12 s
        self.pending = [(p, t, it) for (p, t, it) in self.pending if (now - t) <= 12.0]
        if not self.pending:
            return None

        # most important first, then oldest
        self.pending.sort(key=lambda item: (-item[0], item[1]))
        top_prio = self.pending[0][0]
        min_gap = 3.0 if (top_prio >= 3 and self.last_emit_ts > 0) else RADIO_MIN_GAP_S
        if self.last_emit_ts > 0.0 and (now - self.last_emit_ts) < min_gap:
            return None

        _p, _t, raw = self.pending.pop(0)
        ckey = raw.pop("_ckey")
        cd = raw.pop("_cd")
        ax = raw.pop("_x", None)
        ay = raw.pop("_y", None)
        smeta = raw.pop("_speech_meta", None)

        if self.cooldowns.get(ckey, 0.0) > now:
            return None

        self.cooldowns[ckey] = now + cd
        self.last_emit_ts = now
        if raw["category"] == "transfer":
            self.last_transfer_ts = now
        alert = {
            "id": self.next_id,
            "ts": round(now, 2),
            "level": raw["level"],
            "category": raw["category"],
            "title": raw["title"],
            "message": raw["message"],
            "ttl": raw["ttl"],
        }
        self.next_id += 1
        self.history.append(alert)
        self._write_atomic()
        return alert, ax, ay, smeta

    # crash reported by the game
    def on_crash_event(self, now, energy_kj, x, y):
        if energy_kj is not None and energy_kj >= 12.0:
            self.enqueue(
                now, "CRIT", "health", "crash",
                tr("VEHICLE DAMAGE"),
                tr("Strong impact recorded ({kj} kJ) · Check the bus", kj=num(energy_kj)),
                cooldown_s=30.0, ttl=7.0, x=x, y=y,
                speech_meta={
                    "category": "health",
                    "subtype": "crash",
                    "energy_kj": round(float(energy_kj), 1),
                },
            )

    def on_red_light_event(self, now, spd, x, y, line=None):
        """red light reported by the game"""
        try:
            spd_val = abs(float(spd)) if spd is not None else None
        except Exception:
            spd_val = None
        if spd_val is not None and spd_val < 2.0:
            return
        self.enqueue(
            now, "WARN", "violation", "red_light",
            tr("RED LIGHT VIOLATION"),
            tr("Red light violation recorded · Watch the signals"),
            cooldown_s=120.0, ttl=6.5, x=x, y=y,
            speech_meta={
                "category": "violation",
                "subtype": "red_light",
                "spd_kmh": int(round(spd_val)) if spd_val is not None else None,
                "line": str(line).strip() if line else None,
            },
        )

    def evaluate(self, hub, now):
        """check all triggers, once per second"""
        ego = hub.ego
        if not ego or ego.get("x") is None or ego.get("y") is None:
            return None
        if not hub.meta:
            return None  # language not known yet

        ex = float(ego["x"])
        ey = float(ego["y"])
        hdg = float(ego.get("hdg") or 0.0)
        spd = abs(float(ego.get("spd") or 0.0))
        hr = math.radians(hdg)
        fx, fy = math.sin(hr), math.cos(hr)
        rx, ry = fy, -fx

        ego_line = str(ego.get("line") or "").strip()
        ego_term = str(ego.get("terminus") or "").strip()
        next_stop = str(ego.get("next_stop") or "").strip()
        next_id = ego.get("next_id")
        next_dist = ego.get("next_dist")
        at_stop = bool(ego.get("at_stop"))

        # after a jump of the game clock the game needs up to a minute to put the people out
        m = re.match(r"(\d+):(\d+):(\d+)", str(ego.get("clock") or ""))
        if m:
            clock = int(m[1]) * 3600 + int(m[2]) * 60 + int(m[3])
            if self.clock_last is not None:
                gone = (clock - self.clock_last[0] + 43200) % 86400 - 43200
                if abs(gone - (now - self.clock_last[1])) > 60:
                    self.clock_jump_ts = now
            self.clock_last = (clock, now)

        # no "you are early" while we wait for the departure
        trip = (ego_line, ego.get("tour"), ego_term)
        if trip != self.trip:
            self.trip, self.trip_first, self.trip_running = trip, next_id or next_stop, False
        elif (next_id or next_stop) != self.trip_first:
            self.trip_running = True

        # position and waiting people of a stop
        static_stops = (hub.map_data or {}).get("stops") or []
        static_by_id = {s["id"]: s for s in static_stops if "id" in s}

        def find_stop_coords(sid, sname):
            st = hub.stops_live.get(sid) if sid is not None else None
            if st and st.get("x") is not None:
                return float(st["x"]), float(st["y"]), st.get("w")
            ss = static_by_id.get(sid) if sid is not None else None
            if ss:
                # not in the live list: we do not know who waits there, the stop across the road is another one
                return float(ss["x"]), float(ss["y"]), None
            if sname:
                low = sname.lower()
                for ls in hub.stops_live.values():
                    if (ls.get("n") or "").lower() == low and ls.get("x") is not None:
                        return float(ls["x"]), float(ls["y"]), ls.get("w")
            return None, None, None

        # ---- 1. next stop info, 150-220 m before ----
        if next_stop and (not at_stop) and next_dist is not None and 150.0 <= next_dist <= 220.0 and spd >= 3.0:
            sx, sy, waiting = find_stop_coords(next_id, next_stop)
            dist_i = int(round(next_dist))
            if ego.get("next_wait") is not None:
                waiting = int(ego["next_wait"])     # asked just now, the list is up to 5 s old
            if waiting == 0 and now - self.clock_jump_ts < 75.0:
                waiting = None                      # nobody there yet, that does not mean nobody comes
            if waiting is not None:
                if waiting >= CROWD_WARN_PAX:
                    lvl = "WARN"
                    subtype = "crowded"
                    msg = tr("{stop} · {n} passengers waiting (crowded)", stop=next_stop, n=waiting)
                elif waiting > 0:
                    lvl = "INFO"
                    subtype = "waiting"
                    msg = (tr("{stop} · 1 passenger waiting", stop=next_stop) if waiting == 1
                           else tr("{stop} · {n} passengers waiting", stop=next_stop, n=waiting))
                else:
                    lvl = "INFO"
                    subtype = "empty"
                    msg = tr("{stop} · Nobody waiting (0 passengers)", stop=next_stop)
            else:
                lvl = "INFO"
                subtype = "distance"
                msg = tr("{stop} · ~{m} m to go", stop=next_stop, m=dist_i)
            self.enqueue(
                now, lvl, "stop_brief", next_id or next_stop,
                tr("NEXT STOP BRIEFING"), msg, cooldown_s=120.0, ttl=6.0, x=sx or ex, y=sy or ey,
                speech_meta={
                    "category": "stop_brief",
                    "subtype": subtype,
                    "stop_name": next_stop,
                    "passengers": waiting,
                    "dist_m": dist_i,
                    "line": ego_line or None,
                },
            )

        # ---- 2. traffic, 150-500 m ahead ----
        if spd >= 8.0:
            slow_dists = []
            slow_spds = []
            seen_ids = set()
            for v in list(hub.traffic) + list(hub.fleet):
                vid = v.get("id")
                vx, vy = v.get("x"), v.get("y")
                if vx is None or vy is None or vid in seen_ids:
                    continue
                seen_ids.add(vid)
                dx = vx - ex
                dy = vy - ey
                fwd = dx * fx + dy * fy
                if fwd < 150.0 or fwd > 500.0:
                    continue
                lat = abs(dx * rx + dy * ry)
                if lat > 28.0:
                    continue
                vh = v.get("h")
                if vh is not None and angle_diff_deg(hdg, float(vh)) > 55.0:
                    continue
                vspd = abs(float(v.get("v") or 0.0))
                if vspd < 10.0:
                    slow_dists.append(fwd)
                    slow_spds.append(vspd)

            is_red_ahead_near = (
                hub.live_light is not None
                and hub.live_light.get("aspect") in ("red", "red_yellow")
                and (hub.live_light.get("dist") or 999.0) < 90.0
            )
            span_m = (max(slow_dists) - min(slow_dists)) if len(slow_dists) >= 2 else 0.0
            jam_candidate = (
                (len(slow_dists) >= 3 and not (is_red_ahead_near and len(slow_dists) < 5))
                or (len(slow_dists) >= 5 and span_m >= 35.0)
            )
            if jam_candidate:
                self.traffic_jam_sec = min(12.0, self.traffic_jam_sec + 1.0)
            else:
                self.traffic_jam_sec = max(0.0, self.traffic_jam_sec - 2.0)

            n_slow_d = len(slow_dists)
            n_slow_s = len(slow_spds)
            if jam_candidate and n_slow_d > 0 and n_slow_s > 0 and (
                self.traffic_jam_sec >= 8.0 or (n_slow_d >= 5 and self.traffic_jam_sec >= 4.0)
            ):
                avg_d = int(round(sum(slow_dists) / n_slow_d))
                avg_v = int(round(sum(slow_spds) / n_slow_s))
                jx = ex + avg_d * fx
                jy = ey + avg_d * fy
                sec_key = f"{int(jx // 120)}_{int(jy // 120)}"
                self.enqueue(
                    now, "WARN", "traffic", sec_key,
                    tr("HEAVY TRAFFIC"),
                    tr("Traffic jam ahead · ~{m} m, average {v} km/h ({n} vehicles)", m=avg_d, v=avg_v, n=n_slow_d),
                    cooldown_s=120.0, ttl=6.5, x=round(jx, 1), y=round(jy, 1),
                    speech_meta={
                        "category": "traffic",
                        "subtype": "jam",
                        "dist_m": avg_d,
                        "avg_kmh": avg_v,
                        "veh_count": n_slow_d,
                        "line": ego_line or None,
                    },
                )
        else:
            self.traffic_jam_sec = max(0.0, self.traffic_jam_sec - 1.0)

        # ---- 3. transfer, only at our own next stop. any other stop nearby can be a break place, nobody changes there ----
        target_stops = []  # (id, name, x, y)
        if next_stop and (at_stop or (next_dist is not None and next_dist <= 350.0)):
            sx, sy, _ = find_stop_coords(next_id, next_stop)
            if sx is not None:
                target_stops.append((next_id, next_stop, sx, sy))

        if (target_stops and hub.fleet and now - self.last_transfer_ts >= TRANSFER_PAUSE_S
                and not any(it["category"] == "transfer" for _, _, it in self.pending)):
            tsid, tsname, tsx, tsy = target_stops[0]
            for b in hub.fleet:
                bln = str(b.get("ln") or "").strip()
                if not bln or (ego_line and bln == ego_line) or b.get("done"):
                    continue
                bx, by = b.get("x"), b.get("y")
                if bx is None or by is None:
                    continue
                d_to_stop = math.hypot(bx - tsx, by - tsy)
                if d_to_stop > 520.0:
                    continue
                is_at = bool(b.get("at")) and (d_to_stop <= 50.0 or (tsid is not None and b.get("stp") == tsid))
                if is_at:
                    if self.enqueue(
                        now, "INFO", "transfer", bln,
                        tr("CONNECTION"),
                        tr("Line {line} has arrived at {stop} · A short wait is advised", line=bln, stop=tsname),
                        cooldown_s=150.0, ttl=6.5, x=tsx, y=tsy,
                        speech_meta={
                            "category": "transfer",
                            "subtype": "arrived",
                            "stop_name": tsname,
                            "target_line": bln,
                            "line": ego_line or None,
                        },
                    ):
                        break
                elif (tsid is not None and b.get("stp") == tsid) or d_to_stop <= 260.0:
                    bv = max(float(b.get("v") or 0.0), 18.0)
                    bv_mps = bv / 3.6
                    eta = int(round(d_to_stop / bv_mps)) if bv_mps > 0.1 else 999
                    if 15 <= eta <= 90:
                        # are we driving towards it
                        bh = b.get("h")
                        toward = True
                        if bh is not None and d_to_stop > 35.0:
                            brg = (math.degrees(math.atan2(tsx - bx, tsy - by)) + 360.0) % 360.0
                            toward = angle_diff_deg(float(bh), brg) <= 65.0
                        if toward:
                            if self.enqueue(
                                now, "INFO", "transfer", bln,
                                tr("CONNECTION"),
                                tr("Line {line} will be at {stop} in ~{s} s", line=bln, stop=tsname, s=eta),
                                cooldown_s=150.0, ttl=6.5, x=tsx, y=tsy,
                                speech_meta={
                                    "category": "transfer",
                                    "subtype": "eta",
                                    "stop_name": tsname,
                                    "target_line": bln,
                                    "eta_s": eta,
                                    "line": ego_line or None,
                                },
                            ):
                                break

        # ---- 4. bunching: same line < 250 m ahead or < 220 m behind ----
        if ego_line and spd >= 4.0 and hub.fleet:
            for b in hub.fleet:
                if str(b.get("ln") or "").strip() != ego_line or b.get("done"):
                    continue
                bx, by = b.get("x"), b.get("y")
                if bx is None or by is None:
                    continue
                bterm = str(b.get("term") or "").strip()
                if ego_term and bterm and bterm != ego_term:
                    continue
                bh = b.get("h")
                if not (ego_term and bterm) and bh is not None and angle_diff_deg(hdg, float(bh)) > 65.0:
                    continue
                dx, dy = bx - ex, by - ey
                dist = math.hypot(dx, dy)
                if dist < 15.0 or dist > 250.0:
                    continue
                fwd = dx * fx + dy * fy
                bdel = fmt_delay_tr(b.get("del"))
                dist_i = int(round(dist))
                if fwd > 12.0 and dist <= 250.0:
                    self.enqueue(
                        now, "WARN", "bunching", f"{ego_line}:{b.get('id')}:ahead",
                        tr("LINE {line} BUNCHING", line=ego_line),
                        tr("Bus ahead at {m} m ({d}) · Slow down a little", m=dist_i, d=bdel),
                        cooldown_s=150.0, ttl=6.5, x=bx, y=by,
                        speech_meta={
                            "category": "bunching",
                            "subtype": "ahead",
                            "heading_rel": "ahead",
                            "line": ego_line,
                            "dist_m": dist_i,
                            "delay_s": b.get("del"),
                        },
                    )
                elif fwd < -12.0 and dist <= 220.0:
                    self.enqueue(
                        now, "WARN", "bunching", f"{ego_line}:{b.get('id')}:behind",
                        tr("LINE {line} PACE COACH", line=ego_line),
                        tr("Bus behind came up to {m} m ({d}) · Keep your pace", m=dist_i, d=bdel),
                        cooldown_s=150.0, ttl=6.5, x=bx, y=by,
                        speech_meta={
                            "category": "bunching",
                            "subtype": "behind",
                            "heading_rel": "behind",
                            "line": ego_line,
                            "dist_m": dist_i,
                            "delay_s": b.get("del"),
                        },
                    )

        # ---- 5. early / late, said once per limit ----
        edel = ego.get("delay")
        if ego_line and edel is not None:
            edel = float(edel)
            # +5:00 critical
            if edel >= 300.0 and not self.sched_latched["late_5"]:
                self.sched_latched["late_5"] = True
                self.sched_latched["late_3"] = True
                self.enqueue(
                    now, "CRIT", "schedule", "late_5",
                    tr("CRITICAL DELAY"),
                    tr("Line {line} {d} late · Keep the stops short", line=ego_line, d=fmt_delay_tr(edel)),
                    cooldown_s=180.0, ttl=7.0, x=ex, y=ey,
                    speech_meta={
                        "category": "schedule",
                        "subtype": "late_crit",
                        "line": ego_line,
                        "delay_s": int(round(edel)),
                    },
                )
            elif edel < 240.0:
                self.sched_latched["late_5"] = False

            # +3:00 warning
            if 180.0 <= edel < 300.0 and not self.sched_latched["late_3"]:
                self.sched_latched["late_3"] = True
                self.enqueue(
                    now, "WARN", "schedule", "late_3",
                    tr("DELAY NOTICE"),
                    tr("Line {line} is now {d} late", line=ego_line, d=fmt_delay_tr(edel)),
                    cooldown_s=180.0, ttl=6.0, x=ex, y=ey,
                    speech_meta={
                        "category": "schedule",
                        "subtype": "late_warn",
                        "line": ego_line,
                        "delay_s": int(round(edel)),
                    },
                )
            elif edel < 130.0:
                self.sched_latched["late_3"] = False

            # -1:30 early
            if edel <= -90.0 and self.trip_running and not self.sched_latched["early_90"]:
                self.sched_latched["early_90"] = True
                self.enqueue(
                    now, "WARN", "schedule", "early_90",
                    tr("YOU ARE EARLY"),
                    tr("{d} ahead of the timetable · Wait at the next stop", d=fmt_delay_tr(edel)),
                    cooldown_s=180.0, ttl=6.5, x=ex, y=ey,
                    speech_meta={
                        "category": "schedule",
                        "subtype": "early",
                        "line": ego_line,
                        "delay_s": int(round(edel)),
                    },
                )
            elif edel > -45.0:
                self.sched_latched["early_90"] = False
        else:
            self.sched_latched = {"late_3": False, "late_5": False, "early_90": False}

        # ---- 6. vehicle health: slip, air pressure, engine heat ----
        if ego.get("asr"):
            self.asr_hits.append(now)
        while self.asr_hits and (now - self.asr_hits[0]) > 20.0:
            self.asr_hits.popleft()
        if len(self.asr_hits) >= 3:
            self.asr_hits.clear()
            self.enqueue(
                now, "WARN", "health", "slip",
                tr("SLIPPERY ROAD"),
                tr("Slippery road here · Repeated loss of grip (ASR)"),
                cooldown_s=90.0, ttl=6.5, x=ex, y=ey,
                speech_meta={
                    "category": "health",
                    "subtype": "slip",
                    "line": ego_line or None,
                },
            )

        air_bar = ego.get("air_bar")
        if air_bar is not None:
            air_bar = float(air_bar)
            if air_bar >= 6.4:
                self.air_was_ok = True
            # a cold bus has to fill the tank first, that is no emergency while it stands
            if (spd > 5.0 and air_bar < 6.4) or (self.air_was_ok and 0.2 < air_bar < 5.6):
                self.air_low_sec += 1.0
                if self.air_low_sec >= 3.0:
                    self.enqueue(
                        now, "CRIT", "health", "air_low",
                        tr("LOW BRAKE AIR"),
                        tr("Brake air pressure {bar} bar · Wait for the compressor", bar=num(air_bar)),
                        cooldown_s=90.0, ttl=7.0, x=ex, y=ey,
                        speech_meta={
                            "category": "health",
                            "subtype": "air_low",
                            "air_bar": round(air_bar, 1),
                            "line": ego_line or None,
                        },
                    )
            else:
                self.air_low_sec = 0.0

        eng_temp = ego.get("eng_temp")
        if eng_temp is not None:
            eng_temp = float(eng_temp)
            if eng_temp >= 98.0:
                self.eng_hot_sec += 1.0
                if self.eng_hot_sec >= 4.0:
                    self.enqueue(
                        now, "CRIT", "health", "eng_hot",
                        tr("ENGINE TOO HOT"),
                        tr("Engine temperature {t} °C · Reduce the load, check the cooling", t=num(eng_temp, 0)),
                        cooldown_s=120.0, ttl=7.0, x=ex, y=ey,
                        speech_meta={
                            "category": "health",
                            "subtype": "eng_hot",
                            "eng_temp": int(round(eng_temp)),
                            "line": ego_line or None,
                        },
                    )
            else:
                self.eng_hot_sec = 0.0

        # ---- 7. speeding: limit + 12 or > 68 without limit, for 4 s, 180 s cooldown ----
        raw_lim = ego.get("spd_lim")
        try:
            lim_val = float(raw_lim) if raw_lim is not None else None
        except Exception:
            lim_val = None
        if lim_val is not None and lim_val > 0.0:
            over_thresh = lim_val + 12.0
        else:
            lim_val = None
            over_thresh = 68.0
        if spd > over_thresh:
            self.speeding_sec += 1.0
            if self.speeding_sec >= 4.0:
                self.speeding_sec = 0.0
                sp_i = int(round(spd))
                lim_i = int(round(lim_val)) if lim_val is not None else None
                msg_spd = (
                    tr("Speed {v} km/h (limit {lim} km/h) · Slow down", v=sp_i, lim=lim_i)
                    if lim_i is not None
                    else tr("Speed {v} km/h · Slow down", v=sp_i)
                )
                self.enqueue(
                    now, "WARN", "violation", "speeding",
                    tr("SPEEDING"),
                    msg_spd,
                    cooldown_s=180.0, ttl=6.0, x=ex, y=ey,
                    speech_meta={
                        "category": "violation",
                        "subtype": "speeding",
                        "spd_kmh": sp_i,
                        "spd_lim": lim_i,
                        "line": ego_line or None,
                    },
                )
        else:
            self.speeding_sec = max(0.0, self.speeding_sec - 1.5)

        return self.flush_due(now)


# ---- shared radio: talk of other buses, never written to alerts.json ----
SHARED_FREQ_WINDOWS_S = {
    "low": (240.0, 360.0),      # 4-6 min
    "normal": (120.0, 240.0),   # 2-4 min
    "high": (60.0, 120.0),      # 1-2 min
}


# digits of the bus number
def _bus_num_clean(bus: dict) -> str:
    raw = str(bus.get("num") or "").strip()
    digits = "".join(ch for ch in raw if ch.isdigit())
    if digits:
        return digits[-4:]
    bid = bus.get("id")
    try:
        return str((abs(int(bid)) % 890) + 105)
    except Exception:
        return "214"


# bus number as spoken words
def _speak_bus_num(num_str: str, lang: str) -> str:
    try:
        n = int(num_str)
    except Exception:
        return num_str
    if lang == "tr":
        return int_to_tr(n)
    return str(n)


class SharedRadioEngine:
    """radio talk about real ai buses on the map, only sound and web page"""

    def __init__(self):
        self.stuck_sec = {}            # bus -> seconds stuck away from a stop
        self.dwell_sec = {}            # bus -> seconds at a stop
        self.pass_bus_cd = {}          # bus -> end of cooldown (10 min)
        self.last_pass_ts = 0.0        # last greeting (90 s cooldown)
        self.event_cd = {}             # key -> end time
        self.last_shared_ts = 0.0
        self.next_ambient_ts = 0.0
        self._last_mode = None
        self._last_pool_idx = {}

    # random line, not the same twice
    def _pick(self, key: str, items):
        if not items:
            return ""
        last = self._last_pool_idx.get(key, -1)
        idxs = [i for i in range(len(items)) if i != last] or [0]
        ch = random.choice(idxs)
        self._last_pool_idx[key] = ch
        return items[ch]

    # when the next talk may come
    def _schedule_next_ambient(self, now: float, mode: str):
        lo, hi = SHARED_FREQ_WINDOWS_S.get(mode, SHARED_FREQ_WINDOWS_S["normal"])
        self.next_ambient_ts = now + random.uniform(lo, hi)

    # name of the closest stop
    def _stop_name_near(self, hub, x: float, y: float, stp_id=None) -> str:
        if stp_id is not None:
            ls = hub.stops_live.get(stp_id)
            if ls and ls.get("n"):
                return clean_stop_name(ls["n"])
        best_n = ""
        best_d = 140.0
        for ls in hub.stops_live.values():
            lx, ly = ls.get("x"), ls.get("y")
            if lx is None or ly is None or not ls.get("n"):
                continue
            d = math.hypot(lx - x, ly - y)
            if d < best_d:
                best_d = d
                best_n = clean_stop_name(ls["n"])
        if best_n:
            return best_n
        for ss in ((hub.map_data or {}).get("stops") or []):
            sx, sy = ss.get("x"), ss.get("y")
            if sx is None or sy is None or not ss.get("n"):
                continue
            d = math.hypot(sx - x, sy - y)
            if d < best_d:
                best_d = d
                best_n = clean_stop_name(ss["n"])
        return best_n

    # slow traffic ahead of a bus
    def _is_road_congested_ahead(self, hub, ex: float, ey: float, hdg: float) -> bool:
        hr = math.radians(hdg)
        fx, fy = math.sin(hr), math.cos(hr)
        slow_cnt = 0
        for v in hub.traffic:
            vx, vy = v.get("x"), v.get("y")
            if vx is None or vy is None:
                continue
            dx, dy = vx - ex, vy - ey
            fwd = dx * fx + dy * fy
            if 40.0 <= fwd <= 380.0 and abs(float(v.get("v") or 0.0)) < 10.0:
                slow_cnt += 1
        return slow_cnt >= 3

    # name of the speaker
    def _speaker_label(self, bus_num: str, line: str, lang: str) -> str:
        ln = f" ({line})" if line else ""
        if lang in radio_lang.LANGS:
            return radio_lang.bus_label(lang, bus_num) + ln
        if lang == "de":
            return f"Wagen {bus_num}{ln}"
        if lang == "en":
            return f"Bus {bus_num}{ln}"
        return f"Araç {bus_num}{ln}"

    def evaluate(self, hub, now: float):
        """check the 5 triggers once per second, returns (turns, category) or None"""
        audio = hub.audio
        with audio._lock:
            mode = audio.prefs.get("shared_freq", "normal")
            lang = audio.prefs.get("language", "en")
            can_play = bool(
                audio.output_ok
                and audio.prefs.get("enabled", True)
                and (not audio.prefs.get("muted", False))
                and (not audio.game_muted)
                and mode != "off"
            )
            last_spoken_ts = audio.last_spoken_ts

        if mode != self._last_mode:
            self._last_mode = mode
            if mode in SHARED_FREQ_WINDOWS_S:
                # first talk after start or mode change
                lo, hi = SHARED_FREQ_WINDOWS_S[mode]
                self.next_ambient_ts = now + random.uniform(lo * 0.55, hi * 0.85)

        ego = hub.ego
        if not can_play or not ego or ego.get("x") is None or ego.get("y") is None:
            return None

        ex, ey = float(ego["x"]), float(ego["y"])
        ehdg = float(ego.get("hdg") or 0.0)
        espd = abs(float(ego.get("spd") or 0.0))

        # update the stuck and stop timers
        active_fleet_ids = set()
        for b in hub.fleet:
            bid = b.get("id")
            if bid is None:
                continue
            active_fleet_ids.add(bid)
            if b.get("done"):
                self.stuck_sec.pop(bid, None)
                self.dwell_sec.pop(bid, None)
                continue
            bv = abs(float(b.get("v") or 0.0))
            if b.get("at"):
                self.dwell_sec[bid] = self.dwell_sec.get(bid, 0.0) + 1.0
                self.stuck_sec[bid] = 0.0
            else:
                self.dwell_sec[bid] = 0.0
                if bv < 5.0:
                    self.stuck_sec[bid] = self.stuck_sec.get(bid, 0.0) + 1.0
                else:
                    self.stuck_sec[bid] = max(0.0, self.stuck_sec.get(bid, 0.0) - 2.0)

        for bid in list(self.stuck_sec.keys()):
            if bid not in active_fleet_ids:
                self.stuck_sec.pop(bid, None)
                self.dwell_sec.pop(bid, None)

        # never talk over someone
        if audio.is_busy_or_queued():
            return None
        if last_spoken_ts > 0.0 and (now - last_spoken_ts) < 12.0:
            return None
        if hub.radio.last_emit_ts > 0.0 and (now - hub.radio.last_emit_ts) < 14.0:
            return None

        disp_lbl = control_name(lang)

        # ---- 1. greeting when two buses pass, < 35 m, both > 8 km/h ----
        if espd > 8.0 and (now - self.last_pass_ts) >= 90.0:
            fleet_by_id = {b.get("id"): b for b in hub.fleet if b.get("id") is not None}
            passing_cand = None
            best_d = 35.0
            # fresh traffic list plus fleet
            candidates = []
            seen_p = set()
            for v in hub.traffic:
                if v.get("k") in ("bus", "timetable_bus"):
                    vid = v.get("id")
                    if vid is not None:
                        seen_p.add(vid)
                        fb = fleet_by_id.get(vid, {})
                        candidates.append({
                            "id": vid,
                            "x": v.get("x"),
                            "y": v.get("y"),
                            "h": v.get("h"),
                            "v": v.get("v"),
                            "ln": fb.get("ln") or v.get("ln") or "",
                            "num": fb.get("num"),
                        })
            for b in hub.fleet:
                bid = b.get("id")
                if bid is not None and bid not in seen_p:
                    candidates.append(b)

            for c in candidates:
                cid = c.get("id")
                cx, cy = c.get("x"), c.get("y")
                if cid is None or cx is None or cy is None:
                    continue
                if self.pass_bus_cd.get(cid, 0.0) > now:
                    continue
                cv = abs(float(c.get("v") or 0.0))
                if cv <= 8.0:
                    continue
                d = math.hypot(float(cx) - ex, float(cy) - ey)
                if 2.0 <= d < best_d:
                    ch = c.get("h")
                    # coming towards us or same direction
                    if ch is None or angle_diff_deg(ehdg, float(ch)) >= 115.0 or angle_diff_deg(ehdg, float(ch)) <= 50.0:
                        best_d = d
                        passing_cand = (c, d)

            if passing_cand is not None:
                c, dist_m = passing_cand
                cid = c["id"]
                bnum = _bus_num_clean(c)
                snum = _speak_bus_num(bnum, lang)
                bln = str(c.get("ln") or "").strip()
                congested = self._is_road_congested_ahead(hub, ex, ey, ehdg)
                if lang in radio_lang.LANGS:
                    txt = radio_lang.talk(lang, "pass_jam" if congested else "pass_clear", snum)
                elif lang == "de":
                    if congested:
                        txt = self._pick("de:pass_jam", [
                            f"Moin Kollege, Wagen {snum} gerade vorbei. Die Kreuzung vor dir staut sich etwas, aufpassen.",
                            f"Hallo Kollege, hier {snum}. Weiter vorn hängt der Verkehr, halt etwas Abstand.",
                        ])
                    else:
                        txt = self._pick("de:pass_clr", [
                            f"Moin Kollege, Wagen {snum}, freie Fahrt da vorn.",
                            f"Schöne Schicht Kollege, {snum} ist eben durch, vorne alles frei.",
                            f"Grüß dich Kollege, Wagen {snum} vorbei, der Abschnitt vor dir läuft sauber.",
                        ])
                elif lang == "en":
                    if congested:
                        txt = self._pick("en:pass_jam", [
                            f"Evening mate, bus {snum} passing. Junction ahead is backing up a bit, watch your approach.",
                            f"Alright driver, {snum} here. Traffic's getting sticky just up ahead, keep an eye out.",
                        ])
                    else:
                        txt = self._pick("en:pass_clr", [
                            f"Evening mate, bus {snum} passing, road ahead looks clear.",
                            f"Good shift mate, {snum} just passed you, smooth sailing up front.",
                            f"Alright driver, bus {snum} here, clear run ahead of you.",
                        ])
                else:
                    if congested:
                        txt = self._pick("tr:pass_jam", [
                            f"İyi nöbetler üstad, {snum} geçti yanından, ilerideki kavşak biraz şişmiş, dikkat et.",
                            f"Kolay gelsin kaptan, {snum} burası, ön taraf biraz ağır akıyor, bilgin olsun.",
                        ])
                    else:
                        txt = self._pick("tr:pass_clr", [
                            f"Kolay gelsin kaptan, {snum} geçti yanından, ön taraf açık.",
                            f"İyi nöbetler kaptan, {snum} burası, ilerisi rahat, kazasız sürüşler.",
                            f"Selamlar üstad, {snum} yanından geçti, yol temiz görünüyor.",
                        ])

                self.pass_bus_cd[cid] = now + 600.0
                self.last_pass_ts = now
                self.last_shared_ts = now
                self._schedule_next_ambient(now, mode)
                return (
                    [{
                        "speaker": self._speaker_label(bnum, bln, lang),
                        "bus_id": cid,
                        "distance_m": dist_m,
                        "text": txt,
                        "pause_after_s": 0.0,
                    }],
                    "shared_passing",
                )

        # limit for the talks 2..5
        if now < self.next_ambient_ts:
            return None

        # ---- 2. ai bus stuck in traffic, > 50 s under 5 km/h ----
        stuck_candidates = []
        for b in hub.fleet:
            bid = b.get("id")
            if bid is None or self.stuck_sec.get(bid, 0.0) < 50.0:
                continue
            if self.event_cd.get(f"stuck:{bid}", 0.0) > now:
                continue
            bx, by = b.get("x"), b.get("y")
            if bx is None or by is None:
                continue
            d = math.hypot(float(bx) - ex, float(by) - ey)
            stuck_candidates.append((d, b))
        if stuck_candidates:
            stuck_candidates.sort(key=lambda t: t[0])
            dist_m, b = stuck_candidates[0]
            bid = b["id"]
            bnum = _bus_num_clean(b)
            snum = _speak_bus_num(bnum, lang)
            bln = str(b.get("ln") or "").strip()
            sname = self._stop_name_near(hub, float(b["x"]), float(b["y"]), b.get("stp"))
            if lang in radio_lang.LANGS:
                t1, t2 = radio_lang.talk(lang, "stuck", snum, bln, sname)
            elif lang == "de":
                loc = f" vor {sname}" if sname else " auf dem Abschnitt"
                t1 = self._pick("de:stuck1", [
                    f"Leitstelle von Wagen {snum}{', Linie ' + bln if bln else ''}. Stehe seit einer Minute im Stau{loc}, geht kaum vorwärts.",
                    f"Wagen {snum} an Leitstelle. Verkehr steht komplett{loc}, werde ein paar Minuten verlieren.",
                ])
                t2 = self._pick("de:stuck2", [
                    f"Verstanden {snum}, ist vermerkt. Einfach dranbleiben, sobald es rollt.",
                    f"Notiert {snum}, danke für die Meldung.",
                ])
            elif lang == "en":
                loc = f" near {sname}" if sname else " on this stretch"
                t1 = self._pick("en:stuck1", [
                    f"Control, bus {snum}{', route ' + bln if bln else ''}. Stuck solid in traffic{loc}, barely moved for a minute.",
                    f"Bus {snum} to control. Gridlock{loc}, going to drop a couple minutes here.",
                ])
                t2 = self._pick("en:stuck2", [
                    f"Copy {snum}, logged on the board. Keep us posted if it doesn't clear.",
                    f"Roger {snum}, noted. Just roll with it when traffic breaks.",
                ])
            else:
                loc = f" {sname} civarında" if sname else " bu kesimde"
                loc_cap = f"{sname} civarında" if sname else "Bu kesimde"
                ln_p = f", {bln} hattı" if bln else ""
                t1 = self._pick("tr:stuck1", [
                    f"Merkez, {snum} konuşuyor{ln_p}. Trafik{loc} kilitlendi, yaklaşık bir dakikadır kıpırdamıyoruz.",
                    f"Merkez, araç {snum}. {loc_cap} trafik tamamen durdu, biraz rötar yazacak.",
                ])
                t2 = self._pick("tr:stuck2", [
                    f"Anlaşıldı {snum}, kayda aldık. Açılınca normal devam et.",
                    f"Tamam {snum}, bilgi için sağ ol, dikkatli bekle.",
                ])
            self.event_cd[f"stuck:{bid}"] = now + 420.0
            self.last_shared_ts = now
            self._schedule_next_ambient(now, mode)
            return (
                [
                    {"speaker": self._speaker_label(bnum, bln, lang), "bus_id": bid, "distance_m": dist_m, "text": t1, "pause_after_s": 0.85},
                    {"speaker": disp_lbl, "is_dispatcher": True, "text": t2, "pause_after_s": 0.0},
                ],
                "shared_stuck",
            )

        # ---- 3. two ai buses of one line < 150 m apart ----
        by_line = {}
        for b in hub.fleet:
            ln = str(b.get("ln") or "").strip()
            if ln and not b.get("done") and b.get("x") is not None and b.get("y") is not None:
                by_line.setdefault(ln, []).append(b)
        for ln, buses in by_line.items():
            if len(buses) < 2:
                continue
            for i in range(len(buses)):
                a = buses[i]
                for j in range(i + 1, len(buses)):
                    b = buses[j]
                    ta, tb = a.get("term"), b.get("term")
                    if ta and tb and ta != tb:
                        continue
                    if not (ta and tb) and angle_diff_deg(float(a.get("h") or 0.0), float(b.get("h") or 0.0)) > 65.0:
                        continue
                    if (a.get("v", 0.0) < 1.5 and b.get("v", 0.0) < 1.5) and (a.get("at") and b.get("at")):
                        continue
                    gap = math.hypot(float(a["x"]) - float(b["x"]), float(a["y"]) - float(b["y"]))
                    if 5.0 < gap < 150.0:
                        pkey = f"bunch:{ln}:{min(a['id'], b['id'])}:{max(a['id'], b['id'])}"
                        if self.event_cd.get(pkey, 0.0) > now:
                            continue
                        # the one behind
                        rear = b if float(b.get("del") or 0) <= float(a.get("del") or 0) else a
                        rnum = _bus_num_clean(rear)
                        rsnum = _speak_bus_num(rnum, lang)
                        dist_m = math.hypot(float(rear["x"]) - ex, float(rear["y"]) - ey)
                        if lang in radio_lang.LANGS:
                            t1, t2 = radio_lang.talk(lang, "bunch", rsnum, ln)
                        elif lang == "de":
                            t1 = self._pick("de:bunch1", [
                                f"Leitstelle an Wagen {rsnum}, Linie {ln}. Ihr fahrt im Pulk, bitte am nächsten Halt etwas Abstand aufbauen.",
                                f"Wagen {rsnum} auf Linie {ln}, der Kollege ist direkt vor dir. Bitte Tempo etwas rausnehmen.",
                            ])
                            t2 = self._pick("de:bunch2", [
                                f"Verstanden Leitstelle, {rsnum} nimmt etwas Gas raus.",
                                f"Alles klar, ich halt am nächsten Halt kurz auf Abstand.",
                            ])
                        elif lang == "en":
                            t1 = self._pick("en:bunch1", [
                                f"Control to bus {rsnum} on route {ln}. You're bunched right behind your leader, ease back to open the gap.",
                                f"Bus {rsnum}, route {ln}, hold a little at the next stop to restore spacing.",
                            ])
                            t2 = self._pick("en:bunch2", [
                                f"Copy control, {rsnum} easing off now.",
                                f"Understood control, I'll hold briefly at the next stop.",
                            ])
                        else:
                            t1 = self._pick("tr:bunch1", [
                                f"Merkezden {rsnum} numaralı araca, {ln} hattı. Öndeki araca çok yaklaştın, biraz mesafe açalım.",
                                f"Araç {rsnum}, {ln} hattında yığılma var, sıradaki durakta biraz nefes al da ara açılsın.",
                            ])
                            t2 = self._pick("tr:bunch2", [
                                f"Anlaşıldı merkez, biraz geride kalıyorum.",
                                f"Tamam merkez, sıradaki durakta mesafeyi açarım.",
                            ])
                        self.event_cd[pkey] = now + 480.0
                        self.last_shared_ts = now
                        self._schedule_next_ambient(now, mode)
                        return (
                            [
                                {"speaker": disp_lbl, "is_dispatcher": True, "text": t1, "pause_after_s": 0.78},
                                {"speaker": self._speaker_label(rnum, ln, lang), "bus_id": rear["id"], "distance_m": dist_m, "text": t2, "pause_after_s": 0.0},
                            ],
                            "shared_bunching",
                        )

        # ---- 4. ai bus at a stop for > 48 s ----
        for b in hub.fleet:
            bid = b.get("id")
            if bid is None or self.dwell_sec.get(bid, 0.0) < 48.0:
                continue
            if self.event_cd.get(f"dwell:{bid}", 0.0) > now:
                continue
            bx, by = b.get("x"), b.get("y")
            if bx is None or by is None:
                continue
            dist_m = math.hypot(float(bx) - ex, float(by) - ey)
            bnum = _bus_num_clean(b)
            snum = _speak_bus_num(bnum, lang)
            bln = str(b.get("ln") or "").strip()
            sname = self._stop_name_near(hub, float(bx), float(by), b.get("stp"))
            if lang in radio_lang.LANGS:
                t1, t2 = radio_lang.talk(lang, "dwell", snum, bln, sname)
            elif lang == "de":
                loc = f" am Halt {sname}" if sname else " hier am Halt"
                t1 = f"Wagen {snum} an Leitstelle. Großer Andrang{loc}, Einstieg dauert länger."
                t2 = f"Verstanden {snum}, kein Stress, Sicherheit geht vor."
            elif lang == "en":
                loc = f" at {sname}" if sname else " at this stop"
                t1 = f"Control, bus {snum}. Heavy boarding{loc}, taking a bit longer to get everyone on."
                t2 = f"Copy {snum}, noted. Take your time and close safely."
            else:
                loc_cap = f"{sname} durağında" if sname else "Durakta"
                t1 = f"Merkez, {snum} konuşuyor. {loc_cap} ciddi yolcu yoğunluğu var, biniş uzun sürdü."
                t2 = f"Anlaşıldı {snum}, acele etme, kapıları emniyetli kapatıp devam et."
            self.event_cd[f"dwell:{bid}"] = now + 480.0
            self.last_shared_ts = now
            self._schedule_next_ambient(now, mode)
            return (
                [
                    {"speaker": self._speaker_label(bnum, bln, lang), "bus_id": bid, "distance_m": dist_m, "text": t1, "pause_after_s": 0.82},
                    {"speaker": disp_lbl, "is_dispatcher": True, "text": t2, "pause_after_s": 0.0},
                ],
                "shared_dwell",
            )

        # ---- 5. small talk when it was quiet for long ----
        quiet_for = now - max(self.last_shared_ts, last_spoken_ts, hub.start_time)
        min_quiet = SHARED_FREQ_WINDOWS_S.get(mode, (120.0, 240.0))[0]
        if quiet_for >= min_quiet and hub.fleet:
            cand_buses = [
                b for b in hub.fleet
                if b.get("x") is not None and b.get("y") is not None
                and not b.get("done")
                and not b.get("at")
                and abs(float(b.get("v") or 0.0)) >= 12.0
            ]
            if cand_buses:
                b = random.choice(cand_buses)
                bid = b.get("id")
                bnum = _bus_num_clean(b)
                snum = _speak_bus_num(bnum, lang)
                bln = str(b.get("ln") or "").strip()
                dist_m = math.hypot(float(b["x"]) - ex, float(b["y"]) - ey)
                if lang in radio_lang.LANGS:
                    chat = radio_lang.talk(lang, "quiet", snum, bln)
                elif lang == "de":
                    chat = self._pick("de:quiet", [
                        (f"Wagen {snum} meldet, auf der {bln or 'Strecke'} läuft heute alles sauber, kaum Verkehr.",
                         f"Schön zu hören {snum}, weiter ruhige Fahrt."),
                        (f"Leitstelle von {snum}. Die Klimaanlage hinten macht heute eher Sommerurlaub, nur als Info für die Werkstatt.",
                         f"Alles klar {snum}, ich schreib's für den Hof auf."),
                        (f"Hier {snum}, noch zwei Runden bis zur Pause. Hoffentlich steht der Kaffee an der Endstelle noch.",
                         f"Keine Sorge {snum}, die Maschine läuft durch."),
                    ])
                elif lang == "en":
                    chat = self._pick("en:quiet", [
                        (f"Bus {snum} checking in, route {bln or 'corridor'} is running clean right now, no delays to report.",
                         f"Good to hear {snum}, keep it steady."),
                        (f"Control, {snum}. Saloon heating's got a mind of its own today, one for the depot sheet tonight.",
                         f"Logged it {snum}, workshop will take a look after shift."),
                        (f"Bus {snum} here, twenty minutes till stand break. Tell the canteen to keep the kettle on.",
                         f"Will do {snum}, almost there."),
                    ])
                else:
                    chat = self._pick("tr:quiet", [
                        (f"Araç {snum} bilgi veriyor, {bln + ' hattında' if bln else 'bu kesimde'} trafik temiz, normal seyrediyoruz.",
                         f"Güzel {snum}, kazasız sürüşler."),
                        (f"Merkez, {snum}. Bu arabanın kliması yine kafasına göre takılıyor, garaj dönüşü not düşelim.",
                         f"Not aldım {snum}, akşam bakıma iletiriz."),
                        (f"Buradan merkeze, {snum} konuşuyor. Son tura girdik, son durakta çay tazedir umarım.",
                         f"Merak etme {snum}, demlik başında bekliyorlar, hayırlı yolculuklar."),
                        (f"Merkez, {snum}. Bu saatte cadde şaşırtıcı derecede sakin, bütün ışıklar yeşil denk geldi.",
                         f"Nazar değmesin {snum}, aynen devam."),
                    ])
                self.last_shared_ts = now
                self._schedule_next_ambient(now, mode)
                return (
                    [
                        {"speaker": self._speaker_label(bnum, bln, lang), "bus_id": bid, "distance_m": dist_m, "text": chat[0], "pause_after_s": 0.85},
                        {"speaker": disp_lbl, "is_dispatcher": True, "text": chat[1], "pause_after_s": 0.0},
                    ],
                    "shared_chatter",
                )

        return None


# difference of two headings, 0..180
def angle_diff_deg(a, b):
    d = (b - a + 180.0) % 360.0 - 180.0
    return abs(d)


class ChunkReassembler:
    """joins lists that come in several packets"""

    def __init__(self, timeout_s=2.0):
        self.timeout_s = timeout_s
        self.buffers = {}
        self.last_completed_seq = -1

    def feed(self, seq, idx, total, items, now):
        if total <= 1:
            self.last_completed_seq = max(self.last_completed_seq, seq)
            self.buffers.clear()
            return items

        if seq <= self.last_completed_seq:
            return None

        buf = self.buffers.get(seq)
        if buf is None:
            buf = {"total": total, "parts": {}, "ts": now}
            self.buffers[seq] = buf
        buf["parts"][idx] = items
        buf["ts"] = now

        # drop old unfinished ones
        stale = [k for k, v in self.buffers.items() if (now - v["ts"]) > self.timeout_s or k < self.last_completed_seq]
        for k in stale:
            del self.buffers[k]

        if len(buf["parts"]) == buf["total"]:
            merged = []
            for p_idx in range(1, buf["total"] + 1):
                part = buf["parts"].get(p_idx)
                if part is None:
                    return None
                merged.extend(part)
            self.last_completed_seq = seq
            # drop older sequences
            for k in list(self.buffers.keys()):
                if k <= seq:
                    del self.buffers[k]
            return merged
        return None


class DispatchHub:
    """holds the whole state, analytics and web clients"""

    def __init__(self):
        self.lock = threading.RLock()
        self.start_time = time.time()

        # udp counters
        self.udp_pkts = 0
        self.removed = deque(maxlen=8)     # answers of the game: {id, ok, ts}
        self.udp_bytes = 0
        self.udp_last_ts = 0.0
        self.udp_rate_window = deque()

        # live data
        self.meta = {}
        self.ego = None
        self.traffic = []
        self.fleet = []
        self.stops_live = {}      # id -> {id, n, x, y, w, ts}
        self.live_light = None    # traffic light ahead

        # lists in parts
        self.re_traffic = ChunkReassembler(timeout_s=1.2)
        self.re_fleet = ChunkReassembler(timeout_s=2.0)
        self.re_stops = ChunkReassembler(timeout_s=4.0)

        # last positions, for speed and heading
        self.fleet_prev = {}      # bus -> (x, y, ts, hdg, spd)

        # trail and history of our bus
        self.breadcrumbs = deque(maxlen=800)   # [x, y, spd, delay]
        self.history = deque(maxlen=180)       # {t, spd, delay} once per second
        self.last_hist_ts = 0.0
        self.dwell_log = deque(maxlen=40)
        self.events = deque(maxlen=120)
        self.event_ids = itertools.count(1)
        self.last_crash_ts = -1e9

        # traffic grid: (gx, gy) -> (ts, speed)
        self.cong_cells = {}
        self.congestion_view = []
        self.last_analytics_ts = 0.0

        # alerts on the web page
        self.alerts = []
        self.alert_seen = {}  # key -> last time

        # radio alerts for lua
        self.radio = RadioAlertEngine(BASE_DIR.parent / "Plugins" / "aegis_dispatch.data")
        self.shared_radio = SharedRadioEngine()
        self.audio = AegisAudioEngine(BASE_DIR, on_active_change=self.radio.set_tts_active)
        self.bus_cap_cache = {}
        self.bus_cap = None

        # map, loaded in the background
        self.map_data = None
        self.map_version = 0
        self.map_loading = False
        self.map_key = None
        self.map_lights_index = []  # (id, x, y)

        # web clients
        self.sse_clients = set()
        self.sse_lock = threading.Lock()

    # ---- web clients (sse) ----
    def register_sse(self):
        q = queue.Queue(maxsize=16)
        with self.sse_lock:
            self.sse_clients.add(q)
        return q

    def unregister_sse(self, q):
        with self.sse_lock:
            self.sse_clients.discard(q)

    # send to all clients
    def broadcast_sse(self, event_name: str, payload_str: str):
        frame = f"event: {event_name}\ndata: {payload_str}\n\n".encode("utf-8")
        with self.sse_lock:
            clients = list(self.sse_clients)
        for q in clients:
            try:
                q.put_nowait(frame)
            except queue.Full:
                try:
                    q.get_nowait()
                    q.put_nowait(frame)
                except Exception:
                    pass

    # ---- event list ----
    def _push_event(self, kind, severity, msg, x=None, y=None, extra=None):
        now = time.time()
        clk = (self.ego or {}).get("clock") or time.strftime("%H:%M:%S")
        ev = {
            "id": next(self.event_ids),
            "ts": round(now, 2),
            "clock": clk,
            "kind": kind,
            "sev": severity,  # "info", "warn", "crit"
            "msg": msg,
            "x": x,
            "y": y,
        }
        if extra:
            ev.update(extra)
        self.events.appendleft(ev)
        return ev

    # ---- map scan in the background ----
    def _maybe_trigger_map_scan(self, meta: dict):
        mname = meta.get("map_name") or ""
        mpath = meta.get("map_path") or ""
        cal = meta.get("cal")
        tsize = meta.get("tile_size") or 300.0
        # not the tile numbers, they change every 300 m
        cal_sig = "cal" if isinstance(cal, dict) else str(tsize)
        mkey = f"{mname}|{mpath}|{cal_sig}"
        if not mname and not mpath:
            return
        if mkey == self.map_key:
            return
        if self.map_loading and self.map_key and self.map_key.startswith(f"{mname}|{mpath}|"):
            return

        if self.map_key and not self.map_key.startswith(f"{mname}|{mpath}|"):
            self.map_data = None            # the page must not show the old roads while we read
            self.map_lights_index = []
            self.map_version += 1
            self.breadcrumbs.clear()
            self.history.clear()
            self.stops_live.clear()
            self.cong_cells.clear()
            self.fleet_prev.clear()

        self.map_key = mkey
        self.map_loading = True
        friendly = meta.get("map_friendly") or mname

        def _worker():
            try:
                parsed = parse_map_vector(mname, mpath, friendly, tsize, cal, CACHE_DIR)
            except Exception as exc:
                parsed = {
                    "status": "radar_only",
                    "map_name": mname,
                    "map_friendly": friendly,
                    "error": str(exc),
                    "roads": [],
                    "rails": [],
                    "stops": [],
                    "lights": [],
                    "lines": {},
                    "stats": {"tiles": 0, "roads": 0, "rails": 0, "stops": 0, "lights": 0, "ms": 0},
                }
            with self.lock:
                if self.map_key != mkey:
                    return                  # another map was loaded meanwhile
                self.map_data = parsed
                self.map_version += 1
                version = self.map_version
                self.map_loading = False
                self.map_lights_index = [
                    (lt["id"], lt["x"], lt["y"]) for lt in parsed.get("lights", [])
                ]
                st = parsed.get("stats", {})
                src = tr("cache") if parsed.get("from_cache") else f"{st.get('ms', 0)} ms"
                self._push_event(
                    "map_loaded",
                    "info",
                    tr("Map loaded: {name} ({roads} roads, {stops} stops, {lights} lights · {src})",
                       name=parsed.get("map_friendly", mname), roads=st.get("roads", 0),
                       stops=st.get("stops", 0), lights=st.get("lights", 0), src=src),
                )
            self.broadcast_sse("map_ready", json.dumps({"version": version, "map_name": mname}))

        threading.Thread(target=_worker, name="MapVectorScanner", daemon=True).start()

    # ---- traffic light ahead ----
    def _update_live_light(self, ego: dict):
        tl = ego.get("tl")
        if not isinstance(tl, dict) or not tl.get("aspect"):
            self.live_light = None
            return
        ex = ego.get("x")
        ey = ego.get("y")
        hdg = ego.get("hdg")
        dist = tl.get("dist")
        if ex is None or ey is None or hdg is None or dist is None:
            self.live_light = None
            return

        hr = math.radians(hdg)
        px = ex + dist * math.sin(hr)
        py = ey + dist * math.cos(hr)
        # stop line on our own lane, if the cockpit knows it. the junction itself is only its middle, often another road
        own = isinstance(tl.get("x"), (int, float)) and isinstance(tl.get("y"), (int, float))
        if own:
            px, py = float(tl["x"]), float(tl["y"])

        # closest known light within 42 m
        matched_id = None
        best_d2 = 42.0 * 42.0
        mx, my = px, py
        for lid, lx, ly in self.map_lights_index:
            dx = lx - px
            dy = ly - py
            d2 = dx * dx + dy * dy
            if d2 < best_d2:
                best_d2 = d2
                matched_id = lid
                if not own:
                    mx, my = lx, ly

        self.live_light = {
            "id": matched_id,
            "x": round(mx, 1),
            "y": round(my, 1),
            "px": round(px, 1),
            "py": round(py, 1),
            "aspect": tl.get("aspect"),
            "chg": tl.get("chg"),
            "dist": dist,
        }

    # ---- packets from lua ----
    def handle_packet(self, raw_bytes: bytes):
        now = time.time()
        try:
            pkt = json.loads(raw_bytes.decode("utf-8", errors="ignore"))
        except Exception:
            return
        if not isinstance(pkt, dict):
            return
        ptype = pkt.get("t")
        if not ptype:
            return

        game_muted_update = None
        radio_alert_to_speak = None
        shared_dialogue_to_speak = None
        ego_clock = None

        with self.lock:
            self.udp_pkts += 1
            self.udp_bytes += len(raw_bytes)
            self.udp_last_ts = now
            self.udp_rate_window.append(now)
            cutoff = now - 1.0
            while self.udp_rate_window and self.udp_rate_window[0] < cutoff:
                self.udp_rate_window.popleft()

            if ptype == "meta":
                old_bus = (self.meta or {}).get("bus_file")
                new_bus = pkt.get("bus_file")
                if old_bus and new_bus and old_bus != new_bus:
                    self.breadcrumbs.clear()
                if new_bus and (old_bus, (self.meta or {}).get("bus_num")) != (new_bus, pkt.get("bus_num")):
                    self.radio.new_bus()
                self.meta = pkt
                if pkt.get("data_dir"):
                    self.radio.set_data_dir(pkt["data_dir"])
                    SERVER_FILE.add_dir(pkt["data_dir"])
                if set_lang(pkt.get("lang")):
                    self.audio.follow_language(get_lang())
                if new_bus:
                    bkey = new_bus.strip().lower()
                    if bkey not in self.bus_cap_cache:
                        self.bus_cap_cache[bkey] = resolve_bus_capacity(new_bus)
                    cap = self.bus_cap_cache[bkey]
                    if cap != self.bus_cap:
                        self.bus_cap = cap
                        self.radio.set_bus_cap(cap)
                elif self.bus_cap is not None:
                    self.bus_cap = None
                    self.radio.set_bus_cap(None)
                self._maybe_trigger_map_scan(pkt)

            elif ptype == "ego":
                self.ego = pkt
                if "radio_muted" in pkt:
                    game_muted_update = bool(pkt.get("radio_muted"))
                self._update_live_light(pkt)

                # trail, one point every 6 m
                ex, ey = pkt.get("x"), pkt.get("y")
                if ex is not None and ey is not None:
                    if not self.breadcrumbs:
                        self.breadcrumbs.append([round(ex, 1), round(ey, 1), pkt.get("spd") or 0.0, pkt.get("delay")])
                    else:
                        lx, ly = self.breadcrumbs[-1][0], self.breadcrumbs[-1][1]
                        if (ex - lx) ** 2 + (ey - ly) ** 2 >= 36.0:
                            self.breadcrumbs.append([round(ex, 1), round(ey, 1), pkt.get("spd") or 0.0, pkt.get("delay")])

                # history once per second
                if (now - self.last_hist_ts) >= 1.0:
                    self.last_hist_ts = now
                    self.history.append({
                        "t": pkt.get("clock") or time.strftime("%H:%M:%S"),
                        "spd": round(float(pkt.get("spd") or 0.0), 1),
                        "del": pkt.get("delay"),
                    })

            elif ptype == "traffic":
                merged = self.re_traffic.feed(
                    int(pkt.get("seq", 0)),
                    int(pkt.get("idx", 1)),
                    int(pkt.get("total", 1)),
                    pkt.get("items") or [],
                    now,
                )
                if merged is not None:
                    self.traffic = merged
                    self._record_congestion_samples(merged, now)

            elif ptype == "fleet":
                merged = self.re_fleet.feed(
                    int(pkt.get("seq", 0)),
                    int(pkt.get("idx", 1)),
                    int(pkt.get("total", 1)),
                    pkt.get("items") or [],
                    now,
                )
                if merged is not None:
                    self._process_fleet(merged, now)

            elif ptype == "stops":
                merged = self.re_stops.feed(
                    int(pkt.get("seq", 0)),
                    int(pkt.get("idx", 1)),
                    int(pkt.get("total", 1)),
                    pkt.get("items") or [],
                    now,
                )
                if merged is not None:
                    for s in merged:
                        sid = s.get("id")
                        if sid is not None:
                            self.stops_live[sid] = {
                                "id": sid,
                                "n": s.get("n"),
                                "x": s.get("x"),
                                "y": s.get("y"),
                                "w": int(s.get("w") or 0),
                                "ts": now,
                            }

            elif ptype == "removed":
                vid, ok = pkt.get("id"), bool(pkt.get("ok"))
                self.removed.append({"id": vid, "ok": ok, "ts": round(now, 2)})
                if ok:
                    self.traffic = [v for v in self.traffic if v.get("id") != vid]
                    self.fleet = [b for b in self.fleet if b.get("id") != vid]

            elif ptype == "event":
                kind = pkt.get("kind") or "info"
                sev = "crit" if kind in ("crash", "crash_stat", "red_light") else (
                    "warn" if kind in ("hard_brake", "high_lat_g") else "info"
                )
                # the game reports a crash and its counter goes up: that is one crash
                again = kind == "crash_stat" and now - self.last_crash_ts < 2.0
                if kind == "crash":
                    self.last_crash_ts = now
                if not again:
                    self._push_event(
                        kind,
                        sev,
                        pkt.get("msg") or kind,
                        x=pkt.get("x"),
                        y=pkt.get("y"),
                        extra={
                            "val": pkt.get("val"),
                            "spd": pkt.get("spd"),
                            "stop": pkt.get("stop"),
                            "dwell": pkt.get("dwell"),
                            "del": pkt.get("del"),
                        },
                    )
                if kind in ("crash", "crash_stat"):
                    self.radio.on_crash_event(now, pkt.get("val"), pkt.get("x"), pkt.get("y"))
                    emitted = self.radio.flush_due(now)
                    if emitted is not None:
                        alert_ev, ax_ev, ay_ev, smeta_ev = emitted
                        self._record_radio_event(alert_ev, ax_ev, ay_ev)
                        radio_alert_to_speak = (alert_ev, smeta_ev)
                elif kind == "red_light":
                    self.radio.on_red_light_event(
                        now,
                        pkt.get("spd"),
                        pkt.get("x"),
                        pkt.get("y"),
                        line=(self.ego or {}).get("line"),
                    )
                    emitted = self.radio.flush_due(now)
                    if emitted is not None:
                        alert_ev, ax_ev, ay_ev, smeta_ev = emitted
                        self._record_radio_event(alert_ev, ax_ev, ay_ev)
                        radio_alert_to_speak = (alert_ev, smeta_ev)
                if kind == "stop_depart":
                    self.dwell_log.appendleft({
                        "clock": (self.ego or {}).get("clock") or time.strftime("%H:%M:%S"),
                        "stop": pkt.get("stop") or f"#{pkt.get('stop_id', '?')}",
                        "dwell": pkt.get("dwell"),
                        "del": pkt.get("del"),
                        "arr_del": pkt.get("arr_del"),
                    })

            # analytics and radio once per second, errors stay in here
            if (now - self.last_analytics_ts) >= 1.0:
                self.last_analytics_ts = now
                try:
                    self._recompute_analytics(now)
                except Exception as exc:
                    _log_err_limited(
                        f"analytics:{type(exc).__name__}",
                        f"_recompute_analytics error: {type(exc).__name__}: {exc}",
                    )
                try:
                    emitted = self.radio.evaluate(self, now)
                except Exception as exc:
                    emitted = None
                    _log_err_limited(
                        f"radio_eval:{type(exc).__name__}",
                        f"RadioAlertEngine.evaluate error: {type(exc).__name__}: {exc}",
                    )
                if emitted is not None:
                    alert_ev, ax_ev, ay_ev, smeta_ev = emitted
                    self._record_radio_event(alert_ev, ax_ev, ay_ev)
                    if radio_alert_to_speak is None:
                        radio_alert_to_speak = (alert_ev, smeta_ev)
                elif radio_alert_to_speak is None:
                    try:
                        shared_res = self.shared_radio.evaluate(self, now)
                    except Exception as exc:
                        shared_res = None
                        _log_err_limited(
                            f"shared_radio:{type(exc).__name__}",
                            f"SharedRadioEngine.evaluate error: {type(exc).__name__}: {exc}",
                        )
                    if shared_res is not None:
                        shared_dialogue_to_speak = shared_res

            ego_clock = (self.ego or {}).get("clock")

        if game_muted_update is not None:
            self.audio.set_game_muted(game_muted_update)
        if radio_alert_to_speak is not None:
            alert_ev, smeta_ev = radio_alert_to_speak
            self.audio.enqueue_radio_alert(alert_ev, speech_meta=smeta_ev, clock=ego_clock)
        elif shared_dialogue_to_speak is not None:
            turns_ev, scat_ev = shared_dialogue_to_speak
            self.audio.enqueue_shared_dialogue(turns_ev, clock=ego_clock, category=scat_ev)

    # radio alert into the event list
    def _record_radio_event(self, alert: dict, x, y):
        sev = "crit" if alert["level"] == "CRIT" else ("warn" if alert["level"] == "WARN" else "info")
        self._push_event(
            "radio_" + alert["category"],
            sev,
            f"{alert['title']}: {alert['message']}",
            x=x,
            y=y,
            extra={
                "radio": True,
                "radio_id": alert["id"],
                "category": alert["category"],
                "level": alert["level"],
            },
        )

    # ---- analytics: fleet, traffic, bunching, delay ----
    def _record_congestion_samples(self, vehicles, now):
        inv = 1.0 / CONGESTION_CELL_M
        for v in vehicles:
            vx, vy = v.get("x"), v.get("y")
            if vx is None or vy is None:
                continue
            spd = abs(float(v.get("v") or 0.0))
            key = (int(math.floor(vx * inv)), int(math.floor(vy * inv)))
            dq = self.cong_cells.get(key)
            if dq is None:
                dq = deque(maxlen=40)
                self.cong_cells[key] = dq
            dq.append((now, spd))

    # speed and heading of every fleet bus
    def _process_fleet(self, raw_fleet, now):
        enriched = []
        active_ids = set()
        for b in raw_fleet:
            bid = b.get("id")
            bx, by = b.get("x"), b.get("y")
            if bid is None or bx is None or by is None:
                continue
            active_ids.add(bid)
            hdg = b.get("h")
            spd = b.get("v")

            prev = self.fleet_prev.get(bid)
            if prev is not None:
                px, py, pt, phdg, pspd = prev
                dt = now - pt
                if dt >= 0.35:
                    dx = bx - px
                    dy = by - py
                    dist = math.hypot(dx, dy)
                    if spd is None:
                        est_spd = (dist / dt) * 3.6
                        if est_spd < 130.0:
                            spd = round(est_spd, 1)
                        else:
                            spd = pspd
                    if hdg is None:
                        if dist >= 1.2:
                            hdg = round((math.degrees(math.atan2(dx, dy)) + 360.0) % 360.0, 1)
                        else:
                            hdg = phdg
                else:
                    if spd is None: spd = pspd
                    if hdg is None: hdg = phdg

            if hdg is None:
                hdg = 0.0
            if spd is None:
                spd = 0.0

            self.fleet_prev[bid] = (bx, by, now, hdg, spd)
            item = dict(b)
            item["h"] = hdg
            item["v"] = spd
            enriched.append(item)

        # forget buses that are gone
        for bid in list(self.fleet_prev.keys()):
            if bid not in active_ids and (now - self.fleet_prev[bid][2]) > 30.0:
                del self.fleet_prev[bid]

        self.fleet = enriched
        self._record_congestion_samples(enriched, now)

    # build traffic cells and alerts
    def _recompute_analytics(self, now):
        # 1. traffic grid
        cutoff = now - CONGESTION_TTL_S
        cong_out = []
        for key in list(self.cong_cells.keys()):
            dq = self.cong_cells[key]
            while dq and dq[0][0] < cutoff:
                dq.popleft()
            n_dq = len(dq)
            if n_dq <= 0:
                del self.cong_cells[key]
                continue
            avg_spd = sum(s for _, s in dq) / n_dq
            if avg_spd < 12.0:
                lvl = 2  # red
            elif avg_spd < 28.0:
                lvl = 1  # yellow
            else:
                lvl = 0  # green
            gx, gy = key
            cong_out.append({
                "x": round((gx + 0.5) * CONGESTION_CELL_M, 1),
                "y": round((gy + 0.5) * CONGESTION_CELL_M, 1),
                "v": round(avg_spd, 1),
                "n": len(dq),
                "l": lvl,
            })
        self.congestion_view = cong_out

        # 2. fleet alerts
        alerts = []
        by_line = {}
        for b in self.fleet:
            ln = b.get("ln")
            if ln:
                by_line.setdefault(str(ln), []).append(b)

            # delay
            d = b.get("del")
            if d is not None and d >= DELAY_WARN_S and not b.get("done"):
                sev = "crit" if d >= DELAY_CRIT_S else "warn"
                mins = d / 60.0
                label = b.get("num") or f"#{b.get('id')}"
                alerts.append({
                    "kind": "delay",
                    "sev": sev,
                    "line": str(ln or "?"),
                    "msg": tr("Line {line} ({bus}) +{min} min late", line=ln or "?", bus=label, min=num(mins)),
                    "x": b.get("x"),
                    "y": b.get("y"),
                    "bus_id": b.get("id"),
                })
                if sev == "crit":
                    akey = f"delay:{b.get('id')}"
                    if (now - self.alert_seen.get(akey, 0.0)) > 90.0:
                        self.alert_seen[akey] = now
                        self._push_event("delay_crit", "crit", tr("Critical delay: line {line} ({bus}) +{min} min", line=ln, bus=label, min=num(mins)), b.get("x"), b.get("y"))

        # same line and direction < 220 m apart
        for ln, buses in by_line.items():
            nb = len(buses)
            if nb < 2:
                continue
            for i in range(nb):
                a = buses[i]
                if a.get("done"):
                    continue
                for j in range(i + 1, nb):
                    b = buses[j]
                    if b.get("done"):
                        continue
                    # same last stop, else similar heading
                    ta, tb = a.get("term"), b.get("term")
                    if ta and tb and ta != tb:
                        continue
                    if not (ta and tb) and angle_diff_deg(a.get("h", 0.0), b.get("h", 0.0)) > 65.0:
                        continue
                    # both parked, ignore
                    if (a.get("v", 0.0) < 1.5 and b.get("v", 0.0) < 1.5) and (a.get("at") and b.get("at")):
                        continue
                    dist = math.hypot(a["x"] - b["x"], a["y"] - b["y"])
                    if 1.0 < dist <= BUNCHING_DIST_M:
                        la = a.get("num") or f"#{a['id']}"
                        lb = b.get("num") or f"#{b['id']}"
                        alerts.append({
                            "kind": "bunching",
                            "sev": "crit",
                            "line": ln,
                            "msg": tr("Bunching (line {line}): {a} ↔ {b} ({m} m)", line=ln, a=la, b=lb, m=int(dist)),
                            "x": round((a["x"] + b["x"]) * 0.5, 1),
                            "y": round((a["y"] + b["y"]) * 0.5, 1),
                            "bus_id": a["id"],
                        })
                        akey = f"bunch:{ln}:{min(a['id'], b['id'])}:{max(a['id'], b['id'])}"
                        if (now - self.alert_seen.get(akey, 0.0)) > 60.0:
                            self.alert_seen[akey] = now
                            self._push_event("bunching", "warn", tr("Bunching (line {line}): {a} ↔ {b} ({m} m)", line=ln, a=la, b=lb, m=int(dist)), a["x"], a["y"])

        # 12 or more people waiting
        for sid in list(self.stops_live.keys()):
            st = self.stops_live[sid]
            if (now - st["ts"]) > 45.0:
                del self.stops_live[sid]
                continue
            if st["w"] >= CROWD_WARN_PAX:
                alerts.append({
                    "kind": "crowd",
                    "sev": "warn" if st["w"] < 20 else "crit",
                    "line": "",
                    "msg": tr("Crowded stop: {stop} ({n} passengers)", stop=st.get("n") or f"#{sid}", n=st["w"]),
                    "x": st["x"],
                    "y": st["y"],
                    "stop_id": sid,
                })

        # critical first
        alerts.sort(key=lambda a: (0 if a["sev"] == "crit" else 1, a["kind"]))
        self.alerts = alerts[:40]

    # ---- json for the web page ----
    def get_snapshot(self, include_bulk=True):
        now = time.time()
        with self.lock:
            connected = (now - self.udp_last_ts) < 3.0 if self.udp_last_ts > 0 else False
            pps = len(self.udp_rate_window)
            snap = {
                "server_ts": round(now, 2),
                "connected": connected,
                "udp_pps": pps,
                "udp_pkts": self.udp_pkts,
                "map_version": self.map_version,
                "map_loading": self.map_loading,
                "lang": get_lang(),
                "meta": self.meta,
                "bus_cap": self.bus_cap,
                "ego": self.ego,
                "traffic": self.traffic,
                "fleet": self.fleet,
                "stops": list(self.stops_live.values()),
                "live_light": self.live_light,
                "congestion": self.congestion_view,
                "alerts": self.alerts,
                "removed": [r for r in self.removed if now - r["ts"] < 6.0],
            }
            if include_bulk:
                snap["breadcrumbs"] = list(self.breadcrumbs)
                snap["history"] = list(self.history)
                snap["dwell_log"] = list(self.dwell_log)
                snap["events"] = list(self.events)[:60]
                snap["radio_alerts"] = list(self.radio.history)
                snap["audio"] = self.audio.get_state()
            return snap

    # map data for the page
    def get_map_json(self):
        with self.lock:
            data = self.map_data or {
                "status": "waiting",
                "map_name": (self.meta or {}).get("map_name") or "",
                "map_friendly": (self.meta or {}).get("map_friendly") or tr("Waiting for the map..."),
                "bounds": None,
                "roads": [],
                "rails": [],
                "stops": [],
                "lights": [],
                "lines": {},
                "stats": {"tiles": 0, "roads": 0, "rails": 0, "stops": 0, "lights": 0, "ms": 0},
            }
            payload = dict(data)
            payload["version"] = self.map_version
            payload["loading"] = self.map_loading
            return json.dumps(payload, ensure_ascii=False, separators=(",", ":"))

    # small status info
    def get_health(self):
        now = time.time()
        with self.lock:
            with self.sse_lock:
                n_sse = len(self.sse_clients)
            return {
                "ok": True,
                "app": "aegis_dispatch",
                "uptime_s": round(now - self.start_time, 1),
                "connected": (now - self.udp_last_ts) < 3.0 if self.udp_last_ts > 0 else False,
                "udp_port": PORTS["udp"],
                "http_port": PORTS["http"],
                "udp_pkts": self.udp_pkts,
                "udp_bytes": self.udp_bytes,
                "udp_pps": len(self.udp_rate_window),
                "sse_clients": n_sse,
                "map_version": self.map_version,
                "map_loading": self.map_loading,
                "map_name": (self.meta or {}).get("map_name"),
                "fleet_count": len(self.fleet),
                "traffic_count": len(self.traffic),
            }


HUB = DispatchHub()
STOP_EVENT = threading.Event()


# udp thread
def udp_listener_loop(sock):
    try:
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 512 * 1024)
    except Exception:
        pass
    sock.settimeout(0.5)
    try:
        while not STOP_EVENT.is_set():
            try:
                data, _addr = sock.recvfrom(16384)
            except socket.timeout:
                continue
            except OSError:
                break
            if data:
                try:
                    HUB.handle_packet(data)
                except Exception as exc:
                    _log_err_limited(
                        f"udp_handle:{type(exc).__name__}",
                        f"UDP packet error: {type(exc).__name__}: {exc}",
                    )
    finally:
        sock.close()


def sse_pump_loop():
    """sends live data 10 times per second, trails and history once per second"""
    tick = 0
    last_ev_id = None
    last_feed_id = None
    while not STOP_EVENT.is_set():
        with HUB.sse_lock:
            has_clients = len(HUB.sse_clients) > 0
        if has_clients:
            cur_ev_id = HUB.events[0]["id"] if HUB.events else None
            cur_feed_id = HUB.audio._feed_id
            need_bulk = (tick % 10 == 0) or (cur_ev_id != last_ev_id) or (cur_feed_id != last_feed_id)
            last_ev_id = cur_ev_id
            last_feed_id = cur_feed_id
            snap = HUB.get_snapshot(include_bulk=need_bulk)
            payload = json.dumps(snap, ensure_ascii=False, separators=(",", ":"))
            HUB.broadcast_sse("state", payload)
            tick += 1
        STOP_EVENT.wait(0.10)


# http requests
class LeitstelleHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        # no log line per request
        return

    def _send_bytes(self, code, content_type, body: bytes, extra_headers=None):
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-cache")
        if extra_headers:
            for k, v in extra_headers.items():
                self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    # page, map, state, stream
    def do_GET(self):
        parsed = urlparse(self.path)
        path = parsed.path

        if path == "/api/health":
            body = json.dumps(HUB.get_health(), ensure_ascii=False).encode("utf-8")
            self._send_bytes(200, "application/json; charset=utf-8", body)
            return

        if path == "/api/state":
            body = json.dumps(HUB.get_snapshot(), ensure_ascii=False, separators=(",", ":")).encode("utf-8")
            self._send_bytes(200, "application/json; charset=utf-8", body)
            return

        if path == "/api/map":
            body = HUB.get_map_json().encode("utf-8")
            self._send_bytes(200, "application/json; charset=utf-8", body)
            return

        if path == "/api/audio/state":
            body = json.dumps(HUB.audio.get_state(), ensure_ascii=False).encode("utf-8")
            self._send_bytes(200, "application/json; charset=utf-8", body)
            return

        if path == "/api/stream":
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream; charset=utf-8")
            self.send_header("Cache-Control", "no-cache")
            self.send_header("Connection", "keep-alive")
            self.send_header("X-Accel-Buffering", "no")
            self.end_headers()

            q = HUB.register_sse()
            try:
                # send the current state at once
                init_json = json.dumps(HUB.get_snapshot(), ensure_ascii=False, separators=(",", ":"))
                self.wfile.write(f"event: state\ndata: {init_json}\n\n".encode("utf-8"))
                self.wfile.flush()

                last_ping = time.time()
                while not STOP_EVENT.is_set():
                    try:
                        frame = q.get(timeout=1.0)
                        self.wfile.write(frame)
                        self.wfile.flush()
                        last_ping = time.time()
                    except queue.Empty:
                        if (time.time() - last_ping) >= 8.0:
                            self.wfile.write(b": keepalive\n\n")
                            self.wfile.flush()
                            last_ping = time.time()
            except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError, OSError):
                pass
            finally:
                HUB.unregister_sse(q)
            return

        # page files
        if path == "/" or path == "":
            rel = "index.html"
        else:
            rel = path.lstrip("/")

        safe_path = (STATIC_DIR / rel).resolve()
        if not safe_path.is_relative_to(STATIC_DIR.resolve()) or not safe_path.is_file():
            self._send_bytes(404, "text/plain; charset=utf-8", b"Not Found")
            return

        ctype, _ = mimetypes.guess_type(str(safe_path))
        if not ctype:
            ctype = "application/octet-stream"
        if ctype.startswith("text/") or ctype in ("application/javascript", "application/json"):
            ctype += "; charset=utf-8"
        self._send_bytes(200, ctype, safe_path.read_bytes())

    def _read_json_body(self):
        try:
            length = int(self.headers.get("Content-Length", "0") or "0")
        except ValueError:
            length = 0
        if length <= 0 or length > 65536:
            return {}
        try:
            raw = self.rfile.read(length)
            data = json.loads(raw.decode("utf-8", errors="ignore"))
            return data if isinstance(data, dict) else {}
        except Exception:
            return {}

    # only the page on this computer may change the game, no other device and no other web site
    def _from_here(self):
        host = (self.headers.get("Host") or "").rsplit(":", 1)[0].lower()
        origin = self.headers.get("Origin")
        return (
            self.client_address[0] == "127.0.0.1"
            and host in ("localhost", "127.0.0.1")
            and (not origin or urlparse(origin).netloc.lower() == (self.headers.get("Host") or "").lower())
            and "json" in (self.headers.get("Content-Type") or "")
        )

    # settings, test buttons
    def do_POST(self):
        parsed = urlparse(self.path)
        path = parsed.path

        if path == "/api/traffic/remove":
            vid = self._read_json_body().get("id")
            if not self._from_here():
                self._send_bytes(403, "application/json; charset=utf-8", b'{"ok":false}')
                return
            ok = isinstance(vid, int) and not isinstance(vid, bool) and vid > 0
            with HUB.lock:
                ok = ok and HUB.radio.remove_vehicle(vid)
            self._send_bytes(200, "application/json; charset=utf-8", b'{"ok":true}' if ok else b'{"ok":false}')
            return

        if path == "/api/audio/prefs":
            body = self._read_json_body()
            st = HUB.audio.update_prefs(body)
            out = json.dumps(st, ensure_ascii=False).encode("utf-8")
            self._send_bytes(200, "application/json; charset=utf-8", out)
            return

        if path == "/api/audio/test":
            body = self._read_json_body()
            res = HUB.audio.trigger_test_announcement(body.get("text"))
            res["state"] = HUB.audio.get_state()
            out = json.dumps(res, ensure_ascii=False).encode("utf-8")
            self._send_bytes(200, "application/json; charset=utf-8", out)
            return

        if path == "/api/audio/test_shared":
            res = HUB.audio.trigger_shared_test_dialogue()
            res["state"] = HUB.audio.get_state()
            out = json.dumps(res, ensure_ascii=False).encode("utf-8")
            self._send_bytes(200, "application/json; charset=utf-8", out)
            return

        self._send_bytes(404, "application/json; charset=utf-8", b'{"error":"Not Found"}')


class DispatchHTTPServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = False

    def server_bind(self):
        net_setup.exclusive(self.socket)
        super().server_bind()

    def handle_error(self, request, client_address):
        # a closed tab or a sleeping phone is no error, everything else is still printed
        if not isinstance(sys.exc_info()[1], ConnectionError):
            super().handle_error(request, client_address)


def server_file_loop():
    """tell the plugin and the cockpit every 2 s that we are alive"""
    while not STOP_EVENT.is_set():
        SERVER_FILE.write(True)
        STOP_EVENT.wait(2.0)


def main():
    ap = argparse.ArgumentParser(description="AEGIS dispatch server")
    ap.add_argument("--lan", action="store_true", help="open the page for phones and other pcs in your network")
    ap.add_argument("--port", type=int, default=net_setup.HTTP_FIRST, help="first web port to try")
    ap.add_argument("--udp-port", type=int, default=net_setup.UDP_FIRST, help="first udp port to try")
    args = ap.parse_args()

    other = SERVER_FILE.running()
    if other:
        print(f"[AEGIS] The server is already running: {other.get('url')}")
        return 0

    os.makedirs(CACHE_DIR, exist_ok=True)
    # "auto" in the menu: stay on the language of the last time until the game tells us
    set_lang(net_setup.saved_language() or HUB.audio.prefs.get("menu_language"))
    try:
        sock, PORTS["udp"] = net_setup.bind_udp(UDP_HOST, args.udp_port)
        httpd, PORTS["http"] = net_setup.bind_http(
            DispatchHTTPServer, LeitstelleHandler, "0.0.0.0" if args.lan else "127.0.0.1", args.port)
    except OSError as exc:
        print(f"[AEGIS] Cannot start: {exc}", file=sys.stderr)
        return 1
    url = f"http://127.0.0.1:{PORTS['http']}"
    SERVER_FILE.info = {"udp": PORTS["udp"], "http": PORTS["http"], "url": url}
    HUB.audio.start()
    if net_setup.saved_language():
        HUB.audio.follow_language(get_lang())

    for name, loop, loop_args in (
        ("UDPListener", udp_listener_loop, (sock,)),
        ("SSEPump", sse_pump_loop, ()),
        ("ServerFile", server_file_loop, ()),
    ):
        threading.Thread(target=loop, args=loop_args, name=name, daemon=True).start()

    def _shutdown(_sig, _frame):
        STOP_EVENT.set()
        threading.Thread(target=httpd.shutdown, daemon=True).start()

    signal.signal(signal.SIGINT, _shutdown)
    signal.signal(signal.SIGTERM, _shutdown)

    ast = HUB.audio.get_state()
    print("=" * 64)
    print("  AEGIS dispatch: fleet control and live map")
    print("=" * 64)
    print(f"  This pc   : {url}")
    if args.lan:
        print(f"  Phone     : http://{net_setup.get_lan_ip()}:{PORTS['http']}   (everyone in your network can open it)")
    else:
        print("  Phone     : off, use start_dispatch_lan.bat for it")
    print(f"  Game data : {UDP_HOST}:{PORTS['udp']} (read only)")
    print(f"  Speech    : {'on' if ast.get('output_ok') else 'off'} | {ast.get('voice')} | {ast.get('device') or '--'}")
    print("-" * 64)
    print("  Ctrl+C stops the server.")
    print("=" * 64, flush=True)

    try:
        httpd.serve_forever(poll_interval=0.4)
    except KeyboardInterrupt:
        pass
    finally:
        STOP_EVENT.set()
        HUB.radio.set_tts_active(False)
        HUB.audio.stop()
        httpd.server_close()
        SERVER_FILE.write(False)
        print("\n[AEGIS] Server stopped.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
