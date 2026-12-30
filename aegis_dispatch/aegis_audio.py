#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Rasthoth
"""AEGIS audio: speaks the dispatch radio messages
- turns alerts into natural sentences (tr / de / en)
- edge-tts voices with a 100 MB disk cache
- mp3 -> pcm with miniaudio, no ffmpeg needed
- cab radio effect made with numpy (bandpass, soft clip, noise, ptt click)
- 24 kHz stereo mixer on sounddevice
- queue: CRIT > WARN > INFO, items expire after 12 s, mute cuts at once
- looks for usable sounds in OMSI 2 (read only) and in our sounds/ folder"""

import asyncio
import hashlib
import heapq
import json
import math
import os
import random
import re
import struct
import threading
import time
from collections import deque
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import numpy as np

try:
    import sounddevice as sd
except Exception:
    sd = None

try:
    import miniaudio
except Exception:
    miniaudio = None

try:
    import edge_tts
except Exception:
    edge_tts = None

import radio_lang
from lang import tr
from map_parser import discover_omsi_roots

# ---- constants and defaults ----
SAMPLE_RATE = 24000
BLOCK_SIZE = 1024
TTS_TIMEOUT_S = 10.0
TTS_TEST_TIMEOUT_S = 10.0
# single voices hang for hours on the server side, these two speak every language and stand in
TTS_BACKUP_VOICES = ("en-US-EmmaMultilingualNeural", "en-US-BrianMultilingualNeural")  # female, male
TTS_BAD_VOICE_S = 600.0  # so long the backup is asked first
QUEUE_EXPIRE_S = 12.0
SOUND_INDEX_MAX_AGE_S = 86400.0  # keep the sound index for a day, own sounds are always checked
MAX_TTS_CACHE_BYTES = 100 * 1024 * 1024  # about 100 MB

DEFAULT_LANGUAGE = "en"

# edge-tts voices, the other languages come from radio_lang.py
VOICE_CATALOG: Dict[str, Dict[str, Any]] = {
    "tr": {
        "label": "Türkçe",
        "short": "TR",
        "default_voice": "tr-TR-EmelNeural",
        "voices": [
            {"id": "tr-TR-EmelNeural", "label": "Emel ♀"},
            {"id": "tr-TR-AhmetNeural", "label": "Ahmet ♂"},
        ],
    },
    "de": {
        "label": "Deutsch",
        "short": "DE",
        "default_voice": "de-DE-KatjaNeural",
        "voices": [
            {"id": "de-DE-KatjaNeural", "label": "Katja ♀"},
            {"id": "de-DE-ConradNeural", "label": "Conrad ♂"},
            {"id": "de-DE-TanjaNeural", "label": "Tanja ♀ 2"},
            {"id": "de-DE-ChristophNeural", "label": "Christoph ♂ 2"},
        ],
    },
    "en": {
        "label": "English",
        "short": "EN",
        "default_voice": "en-GB-SoniaNeural",
        "voices": [
            {"id": "en-GB-SoniaNeural", "label": "Sonia (UK) ♀"},
            {"id": "en-GB-RyanNeural", "label": "Ryan (UK) ♂"},
            {"id": "en-GB-HollieNeural", "label": "Hollie (UK) ♀ 2"},
            {"id": "en-GB-OliverNeural", "label": "Oliver (UK) ♂ 2"},
            {"id": "en-US-AvaNeural", "label": "Ava (US) ♀"},
            {"id": "en-US-AndrewNeural", "label": "Andrew (US) ♂"},
        ],
    },
}

VOICE_CATALOG.update({_lc: radio_lang.catalog(_lc) for _lc in radio_lang.LANGS})

VOICE_TO_LANG: Dict[str, str] = {}
SUPPORTED_VOICES: Dict[str, str] = {}
for _lc, _cfg in VOICE_CATALOG.items():
    for _v in _cfg["voices"]:
        VOICE_TO_LANG[_v["id"]] = _lc
        SUPPORTED_VOICES[_v["id"]] = _v["label"]

DEFAULT_VOICE = VOICE_CATALOG[DEFAULT_LANGUAGE]["default_voice"]

SHARED_FREQ_MODES = ("off", "low", "normal", "high")
DISPATCH_TONES = ("witty", "pro")

DEFAULT_PREFS = {
    "enabled": True,
    "muted": False,
    "volume": 0.85,
    "language": DEFAULT_LANGUAGE,
    "voice": DEFAULT_VOICE,
    "shared_freq": "normal",
    "dispatch_tone": "witty",
}

# clean radio sound of the dispatcher
DISPATCHER_MIC_PROFILE: Dict[str, Any] = {
    "id": "dispatcher_ref",
    "label": "Merkez Referans",
    "f_lo": 300.0,
    "f_hi": 3000.0,
    "presence_hz": 1550.0,
    "presence_db": 2.6,
    "tilt_db": 0.0,
    "drive": 1.85,
    "hiss": 0.0110,
}

# 6 different microphone sounds for ai drivers
MIC_PROFILES: List[Dict[str, Any]] = [
    {
        "id": "mic_deep_cab",
        "label": "Tok Kabin El Mikrofonu",
        "f_lo": 255.0,
        "f_hi": 2650.0,
        "presence_hz": 1150.0,
        "presence_db": 2.2,
        "tilt_db": -2.8,
        "drive": 2.15,
        "hiss": 0.0135,
    },
    {
        "id": "mic_crisp_boom",
        "label": "Net Kafa Mikrofonu",
        "f_lo": 320.0,
        "f_hi": 3150.0,
        "presence_hz": 1850.0,
        "presence_db": 3.0,
        "tilt_db": 1.5,
        "drive": 1.65,
        "hiss": 0.0095,
    },
    {
        "id": "mic_fast_handset",
        "label": "Hızlı El Ahizesi",
        "f_lo": 350.0,
        "f_hi": 2920.0,
        "presence_hz": 1650.0,
        "presence_db": 2.6,
        "tilt_db": 0.7,
        "drive": 1.95,
        "hiss": 0.0120,
    },
    {
        "id": "mic_old_static",
        "label": "Eski Cızırtılı Kabin Telsizi",
        "f_lo": 385.0,
        "f_hi": 2450.0,
        "presence_hz": 1350.0,
        "presence_db": 3.3,
        "tilt_db": -1.6,
        "drive": 2.65,
        "hiss": 0.0215,
    },
    {
        "id": "mic_bright_cab",
        "label": "Parlak Kabin Mikrofonu",
        "f_lo": 330.0,
        "f_hi": 3080.0,
        "presence_hz": 1950.0,
        "presence_db": 2.8,
        "tilt_db": 2.2,
        "drive": 1.72,
        "hiss": 0.0105,
    },
    {
        "id": "mic_thin_distant",
        "label": "Uzak İnce Tavan Mikrofonu",
        "f_lo": 445.0,
        "f_hi": 2720.0,
        "presence_hz": 2100.0,
        "presence_db": 3.4,
        "tilt_db": 3.1,
        "drive": 2.35,
        "hiss": 0.0175,
    },
]

# 6 driver voices per language
DRIVER_PROFILES: Dict[str, List[Dict[str, Any]]] = {
    "tr": [
        {"id": "tr_drv_0", "name": "Tok Kalın Abi", "voice": "tr-TR-AhmetNeural", "rate": "-2%", "pitch": "-10Hz", "mic": MIC_PROFILES[0]},
        {"id": "tr_drv_1", "name": "Net Kadın Şoför", "voice": "tr-TR-EmelNeural", "rate": "+6%", "pitch": "+4Hz", "mic": MIC_PROFILES[1]},
        {"id": "tr_drv_2", "name": "Hızlı Tempolu Şoför", "voice": "tr-TR-AhmetNeural", "rate": "+14%", "pitch": "+5Hz", "mic": MIC_PROFILES[2]},
        {"id": "tr_drv_3", "name": "Eski Cızırtılı Telsiz", "voice": "tr-TR-AhmetNeural", "rate": "-6%", "pitch": "-5Hz", "mic": MIC_PROFILES[3]},
        {"id": "tr_drv_4", "name": "Sakin Kadın Şoför", "voice": "tr-TR-EmelNeural", "rate": "-3%", "pitch": "-6Hz", "mic": MIC_PROFILES[4]},
        {"id": "tr_drv_5", "name": "Uzak İnce Mikrofon", "voice": "tr-TR-AhmetNeural", "rate": "+8%", "pitch": "+10Hz", "mic": MIC_PROFILES[5]},
    ],
    "de": [
        {"id": "de_drv_0", "name": "Christoph (DE · Tok)", "voice": "de-DE-ChristophNeural", "rate": "+3%", "pitch": "-4Hz", "mic": MIC_PROFILES[0]},
        {"id": "de_drv_1", "name": "Tanja (DE · Net)", "voice": "de-DE-TanjaNeural", "rate": "+6%", "pitch": "+2Hz", "mic": MIC_PROFILES[1]},
        {"id": "de_drv_2", "name": "Jonas (AT · Hızlı)", "voice": "de-AT-JonasNeural", "rate": "+10%", "pitch": "+3Hz", "mic": MIC_PROFILES[2]},
        {"id": "de_drv_3", "name": "Jan (CH · Eski Telsiz)", "voice": "de-CH-JanNeural", "rate": "-2%", "pitch": "-6Hz", "mic": MIC_PROFILES[3]},
        {"id": "de_drv_4", "name": "Ingrid (AT · Parlak)", "voice": "de-AT-IngridNeural", "rate": "+2%", "pitch": "-2Hz", "mic": MIC_PROFILES[4]},
        {"id": "de_drv_5", "name": "Leni (CH · İnce)", "voice": "de-CH-LeniNeural", "rate": "+7%", "pitch": "+4Hz", "mic": MIC_PROFILES[5]},
    ],
    "en": [
        {"id": "en_drv_0", "name": "Oliver (UK · Deep)", "voice": "en-GB-OliverNeural", "rate": "+3%", "pitch": "-4Hz", "mic": MIC_PROFILES[0]},
        {"id": "en_drv_1", "name": "Hollie (UK · Crisp)", "voice": "en-GB-HollieNeural", "rate": "+6%", "pitch": "+2Hz", "mic": MIC_PROFILES[1]},
        {"id": "en_drv_2", "name": "Connor (IE · Fast)", "voice": "en-IE-ConnorNeural", "rate": "+9%", "pitch": "+2Hz", "mic": MIC_PROFILES[2]},
        {"id": "en_drv_3", "name": "Brian (US · Old Rig)", "voice": "en-US-BrianNeural", "rate": "-2%", "pitch": "-5Hz", "mic": MIC_PROFILES[3]},
        {"id": "en_drv_4", "name": "Emily (IE · Clear)", "voice": "en-IE-EmilyNeural", "rate": "+4%", "pitch": "-2Hz", "mic": MIC_PROFILES[4]},
        {"id": "en_drv_5", "name": "Emma (US · Thin Mic)", "voice": "en-US-EmmaNeural", "rate": "+7%", "pitch": "+3Hz", "mic": MIC_PROFILES[5]},
    ],
}

DRIVER_PROFILES.update({_lc: radio_lang.drivers(_lc, MIC_PROFILES) for _lc in radio_lang.LANGS})


def get_driver_profile(bus_id: Any, language: str = DEFAULT_LANGUAGE) -> Dict[str, Any]:
    """bus id -> one of the 6 driver voices, always the same one"""
    lang = language if language in DRIVER_PROFILES else DEFAULT_LANGUAGE
    pool = DRIVER_PROFILES[lang]
    digest = hashlib.md5(str(bus_id).encode("utf-8")).digest()
    idx = int.from_bytes(digest[:4], "big") % len(pool)
    return pool[idx]


LEVEL_PRIO = {"CRIT": 3, "WARN": 2, "INFO": 1, "SHARED": 0}

SOUND_CATEGORIES = ("horns", "city", "passengers", "radio_fx")

TEST_META_SAMPLES = [
    ("WARN", {
        "category": "traffic", "subtype": "jam",
        "dist_m": 320, "avg_kmh": 6, "veh_count": 5, "line": "13",
    }),
    ("WARN", {
        "category": "stop_brief", "subtype": "crowded",
        "stop_name": "Hauptbahnhof", "passengers": 14, "dist_m": 180, "line": "13",
    }),
    ("WARN", {
        "category": "schedule", "subtype": "late_warn",
        "line": "13", "delay_s": 180,
    }),
    ("INFO", {
        "category": "transfer", "subtype": "arrived",
        "stop_name": "ZOB", "target_line": "15", "line": "13",
    }),
    ("WARN", {
        "category": "bunching", "subtype": "ahead",
        "heading_rel": "ahead", "line": "13", "dist_m": 180, "delay_s": 240,
    }),
    ("CRIT", {
        "category": "health", "subtype": "air_low",
        "air_bar": 5.8, "line": "13",
    }),
]


# ---- A) alert text -> turkish speech ----
_ONES = ["", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz"]
_TENS = ["", "on", "yirmi", "otuz", "kırk", "elli", "altmış", "yetmiş", "seksen", "doksan"]


def int_to_tr(n: int) -> str:
    """number to turkish words"""
    n = int(n)
    if n < 0:
        return "eksi " + int_to_tr(-n)
    if n == 0:
        return "sıfır"
    parts = []
    if n >= 1000:
        th = n // 1000
        n %= 1000
        parts.append("bin" if th == 1 else f"{int_to_tr(th)} bin")
    if n >= 100:
        hu = n // 100
        n %= 100
        parts.append("yüz" if hu == 1 else f"{_ONES[hu]} yüz")
    if n >= 10:
        parts.append(_TENS[n // 10])
        n %= 10
    if n > 0:
        parts.append(_ONES[n])
    return " ".join(parts)


def float_to_tr(val: float, decimals: int = 1) -> str:
    """decimal number to turkish words ('5.8' -> 'beş virgül sekiz')"""
    s = f"{val:.{decimals}f}"
    if "." not in s:
        return int_to_tr(int(s))
    whole_s, frac_s = s.split(".", 1)
    frac_s = frac_s.rstrip("0")
    if not frac_s:
        return int_to_tr(int(whole_s))
    whole_tr = int_to_tr(int(whole_s))
    if len(frac_s) == 1:
        frac_tr = int_to_tr(int(frac_s))
    elif frac_s.startswith("0"):
        frac_tr = " ".join(int_to_tr(int(ch)) for ch in frac_s)
    else:
        frac_tr = int_to_tr(int(frac_s))
    return f"{whole_tr} virgül {frac_tr}"


def line_to_tr(line_str: str) -> str:
    """line number the way a turkish dispatcher says it"""
    s = str(line_str or "").strip()
    if not s:
        return "hat"
    if s.isdigit():
        return f"{int_to_tr(int(s))} numaralı hat"
    m = re.match(r"^([A-Za-zÇĞİÖŞÜçğıöşü]+)\s*0*(\d+)$", s)
    if m:
        prefix = m.group(1).upper()
        num = int(m.group(2))
        return f"{prefix} {int_to_tr(num)} hattı"
    m2 = re.match(r"^0*(\d+)([A-Za-zÇĞİÖŞÜçğıöşü]+)$", s)
    if m2:
        num = int(m2.group(1))
        suf = m2.group(2).upper()
        return f"{int_to_tr(num)} {suf} hattı"
    return f"{s} hattı"


def delay_mmss_to_tr(mmss: str) -> Tuple[str, str]:
    """'+3:00', '-1:30' -> (sign, spoken minutes and seconds)"""
    m = re.match(r"^([+-])?(\d+):(\d{2})$", mmss.strip())
    if not m:
        return "+", mmss
    sign = m.group(1) or "+"
    mins = int(m.group(2))
    secs = int(m.group(3))
    parts = []
    if mins > 0:
        parts.append(f"{int_to_tr(mins)} dakika")
    if secs > 0:
        parts.append(f"{int_to_tr(secs)} saniye")
    if not parts:
        parts.append("sıfır dakika")
    return sign, " ".join(parts)


def clean_stop_name(name: str) -> str:
    """make short forms in stop names readable for the voice"""
    s = str(name or "").strip()
    s = re.sub(r"\s+", " ", s)
    # keep the names, drop slashes and brackets
    s = s.replace("/", ", ").replace("_", " ")
    s = re.sub(r"\bHbf\.?\b", "Hauptbahnhof", s)
    s = re.sub(r"\bBf\.?\b", "Bahnhof", s)
    s = re.sub(r"\bStr\.?\b", "Strasse", s)
    return s.strip(" ,.")


def _generic_turkish_cleanup(text: str) -> str:
    """cleanup for any other alert text"""
    s = str(text or "").strip()
    s = s.replace("·", ", ").replace("—", ", ").replace("–", ", ")
    s = re.sub(r"~\s*(\d+)", lambda m: f"yaklaşık {int_to_tr(int(m.group(1)))}", s)
    s = re.sub(
        r"([+-]?\d+:\d{2})\s*(?:dk\.?)?",
        lambda m: delay_mmss_to_tr(m.group(1))[1],
        s,
    )
    s = re.sub(
        r"(\d+[.,]\d+)\s*bar\b",
        lambda m: f"{float_to_tr(float(m.group(1).replace(',', '.')))} bar",
        s,
        flags=re.I,
    )
    s = re.sub(
        r"(\d+[.,]\d+)\s*kJ\b",
        lambda m: f"{float_to_tr(float(m.group(1).replace(',', '.')))} kilojul",
        s,
        flags=re.I,
    )
    s = re.sub(r"(\d+)\s*km/h\b", lambda m: f"{int_to_tr(int(m.group(1)))} kilometre", s, flags=re.I)
    s = re.sub(r"(\d+)\s*°\s*C\b", lambda m: f"{int_to_tr(int(m.group(1)))} derece", s, flags=re.I)
    s = re.sub(r"(\d+)\s*dk\.?\b", lambda m: f"{int_to_tr(int(m.group(1)))} dakika", s, flags=re.I)
    s = re.sub(r"(\d+)\s*sn\.?\b", lambda m: f"{int_to_tr(int(m.group(1)))} saniye", s, flags=re.I)
    s = re.sub(r"(\d+)\s*m\b", lambda m: f"{int_to_tr(int(m.group(1)))} metre", s)
    s = re.sub(r"\bort\.\s*", "ortalama ", s, flags=re.I)
    s = re.sub(r"\bHAT\s+([A-Za-z0-9]+)\b", lambda m: line_to_tr(m.group(1)), s, flags=re.I)
    s = re.sub(r"\bASR\b", "çekiş kontrolü", s)
    s = re.sub(r"\(\s*\)", "", s)
    s = re.sub(r"\s*,\s*,+", ", ", s)
    s = re.sub(r"\s+", " ", s).strip(" ,.")
    if s and s[-1] not in ".!?":
        s += "."
    return s


# first letter big, turkish i aware
def _cap_tr(s: str) -> str:
    if not s:
        return s
    first = s[0]
    if first == "i":
        return "İ" + s[1:]
    if first == "ı":
        return "I" + s[1:]
    return first.upper() + s[1:]


def translate_alert_to_speech(category: str, title: str, message: str, level: str = "INFO") -> str:
    """turn the 6 alert types into turkish sentences"""
    cat = (category or "").strip().lower()
    ttl = (title or "").strip()
    msg = (message or "").strip()

    # 1. next stop info
    if cat == "stop_brief":
        parts = [p.strip() for p in msg.split("·", 1)]
        stop_name = clean_stop_name(parts[0]) if parts else ""
        rest = parts[1] if len(parts) > 1 else msg

        if "bekleyen yok" in rest.lower() or "0 yolcu" in rest.lower():
            if stop_name:
                return f"Sıradaki durak {stop_name}. Durakta bekleyen yolcu yok."
            return "Sıradaki durakta bekleyen yolcu yok."

        m_pax = re.search(r"(\d+)\s*yolcu", rest, re.I)
        if m_pax:
            n_pax = int(m_pax.group(1))
            n_tr = int_to_tr(n_pax)
            is_crowd = "yoğun" in rest.lower() or n_pax >= 12
            if is_crowd:
                return f"Sıradaki durak {stop_name}. Durakta yoğunluk var, {n_tr} yolcu bekliyor."
            return f"Sıradaki durak {stop_name}, {n_tr} yolcu bekliyor."

        m_dist = re.search(r"~?(\d+)\s*m\s*kaldı", rest, re.I)
        if m_dist:
            d_tr = int_to_tr(int(m_dist.group(1)))
            return f"Sıradaki durak {stop_name}, yaklaşık {d_tr} metre kaldı."

    # 2. traffic
    if cat == "traffic":
        m_tr = re.search(r"~?(\d+)\s*m\s*önde\s*ort\.?\s*(\d+)\s*km/h", msg, re.I)
        if m_tr:
            dist_tr = int_to_tr(int(m_tr.group(1)))
            spd_val = int(m_tr.group(2))
            if spd_val <= 1:
                return f"Dikkat, yaklaşık {dist_tr} metre ileride trafik tamamen durmuş durumda."
            spd_tr = int_to_tr(spd_val)
            return f"Dikkat, yaklaşık {dist_tr} metre ileride trafik sıkışık, ortalama hız {spd_tr} kilometre."

    # 3. transfer
    if cat == "transfer":
        # "Aktarma: ZOB durağına Hat 15 giriş yaptı · kısa bekleme önerilir"
        m_arr = re.search(r"Aktarma:\s*(.+?)\s+durağına\s+Hat\s+([A-Za-z0-9]+)\s+giriş yaptı", msg, re.I)
        if m_arr:
            st = clean_stop_name(m_arr.group(1))
            ln = line_to_tr(m_arr.group(2))
            return f"Aktarma bilgisi. {st} durağına {ln} giriş yaptı, kısa bir bekleme önerilir."
        # "Aktarma: Hat 15 ~45 sn içinde ZOB durağında olacak"
        m_eta = re.search(r"Aktarma:\s*Hat\s+([A-Za-z0-9]+)\s+~?(\d+)\s*sn\s*içinde\s+(.+?)\s+durağında", msg, re.I)
        if m_eta:
            ln = line_to_tr(m_eta.group(1))
            eta_tr = int_to_tr(int(m_eta.group(2)))
            st = clean_stop_name(m_eta.group(3))
            return f"Aktarma bilgisi. {ln}, yaklaşık {eta_tr} saniye içinde {st} durağında olacak."

    # 4. bunching / pace
    if cat == "bunching":
        m_ln = re.search(r"HAT\s+([A-Za-z0-9]+)", ttl, re.I)
        ln_phrase = line_to_tr(m_ln.group(1)) if m_ln else "Hattın"
        m_ahead = re.search(r"Öndeki araç\s+(\d+)\s*m\s*ileride\s*\(([^)]+)\)", msg, re.I)
        if m_ahead:
            d_tr = int_to_tr(int(m_ahead.group(1)))
            sign, del_tr = delay_mmss_to_tr(m_ahead.group(2))
            del_part = ""
            if m_ahead.group(2).strip() != "--" and del_tr != "sıfır dakika":
                del_part = f", {del_tr} gecikmede" if sign != "-" else f", {del_tr} erken gidiyor"
            return _cap_tr(f"{ln_phrase} dikkat. Öndeki araç {d_tr} metre ileride{del_part}. Tempoyu biraz düşür.")
        m_behind = re.search(r"Arkandaki araç\s+(\d+)\s*m\s*yaklaştı", msg, re.I)
        if m_behind:
            d_tr = int_to_tr(int(m_behind.group(1)))
            return _cap_tr(f"{ln_phrase}. Arkandaki araç {d_tr} metreye kadar yaklaştı, tempoyu koru.")

    # 5. early / late
    if cat == "schedule":
        m_late = re.search(r"Hat\s+([A-Za-z0-9]+)\s+([+-]?\d+:\d{2})\s*gecikme", msg, re.I)
        if m_late:
            ln_phrase = line_to_tr(m_late.group(1))
            _s, del_tr = delay_mmss_to_tr(m_late.group(2))
            if "kısa tut" in msg.lower() or level == "CRIT":
                return _cap_tr(f"{ln_phrase}, {del_tr} gecikmedesin. Durak süresini kısa tut.")
            return _cap_tr(f"{ln_phrase}, {del_tr} gecikmedesin.")
        m_early = re.search(r"Tarifeden\s+([+-]?\d+:\d{2})\s*öndesin", msg, re.I)
        if m_early:
            _s, del_tr = delay_mmss_to_tr(m_early.group(1))
            return f"Dikkat, tarifeden {del_tr} erken gidiyorsun. Sıradaki durakta zaman eşitlemesi yap."

    # 6. vehicle health
    if cat == "health":
        low_msg = msg.lower()
        if "darbe" in low_msg or "hasar" in ttl.lower():
            return "Acil durum, merkez arıyor. Araçta yüksek darbe kaydedildi, derhal aracı kontrol et."
        if "kaygan" in low_msg or "çekiş" in low_msg:
            return "Dikkat, bulunduğun bölgede zemin kaygan. Üst üste çekiş kaybı algılandı, kontrollü ilerle."
        m_air = re.search(r"(\d+[.,]\d+)\s*bar", msg, re.I)
        if "hava basıncı" in low_msg and m_air:
            b_tr = float_to_tr(float(m_air.group(1).replace(",", ".")))
            return f"Acil uyarı. Fren hava basıncı {b_tr} bara düştü, kompresör dolumunu bekle."
        m_eng = re.search(r"(\d+)\s*°\s*C", msg, re.I)
        if "sıcaklığı" in low_msg and m_eng:
            t_tr = int_to_tr(int(m_eng.group(1)))
            return f"Acil uyarı. Motor sıcaklığı {t_tr} dereceye çıktı. Yükü azalt ve soğutmayı kontrol et."

    return _generic_turkish_cleanup(msg or ttl)


# seconds as spoken time, turkish
def _dur_sec_to_tr(sec: int) -> str:
    a = abs(int(round(sec)))
    m, s = a // 60, a % 60
    parts = []
    if m > 0:
        parts.append(f"{int_to_tr(m)} dakika")
    if s >= 10 or m == 0:
        parts.append(f"{int_to_tr(s)} saniye")
    return " ".join(parts)


# same in german
def _dur_sec_to_de(sec: int) -> str:
    a = abs(int(round(sec)))
    m, s = a // 60, a % 60
    parts = []
    if m == 1:
        parts.append("eine Minute")
    elif m > 1:
        parts.append(f"{m} Minuten")
    if s >= 15 and m < 5:
        parts.append("eine Sekunde" if s == 1 else f"{s} Sekunden")
    elif m == 0:
        parts.append("eine Sekunde" if s == 1 else f"{s} Sekunden")
    return " ".join(parts)


# same in english
def _dur_sec_to_en(sec: int) -> str:
    a = abs(int(round(sec)))
    m, s = a // 60, a % 60
    parts = []
    if m == 1:
        parts.append("1 minute")
    elif m > 1:
        parts.append(f"{m} minutes")
    if s >= 15 and m < 5:
        parts.append("1 second" if s == 1 else f"{s} seconds")
    elif m == 0:
        parts.append("1 second" if s == 1 else f"{s} seconds")
    return " ".join(parts)


def _format_float_de(val: float) -> str:
    return f"{float(val):.1f}".replace(".", ",")


_WITTY_LAST_IDX: Dict[str, int] = {}
_WITTY_LOCK = threading.Lock()


def _pick_witty_line(pool_key: str, options: List[str], chance: float = 0.56) -> Optional[str]:
    """picks a dry joke line about 56% of the time, None = use the normal line"""
    if not options:
        return None
    if random.random() > chance:
        return None
    with _WITTY_LOCK:
        last = _WITTY_LAST_IDX.get(pool_key, -1)
        idxs = [i for i in range(len(options)) if i != last] or [0]
        choice = random.choice(idxs)
        _WITTY_LAST_IDX[pool_key] = choice
        return options[choice]


def _build_witty_override(
    lang: str,
    cat: str,
    sub: str,
    meta: Dict[str, Any],
) -> Optional[str]:
    """dry dispatcher remarks, does not repeat"""
    delay_s = meta.get("delay_s")
    spd_kmh = meta.get("spd_kmh")
    lim_kmh = meta.get("spd_lim")

    # 1. too early
    if cat == "schedule" and sub == "early":
        sec = abs(int(delay_s or 120))
        if lang == "tr":
            dur = _dur_sec_to_tr(sec)
            return _pick_witty_line("tr:early", [
                f"Kaptan, {dur} erken gidiyorsun, yolcuları değil zaman makinesini yakalayacağız, biraz gazdan çek.",
                f"Merkez arıyor kaptan. {_cap_tr(dur)} öndesin, duraktaki adam daha ayakkabısını giymedi, biraz bekle.",
                f"Kaptan {dur} erken olmuşsun, acelemiz yok, sıradaki durakta bir nefes alalım.",
                f"Tarifeden {dur} öndesin kaptan, uçuş izni vermedik, sıradaki durakta zamanı eşitle.",
            ])
        if lang == "de":
            dur = _dur_sec_to_de(sec)
            return _pick_witty_line("de:early", [
                f"Kollege, du bist {dur} zu früh. Die Fahrgäste wollen mitfahren, nicht hinterherwinken. Bitte am nächsten Halt abwarten.",
                f"Leitstelle an Fahrzeug. {dur} Verfrühung, wir fahren Linienverkehr und kein Zeitfahren. Kurz warten am Halt.",
                f"Du liegst {dur} vor dem Plan, Kollege. Lass die Leute auch noch einsteigen, Zeitausgleich am nächsten Halt.",
            ])
        dur = _dur_sec_to_en(sec)
        return _pick_witty_line("en:early", [
            f"Control to bus. You're {dur} early, mate. Passengers like catching the bus, not chasing it. Hold at the next stop.",
            f"Running {dur} ahead of schedule, driver. No bonus points for finishing early, ease off and regulate.",
            f"You're {dur} early, driver. Give the folks at the next stop a fighting chance, hold for timing.",
        ])

    # 2. too late
    if cat == "schedule" and sub in ("late_warn", "late_crit"):
        sec = abs(int(delay_s or 240))
        if lang == "tr":
            dur = _dur_sec_to_tr(sec)
            return _pick_witty_line("tr:late", [
                f"{_cap_tr(dur)} rötar oldu kaptan, manzara güzelse biz de gelelim, biraz toparla.",
                f"Kaptan {dur} gecikmedesin, arkadaki hat neredeyse tamponuna yapıştı, durakları kısa tutalım.",
                f"Merkezden kaptana. {_cap_tr(dur)} rötar yazdık, turistik geziyi bitirdiysek biraz tempo verelim.",
                f"Kaptan {dur} geride kaldın, yolcuların çay saati geldi, imkan varsa biraz topla.",
            ])
        if lang == "de":
            dur = _dur_sec_to_de(sec)
            return _pick_witty_line("de:late", [
                f"Kollege, {dur} Verspätung. Wenn die Aussicht schön ist, sag Bescheid, ansonsten bitte etwas aufholen.",
                f"Leitstelle an Fahrzeug. {dur} hinter dem Plan, wir machen hier keine Stadtrundfahrt. Haltezeiten kurz halten.",
                f"Du hast {dur} Verspätung, Kollege. Der nächste Kurs rückt schon auf, bitte zügig weiter.",
            ])
        dur = _dur_sec_to_en(sec)
        return _pick_witty_line("en:late", [
            f"Control to bus. {dur} down, driver. Nice scenery out there, or are we going to try and make some of it back?",
            f"You're {dur} behind, mate. Keep the stop dwell tight before the bus behind catches your bumper.",
            f"Control here, {dur} late on the board. Let's wrap up the sightseeing tour and pick up the pace safely.",
        ])

    # 3. speeding
    if cat == "violation" and sub == "speeding":
        sp = int(round(float(spd_kmh or 70)))
        lm = int(round(float(lim_kmh))) if lim_kmh else None
        if lang == "tr":
            sp_tr = int_to_tr(sp)
            lim_part = f"burada sınır {int_to_tr(lm)}, " if lm else ""
            return _pick_witty_line("tr:speed", [
                f"{_cap_tr(sp_tr)} kilometreyi gördün kaptan, otobüs sürüyoruz pist aracı değil, topla şunu.",
                f"Kaptan {lim_part}{sp_tr} kilometreyle gidiyorsun, arkadaki yolcular tutunacak yer arıyor, biraz kes gazı.",
                f"Merkezden kaptana. Hız {sp_tr} kilometre, radar cezası maaştan kesilir bilgin olsun, düşür hızı.",
                f"Kaptan {sp_tr} olmuş hızın, alçak uçuşa geçmeden ayağını gazdan çek.",
            ], chance=0.65)
        if lang == "de":
            lim_part = f"Hier sind {lm}, " if lm else ""
            return _pick_witty_line("de:speed", [
                f"Kollege, du bist bei {sp} Sachen. Wir fahren einen Linienbus und keinen Rennwagen, nimm das Gas raus.",
                f"Leitstelle an Fahrzeug. {lim_part}{sp} Kilometer pro Stunde, die Fahrgäste hängen schon an den Stangen. Langsamer bitte.",
                f"Bei {sp} km/h meldet sich gleich der Blitzer, Kollege. Bitte Tempo runter.",
            ], chance=0.65)
        lim_part = f"in a {lm} zone, " if lm else ""
        return _pick_witty_line("en:speed", [
            f"Control to bus. You're doing {sp} there, driver. It's a service bus, not a track car, bring it down.",
            f"Easy on the throttle, mate, {sp} {lim_part}passengers in the back aren't strapped in.",
            f"Showing {sp} on the tracker, driver. Let's avoid a speeding ticket today, ease off.",
        ], chance=0.65)

    # 4. red light, only if the game confirmed it
    if cat == "violation" and sub == "red_light":
        if lang == "tr":
            return _pick_witty_line("tr:redlight", [
                "Kırmızı ışığı dekor diye koymadılar kaptan, merkezde gördük, gözüm üstünde.",
                "Kaptan o ışık kırmızıydı, yeşil olmasını beklemeden geçmişsin, bir dahakine dikkat et.",
                "Merkezden kaptana. Kırmızı ışık ihlali düştü ekrana, trafik kamerası senden selam bekliyor, dikkatli ol.",
            ], chance=0.70)
        if lang == "de":
            return _pick_witty_line("de:redlight", [
                "Kollege, die rote Ampel steht da nicht nur zur Deko. Wir haben's hier auf dem Schirm, bitte aufpassen.",
                "Leitstelle an Fahrzeug. Rotlichtverstoß gemeldet, dunkelgelb gilt nicht mehr. Beim nächsten Mal anhalten.",
                "Die Ampel war rot, Kollege. Das gibt Ärger mit der Verkehrsaufsicht, Auge drauf behalten.",
            ], chance=0.70)
        return _pick_witty_line("en:redlight", [
            "Control to bus. That red light isn't just street decoration, driver. We saw it on the desk, watch the signals.",
            "That was well past amber, mate. Red light logged on the tracker, keep it clean at the junctions.",
            "Control here. Red signal violation just popped up, driver. Eyes up at the lights, please.",
        ], chance=0.70)

    return None


def build_speech_from_meta(
    meta: Optional[Dict[str, Any]],
    language: str = DEFAULT_LANGUAGE,
    fallback_category: str = "",
    fallback_title: str = "",
    fallback_message: str = "",
    level: str = "INFO",
    tone: str = "pro",
) -> str:
    """builds the announcement from speech_meta in the chosen language, optional dry humor, falls back to the plain text"""
    lang = language if language in VOICE_CATALOG else DEFAULT_LANGUAGE
    if lang in radio_lang.LANGS:
        info = dict(meta) if isinstance(meta, dict) else {}
        info["stop_name"] = clean_stop_name(info.get("stop_name") or "")
        return radio_lang.speech(lang, info, fallback_title, level)
    if not isinstance(meta, dict) or not meta.get("category"):
        if lang == "tr":
            return translate_alert_to_speech(fallback_category, fallback_title, fallback_message, level)
        if lang == "de":
            return f"Leitstelle an Fahrzeug. {fallback_title or 'Meldung'}."
        return f"Control to bus. {fallback_title or 'Dispatch update'}."

    cat = str(meta.get("category") or "").lower()
    sub = str(meta.get("subtype") or "").lower()

    if tone == "witty":
        witty_txt = _build_witty_override(lang, cat, sub, meta)
        if witty_txt:
            return witty_txt

    stop = clean_stop_name(meta.get("stop_name") or "")
    line = str(meta.get("line") or "").strip()
    tline = str(meta.get("target_line") or "").strip()
    pax = meta.get("passengers")
    dist_m = meta.get("dist_m")
    avg_kmh = meta.get("avg_kmh")
    eta_s = meta.get("eta_s")
    delay_s = meta.get("delay_s")
    air_bar = meta.get("air_bar")
    eng_temp = meta.get("eng_temp")
    spd_kmh = meta.get("spd_kmh")
    lim_kmh = meta.get("spd_lim")

    # ---- german ----
    if lang == "de":
        if cat == "stop_brief":
            if sub == "empty" or (pax is not None and int(pax) <= 0):
                return f"Nächster Halt {stop}. Keine Fahrgäste am Halt." if stop else "Keine Fahrgäste am nächsten Halt."
            if sub == "crowded" and pax is not None:
                return f"Leitstelle an Fahrzeug. Nächster Halt {stop}, hohes Fahrgastaufkommen, {int(pax)} Fahrgäste warten."
            if pax is not None:
                n = int(pax)
                noun = "Fahrgast wartet" if n == 1 else "Fahrgäste warten"
                return f"Nächster Halt {stop}, {n} {noun}."
            if dist_m is not None:
                return f"Nächster Halt {stop} in rund {int(dist_m)} Metern."
            return f"Nächster Halt {stop}."

        if cat == "traffic":
            d = int(dist_m or 250)
            v = int(avg_kmh if avg_kmh is not None else 6)
            if v <= 1:
                return f"Leitstelle an Fahrzeug. Achtung, Verkehrsstillstand in rund {d} Metern voraus."
            return f"Leitstelle an Fahrzeug. Achtung, stockender Verkehr in rund {d} Metern, Schnitt {v} Kilometer pro Stunde."

        if cat == "transfer":
            if sub == "arrived":
                return f"Anschluss am Halt {stop}, Linie {tline} trifft ein. Bitte kurz warten."
            eta = int(eta_s or 45)
            return f"Anschlussinfo. Linie {tline} erreicht den Halt {stop} in rund {eta} Sekunden."

        if cat == "bunching":
            ln_txt = f"Linie {line}" if line else "Fahrzeug"
            d = int(dist_m or 180)
            if sub == "behind" or meta.get("heading_rel") == "behind":
                return f"Leitstelle an {ln_txt}. Nachfolgendes Fahrzeug hat auf {d} Meter aufgeschlossen. Bitte Tempo halten."
            del_part = ""
            if delay_s is not None and abs(float(delay_s)) >= 30.0:
                dur = _dur_sec_to_de(int(round(float(delay_s))))
                del_part = f", {dur} Verspätung" if float(delay_s) >= 0 else f", {dur} Verfrühung"
            return f"Leitstelle an {ln_txt}. Achtung, Pulkbildung. Vorausfahrendes Fahrzeug {d} Meter voraus{del_part}. Bitte Abstand halten."

        if cat == "schedule":
            ln_txt = f"Linie {line}" if line else "Fahrzeug"
            dur = _dur_sec_to_de(int(delay_s or 180))
            if sub == "early":
                return f"Achtung, {dur} Verfrühung. Bitte am nächsten Halt Zeitausgleich abwarten."
            if sub == "late_crit" or level == "CRIT":
                return f"Leitstelle an {ln_txt}. {dur} Verspätung. Bitte Haltezeit kurz halten."
            return f"{ln_txt}, {dur} Verspätung."

        if cat == "health":
            if sub == "crash":
                return "Leitstelle an Fahrzeug. Starker Aufprall registriert. Bitte Fahrzeug sofort prüfen."
            if sub == "slip":
                return "Achtung, glatte Fahrbahn im Abschnitt. Wiederholter Traktionsverlust gemeldet, bitte vorsichtig fahren."
            if sub == "air_low":
                bar_s = _format_float_de(air_bar if air_bar is not None else 5.8)
                return f"Achtung, Bremsdruck niedrig bei {bar_s} Bar. Bitte Druckaufbau abwarten."
            if sub == "eng_hot":
                t_i = int(round(eng_temp if eng_temp is not None else 99))
                return f"Achtung, Motortemperatur erhöht auf {t_i} Grad. Bitte Last reduzieren und Kühlung prüfen."

        if cat == "violation":
            if sub == "speeding":
                sp = int(round(float(spd_kmh or 70)))
                if lim_kmh:
                    return f"Leitstelle an Fahrzeug. Achtung, Geschwindigkeit {sp} bei Tempolimit {int(lim_kmh)}. Bitte Tempo reduzieren."
                return f"Leitstelle an Fahrzeug. Achtung, Geschwindigkeit {sp} Kilometer pro Stunde. Bitte Tempo reduzieren."
            if sub == "red_light":
                return "Leitstelle an Fahrzeug. Achtung, Rotlichtverstoß registriert. Bitte Signale beachten."

        return f"Leitstelle an Fahrzeug. {fallback_title or 'Hinweis'}."

    # ---- english ----
    if lang == "en":
        if cat == "stop_brief":
            if sub == "empty" or (pax is not None and int(pax) <= 0):
                return f"Next stop {stop}. No passengers waiting." if stop else "No passengers waiting at the next stop."
            if sub == "crowded" and pax is not None:
                return f"Control to bus. Next stop {stop}, heavy crowd, {int(pax)} passengers waiting."
            if pax is not None:
                n = int(pax)
                noun = "passenger waiting" if n == 1 else "passengers waiting"
                return f"Next stop {stop}, {n} {noun}."
            if dist_m is not None:
                return f"Next stop {stop} in about {int(dist_m)} meters."
            return f"Next stop {stop}."

        if cat == "traffic":
            d = int(dist_m or 250)
            v = int(avg_kmh if avg_kmh is not None else 6)
            if v <= 1:
                return f"Control to bus. Caution, traffic at a standstill about {d} meters ahead."
            return f"Control to bus. Caution, heavy traffic about {d} meters ahead, average {v} kilometers per hour."

        if cat == "transfer":
            if sub == "arrived":
                return f"Connection at {stop}, route {tline} arriving. Please hold briefly."
            eta = int(eta_s or 45)
            return f"Connection update. Route {tline} arriving at {stop} in about {eta} seconds."

        if cat == "bunching":
            ln_txt = f"route {line}" if line else "bus"
            d = int(dist_m or 180)
            if sub == "behind" or meta.get("heading_rel") == "behind":
                return f"Control to {ln_txt}. Following bus closing in at {d} meters. Maintain your pace."
            del_part = ""
            if delay_s is not None and abs(float(delay_s)) >= 30.0:
                dur = _dur_sec_to_en(int(round(float(delay_s))))
                del_part = f", {dur} behind schedule" if float(delay_s) >= 0 else f", {dur} ahead of schedule"
            return f"Control to {ln_txt}. Bunching detected, bus {d} meters ahead{del_part}. Ease your pace."

        if cat == "schedule":
            ln_txt = f"Route {line}" if line else "Bus"
            dur = _dur_sec_to_en(int(delay_s or 180))
            if sub == "early":
                return f"Caution, you are {dur} ahead of schedule. Hold at the next stop to regulate timing."
            if sub == "late_crit" or level == "CRIT":
                return f"Control to {ln_txt.lower()}. You are {dur} behind schedule. Keep stop dwell times short."
            return f"{ln_txt}, you are {dur} behind schedule."

        if cat == "health":
            if sub == "crash":
                return "Control to bus. High impact detected. Check your vehicle immediately."
            if sub == "slip":
                return "Caution, slippery road in your sector. Repeated wheel slip detected, drive carefully."
            if sub == "air_low":
                bar_s = f"{float(air_bar if air_bar is not None else 5.8):.1f}"
                return f"Caution, low air pressure at {bar_s} bar. Wait for compressor buildup."
            if sub == "eng_hot":
                t_i = int(round(eng_temp if eng_temp is not None else 99))
                return f"Caution, high engine temperature at {t_i} degrees. Reduce load and monitor cooling."

        if cat == "violation":
            if sub == "speeding":
                sp = int(round(float(spd_kmh or 70)))
                if lim_kmh:
                    return f"Control to bus. Caution, speed {sp} in a {int(lim_kmh)} zone. Reduce speed."
                return f"Control to bus. Caution, speed {sp} kilometers per hour. Reduce speed."
            if sub == "red_light":
                return "Control to bus. Caution, red light violation logged. Observe traffic signals."

        return f"Control to bus. {fallback_title or 'Dispatch advisory'}."

    # ---- turkish ----
    if cat == "stop_brief":
        if sub == "empty" or (pax is not None and int(pax) <= 0):
            return f"Sıradaki durak {stop}. Durakta bekleyen yolcu yok." if stop else "Sıradaki durakta bekleyen yolcu yok."
        if sub == "crowded" and pax is not None:
            return f"Sıradaki durak {stop}. Durakta yoğunluk var, {int_to_tr(int(pax))} yolcu bekliyor."
        if pax is not None:
            return f"Sıradaki durak {stop}, {int_to_tr(int(pax))} yolcu bekliyor."
        if dist_m is not None:
            return f"Sıradaki durak {stop}, yaklaşık {int_to_tr(int(dist_m))} metre kaldı."
        return f"Sıradaki durak {stop}."

    if cat == "traffic":
        d_tr = int_to_tr(int(dist_m or 250))
        v_i = int(avg_kmh if avg_kmh is not None else 6)
        if v_i <= 1:
            return f"Dikkat, yaklaşık {d_tr} metre ileride trafik tamamen durmuş durumda."
        return f"Dikkat, yaklaşık {d_tr} metre ileride trafik sıkışık, ortalama hız {int_to_tr(v_i)} kilometre."

    if cat == "transfer":
        ln_tr = line_to_tr(tline)
        if sub == "arrived":
            return f"Aktarma bilgisi. {stop} durağına {ln_tr} giriş yaptı, kısa bir bekleme önerilir."
        eta_tr = int_to_tr(int(eta_s or 45))
        return f"Aktarma bilgisi. {ln_tr}, yaklaşık {eta_tr} saniye içinde {stop} durağında olacak."

    if cat == "bunching":
        ln_tr = line_to_tr(line) if line else "Hattın"
        d_tr = int_to_tr(int(dist_m or 180))
        if sub == "behind" or meta.get("heading_rel") == "behind":
            return _cap_tr(f"{ln_tr}. Arkandaki araç {d_tr} metreye kadar yaklaştı, tempoyu koru.")
        del_part = ""
        if delay_s is not None and abs(float(delay_s)) >= 30.0:
            dur = _dur_sec_to_tr(int(round(float(delay_s))))
            del_part = f", {dur} gecikmede" if float(delay_s) >= 0 else f", {dur} erken gidiyor"
        return _cap_tr(f"{ln_tr} dikkat. Öndeki araç {d_tr} metre ileride{del_part}. Tempoyu biraz düşür.")

    if cat == "schedule":
        ln_tr = line_to_tr(line) if line else "Araç"
        dur = _dur_sec_to_tr(int(delay_s or 180))
        if sub == "early":
            return f"Dikkat, tarifeden {dur} erken gidiyorsun. Sıradaki durakta zaman eşitlemesi yap."
        if sub == "late_crit" or level == "CRIT":
            return _cap_tr(f"{ln_tr}, {dur} gecikmedesin. Durak süresini kısa tut.")
        return _cap_tr(f"{ln_tr}, {dur} gecikmedesin.")

    if cat == "health":
        if sub == "crash":
            return "Acil durum, merkez arıyor. Araçta yüksek darbe kaydedildi, derhal aracı kontrol et."
        if sub == "slip":
            return "Dikkat, bulunduğun bölgede zemin kaygan. Üst üste çekiş kaybı algılandı, kontrollü ilerle."
        if sub == "air_low":
            b_tr = float_to_tr(float(air_bar if air_bar is not None else 5.8))
            return f"Acil uyarı. Fren hava basıncı {b_tr} bara düştü, kompresör dolumunu bekle."
        if sub == "eng_hot":
            t_tr = int_to_tr(int(round(eng_temp if eng_temp is not None else 99)))
            return f"Acil uyarı. Motor sıcaklığı {t_tr} dereceye çıktı. Yükü azalt ve soğutmayı kontrol et."

    if cat == "violation":
        if sub == "speeding":
            sp_tr = int_to_tr(int(round(float(spd_kmh or 70))))
            if lim_kmh:
                return f"Dikkat, hız {sp_tr} kilometre, hız sınırı {int_to_tr(int(lim_kmh))}. Hızı düşür."
            return f"Dikkat, hız {sp_tr} kilometreye ulaştı. Hızı düşür."
        if sub == "red_light":
            return "Dikkat, kırmızı ışık ihlali kaydedildi. Kavşaklarda trafik ışıklarına uyalım."

    return translate_alert_to_speech(fallback_category, fallback_title, fallback_message, level)


# ---- B) radio effect in numpy ----
def _butterworth_bandpass_fft(
    x: np.ndarray,
    sr: int = SAMPLE_RATE,
    f_lo: float = 300.0,
    f_hi: float = 3000.0,
    presence_hz: float = 1550.0,
    presence_db: float = 2.6,
    tilt_db: float = 0.0,
) -> np.ndarray:
    """4th order butterworth bandpass + presence + tilt, done with rfft"""
    n = len(x)
    if n == 0:
        return x.astype(np.float32)
    pad = min(4096, max(1024, n // 4))
    n_fft = 1 << (n + pad - 1).bit_length()
    spec = np.fft.rfft(x.astype(np.float64), n=n_fft)
    freqs = np.fft.rfftfreq(n_fft, d=1.0 / sr)

    # lowpass, 2nd order twice
    w_hi = freqs / max(600.0, float(f_hi))
    h_lp = 1.0 / (1.0 - w_hi * w_hi + 1j * math.sqrt(2.0) * w_hi)
    h_lp = h_lp * h_lp

    # highpass, 2nd order twice
    w_lo = freqs / max(120.0, float(f_lo))
    h_hp = -(w_lo * w_lo) / (1.0 - w_lo * w_lo + 1j * math.sqrt(2.0) * w_lo)
    h_hp[0] = 0.0
    h_hp = h_hp * h_hp

    # small boost for clear speech
    if abs(presence_db) > 0.01:
        gain_lin = 10.0 ** (presence_db / 20.0) - 1.0
        sigma = max(180.0, presence_hz * 0.42)
        h_pres = 1.0 + gain_lin * np.exp(-0.5 * ((freqs - presence_hz) / sigma) ** 2)
    else:
        h_pres = 1.0

    # bass/treble tilt, makes every radio sound different
    if abs(tilt_db) > 0.05:
        safe_f = np.maximum(freqs, 120.0)
        octs = np.clip(np.log2(safe_f / 1100.0), -2.0, 2.0)
        h_tilt = 10.0 ** ((tilt_db * octs) / 40.0)
    else:
        h_tilt = 1.0

    y = np.fft.irfft(spec * h_hp * h_lp * h_pres * h_tilt, n=n_fft)[:n]
    return y.astype(np.float32)


def _synth_ptt_open(sr: int = SAMPLE_RATE, rng: Optional[np.random.Generator] = None) -> np.ndarray:
    """ptt key down click"""
    if rng is None:
        rng = np.random.default_rng(1337)
    dur_s = 0.115
    n = int(sr * dur_s)
    out = np.zeros(n, dtype=np.float32)

    # 1. switch click (0..12 ms)
    n_clk = int(sr * 0.012)
    t_clk = np.arange(n_clk, dtype=np.float32) / sr
    click = (
        rng.normal(0.0, 0.35, n_clk).astype(np.float32)
        + 0.30 * np.sin(2.0 * np.pi * 1950.0 * t_clk)
        + 0.18 * np.sin(2.0 * np.pi * 920.0 * t_clk)
    ) * np.exp(-t_clk / 0.0022).astype(np.float32)
    out[:n_clk] += click * 0.52

    # 2. short hiss (8..68 ms)
    s0, s1 = int(sr * 0.008), int(sr * 0.068)
    nh = s1 - s0
    hiss = rng.normal(0.0, 0.055, nh).astype(np.float32)
    env = np.maximum(0.0, np.sin(np.linspace(0.0, np.pi, nh, dtype=np.float32))) ** 0.7
    out[s0:s1] += hiss * env

    # 3. quiet ping (22..72 ms, 1240 Hz)
    p0, p1 = int(sr * 0.022), int(sr * 0.072)
    np_len = p1 - p0
    tp = np.arange(np_len, dtype=np.float32) / sr
    penv = np.hanning(np_len).astype(np.float32)
    out[p0:p1] += (0.095 * np.sin(2.0 * np.pi * 1240.0 * tp) * penv).astype(np.float32)

    out = _butterworth_bandpass_fft(out, sr=sr, f_lo=350.0, f_hi=3200.0, presence_db=0.0)
    return np.clip(out, -0.85, 0.85).astype(np.float32)


def _synth_ptt_close(sr: int = SAMPLE_RATE, rng: Optional[np.random.Generator] = None) -> np.ndarray:
    """squelch tail when the key is released"""
    if rng is None:
        rng = np.random.default_rng(7331)
    dur_s = 0.145
    n = int(sr * dur_s)
    out = np.zeros(n, dtype=np.float32)

    # 1. soft roger beep (6..54 ms, 920 Hz)
    r0, r1 = int(sr * 0.006), int(sr * 0.054)
    nr = r1 - r0
    tr = np.arange(nr, dtype=np.float32) / sr
    out[r0:r1] += (0.085 * np.sin(2.0 * np.pi * 920.0 * tr) * np.hanning(nr)).astype(np.float32)

    # 2. squelch hiss (46..132 ms)
    q0, q1 = int(sr * 0.046), int(sr * 0.132)
    nq = q1 - q0
    tq = np.arange(nq, dtype=np.float32) / sr
    q_env = np.minimum(1.0, tq / 0.006) * np.exp(-tq / 0.032)
    out[q0:q1] += (rng.normal(0.0, 0.095, nq).astype(np.float32) * q_env).astype(np.float32)

    # 3. key release (118..134 ms)
    c0, c1 = int(sr * 0.118), int(sr * 0.134)
    nc = c1 - c0
    tc = np.arange(nc, dtype=np.float32) / sr
    out[c0:c1] += (0.20 * np.sin(2.0 * np.pi * 680.0 * tc) * np.exp(-tc / 0.0025)).astype(np.float32)

    out = _butterworth_bandpass_fft(out, sr=sr, f_lo=380.0, f_hi=3300.0, presence_db=0.0)
    return np.clip(out, -0.85, 0.85).astype(np.float32)


def synth_fallback_radio_chime(sr: int = SAMPLE_RATE, level: str = "INFO") -> np.ndarray:
    """local chime when edge-tts is offline"""
    dur = 0.28 if level != "CRIT" else 0.36
    n = int(sr * dur)
    out = np.zeros(n, dtype=np.float32)
    notes = [(784.0, 0.0, 0.11), (1046.5, 0.11, 0.14)] if level != "CRIT" else [
        (880.0, 0.0, 0.10), (659.25, 0.11, 0.10), (880.0, 0.22, 0.12)
    ]
    for freq, start_s, len_s in notes:
        i0 = int(sr * start_s)
        i1 = min(n, i0 + int(sr * len_s))
        m = i1 - i0
        if m <= 0:
            continue
        t = np.arange(m, dtype=np.float32) / sr
        env = np.hanning(m).astype(np.float32)
        sig = 0.22 * np.sin(2.0 * np.pi * freq * t) + 0.06 * np.sin(2.0 * np.pi * (freq * 2.0) * t)
        out[i0:i1] += (sig * env).astype(np.float32)
    return np.clip(out, -0.75, 0.75).astype(np.float32)


def apply_radio_dsp(
    pcm_mono: np.ndarray,
    sr: int = SAMPLE_RATE,
    mic_profile: Optional[Dict[str, Any]] = None,
    distance_m: Optional[float] = None,
) -> np.ndarray:
    """whole radio chain: trim silence, bandpass, level + soft clip, noise, distance, ptt clicks
    farther buses sound quieter, narrower and noisier"""
    x = np.asarray(pcm_mono, dtype=np.float32).reshape(-1)
    if x.size == 0:
        return x

    prof = mic_profile if isinstance(mic_profile, dict) else DISPATCHER_MIC_PROFILE
    base_flo = float(prof.get("f_lo", 300.0))
    base_fhi = float(prof.get("f_hi", 3000.0))
    pres_hz = float(prof.get("presence_hz", 1550.0))
    pres_db = float(prof.get("presence_db", 2.6))
    tilt_db = float(prof.get("tilt_db", 0.0))
    drive = float(prof.get("drive", 1.85))
    base_hiss = float(prof.get("hiss", 0.0110))

    # 0 up to 400 m, 1 from 2200 m
    dist_f = 0.0
    if distance_m is not None:
        try:
            dm = float(distance_m)
            if dm > 400.0:
                dist_f = max(0.0, min(1.0, (dm - 400.0) / 1800.0))
        except Exception:
            dist_f = 0.0

    f_lo = base_flo + 140.0 * dist_f
    f_hi = max(f_lo + 950.0, base_fhi - 680.0 * dist_f)
    hiss_rms = base_hiss * (1.0 + 2.35 * dist_f)
    dist_gain = 1.0 - 0.34 * dist_f  # -2.1 dB at 1500 m, -3.6 dB at 2200 m

    # cut long silence, keep 35 ms
    peak0 = float(np.max(np.abs(x)))
    if peak0 > 1e-4:
        nz = np.where(np.abs(x) > peak0 * 0.015)[0]
        if nz.size > 0:
            pad_s = int(sr * 0.035)
            i0 = max(0, int(nz[0]) - pad_s)
            i1 = min(x.size, int(nz[-1]) + pad_s)
            x = x[i0:i1]

    # 1. bandpass of this microphone
    y = _butterworth_bandpass_fft(
        x, sr=sr, f_lo=f_lo, f_hi=f_hi,
        presence_hz=pres_hz, presence_db=pres_db, tilt_db=tilt_db,
    )

    # 2. level and soft clip
    rms = float(np.sqrt(np.mean(y * y) + 1e-12))
    target_rms = 0.22
    if rms > 1e-5:
        gain = min(8.0, target_rms / rms)
        y = y * gain
    eff_drive = drive + 0.45 * dist_f
    y = (np.tanh(y * eff_drive) / math.tanh(eff_drive)).astype(np.float32)

    # clean up after clipping
    y = _butterworth_bandpass_fft(
        y, sr=sr, f_lo=max(240.0, f_lo - 10.0), f_hi=min(3250.0, f_hi + 160.0),
        presence_db=0.0, tilt_db=0.0,
    )

    # 3. small flutter for far buses (> 700 m)
    if dist_f > 0.15:
        t_s = np.arange(len(y), dtype=np.float32) / float(sr)
        flutter = 1.0 - (0.09 * dist_f) * (0.5 + 0.5 * np.sin(2.0 * np.pi * 2.4 * t_s + 0.7))
        y = (y * flutter).astype(np.float32)

    # 4. noise, only under the speech
    seed = int(len(y) * 31 + int(abs(float(y[0])) * 10000) + int(f_lo)) & 0xFFFFFFFF
    rng = np.random.default_rng(seed)
    hiss = rng.normal(0.0, hiss_rms, len(y)).astype(np.float32)
    hiss = _butterworth_bandpass_fft(hiss, sr=sr, f_lo=max(360.0, f_lo), f_hi=min(3150.0, f_hi + 100.0), presence_db=0.0)
    fade_n = min(int(sr * 0.018), len(y) // 4)
    if fade_n > 1:
        ramp = np.linspace(0.0, 1.0, fade_n, dtype=np.float32)
        y[:fade_n] *= ramp
        y[-fade_n:] *= ramp[::-1]
        hiss[:fade_n] *= ramp
        hiss[-fade_n:] *= ramp[::-1]
    y = (y * dist_gain) + hiss

    # peak at -3 dB
    peak = float(np.max(np.abs(y)))
    if peak > 0.74:
        y = y * (0.74 / peak)

    # 5. ptt open and close
    ptt_in = _synth_ptt_open(sr=sr, rng=rng) * (0.85 + 0.15 * (1.0 - dist_f))
    ptt_out = _synth_ptt_close(sr=sr, rng=rng) * (0.88 + 0.20 * dist_f)
    gap_pre = np.zeros(int(sr * 0.025), dtype=np.float32)
    gap_post = np.zeros(int(sr * 0.035), dtype=np.float32)
    full = np.concatenate([ptt_in, gap_pre, y, gap_post, ptt_out]).astype(np.float32)
    full = np.nan_to_num(full, nan=0.0, posinf=0.0, neginf=0.0)
    return np.clip(full, -0.92, 0.92)


def decode_mp3_to_pcm_f32(mp3_bytes: bytes, sr: int = SAMPLE_RATE) -> np.ndarray:
    """mp3 bytes to mono float32"""
    if miniaudio is None:
        raise RuntimeError("miniaudio paketi yüklü değil")
    decoded = miniaudio.decode(
        mp3_bytes,
        output_format=miniaudio.SampleFormat.FLOAT32,
        nchannels=1,
        sample_rate=sr,
    )
    return np.frombuffer(decoded.samples, dtype=np.float32).copy()


# ---- C) sound inventory (read only) ----
_HORN_RE = re.compile(
    r"(?:^|[_\-\s/\\])(hupe|horn|klaxon|fanfare|airhorn|pressluft|doppelhorn|zweiklang|signalhorn|troet)",
    re.I,
)
_HORN_EXCL_RE = re.compile(r"(taster|switch|_sw|knopf|relais|click|klick|schalter)", re.I)

_PASSENGER_RE = re.compile(
    r"(?:^|[_\-\s/\\])(passenger|fahrgast|crowd|chatter|murmur|stimmen|footstep|step[_\-\s]?\d|bhd_step|london\s*step|vanstep|cw.*step|carrus.*step|hust|cough|talk|mensch|people)",
    re.I,
)

_RADIO_RE = re.compile(
    r"(?:^|[_\-\s/\\])(funk|radio|squelch|ptt|leitstelle|ibis[_\-]?(?:piep|beep|ton|klang)|ansage|gong|chime|haltewunsch|stop[_\-]?req|klingel|ding|mikro)",
    re.I,
)
_RADIO_EXCL_RE = re.compile(r"(motor|engine|diesel|getriebe|gear|bremse|brake|door|tuer|achse|axle|turbo|ventil)", re.I)

_CITY_RE = re.compile(
    r"(?:^|[_\-\s/\\])(rain|regen|wetlane|wet_lane|wind|gewitter|thunder|donner|city|stadt|ambient|umgebung|siren|sirene|polizei|feuerwehr|ambulance|rettung|bird|vogel|rollen|traffic|verkehr)",
    re.I,
)


def _probe_audio_meta(path: Path) -> Tuple[Optional[float], Optional[int], Optional[int]]:
    """length, rate and channels from the header only"""
    ext = path.suffix.lower()
    if ext == ".wav":
        try:
            with path.open("rb") as f:
                hdr = f.read(12)
                if len(hdr) < 12 or hdr[:4] != b"RIFF" or hdr[8:12] != b"WAVE":
                    return None, None, None
                sr = ch = byte_rate = data_sz = None
                for _ in range(16):
                    chdr = f.read(8)
                    if len(chdr) < 8:
                        break
                    cid, csz = struct.unpack("<4sI", chdr)
                    if cid == b"fmt ":
                        fmt = f.read(min(csz, 16))
                        if len(fmt) >= 16:
                            _af, ch, sr, byte_rate, _ba, _bps = struct.unpack("<HHIIHH", fmt[:16])
                        if csz > 16:
                            f.seek(csz - 16, os.SEEK_CUR)
                    elif cid == b"data":
                        data_sz = csz
                        break
                    else:
                        f.seek(csz + (csz & 1), os.SEEK_CUR)
                if data_sz and byte_rate and byte_rate > 0:
                    return round(data_sz / float(byte_rate), 2), sr, ch
                return None, sr, ch
        except Exception:
            return None, None, None
    elif ext == ".ogg":
        try:
            sz = path.stat().st_size
            # ogg: rate from the first header
            sr = ch = None
            with path.open("rb") as f:
                head = f.read(128)
            idx = head.find(b"\x01vorbis")
            if idx != -1 and idx + 16 <= len(head):
                ch = head[idx + 11]
                sr = struct.unpack("<I", head[idx + 12 : idx + 16])[0]
            # rough guess, 16 KB/s
            dur = round(sz / 16000.0, 2) if sz > 0 else None
            return dur, sr, ch
        except Exception:
            return None, None, None
    return None, None, None


# guess the category from path, name and length
def _classify_omsi_audio(rel_path: str, fname: str, dur_s: Optional[float]) -> Optional[str]:
    low_rel = rel_path.lower().replace("/", "\\")
    low_name = fname.lower()

    if "\\passengers\\" in f"\\{low_rel}":
        return "passengers"

    if _HORN_RE.search(low_name) and not _HORN_EXCL_RE.search(low_name):
        if dur_s is None or dur_s >= 0.12:
            return "horns"

    if _CITY_RE.search(low_name):
        return "city"

    if _PASSENGER_RE.search(low_name):
        return "passengers"

    if _RADIO_RE.search(low_name) and not _RADIO_EXCL_RE.search(low_name):
        if dur_s is None or dur_s <= 18.0:
            return "radio_fx"

    return None


def scan_sound_inventory(base_dir: Path, cache_dir: Path) -> Dict[str, Any]:
    """creates sounds/{passengers,city,horns,radio_fx} and scans them plus the OMSI 2 sound folders (read only)
    writes cache/sound_index.json, nothing is written to OMSI 2"""
    t0 = time.perf_counter()
    sounds_dir = base_dir / "sounds"
    for cat in SOUND_CATEGORIES:
        (sounds_dir / cat).mkdir(parents=True, exist_ok=True)

    categories: Dict[str, List[Dict[str, Any]]] = {c: [] for c in SOUND_CATEGORIES}
    seen_paths = set()
    custom_count = 0
    omsi_scanned_roots: List[str] = []

    # add one file to the list
    def add_entry(cat: str, fpath: Path, source: str, origin_label: str):
        nonlocal custom_count
        key = str(fpath).lower()
        if key in seen_paths:
            return
        seen_paths.add(key)
        dur, sr, ch = _probe_audio_meta(fpath)
        try:
            size_b = fpath.stat().st_size
        except OSError:
            return
        if size_b < 256:
            return
        categories[cat].append({
            "path": str(fpath),
            "name": fpath.name,
            "ext": fpath.suffix.lower().lstrip("."),
            "source": source,       # "custom" | "omsi_sound" | "omsi_vehicle"
            "origin": origin_label,
            "size": size_b,
            "dur_s": dur,
            "sr": sr,
            "ch": ch,
        })
        if source == "custom":
            custom_count += 1

    # 1. own sounds/
    for cat in SOUND_CATEGORIES:
        cdir = sounds_dir / cat
        if not cdir.is_dir():
            continue
        for dp, _ds, fs in os.walk(cdir):
            for fn in sorted(fs):
                if fn.lower().endswith((".wav", ".ogg")):
                    add_entry(cat, Path(dp) / fn, "custom", f"sounds/{cat}")

    # 2. OMSI 2 folders
    for root in discover_omsi_roots():
        root_hit = False

        # Sounds/ and Sound/
        for sname in ("Sounds", "Sound"):
            sdir = root / sname
            if not sdir.is_dir():
                continue
            root_hit = True
            for dp, _ds, fs in os.walk(sdir):
                for fn in fs:
                    if not fn.lower().endswith((".wav", ".ogg")):
                        continue
                    fp = Path(dp) / fn
                    rel = os.path.relpath(fp, sdir)
                    dur, _sr, _ch = _probe_audio_meta(fp)
                    cat = _classify_omsi_audio(rel, fn, dur)
                    if cat:
                        add_entry(cat, fp, "omsi_sound", f"{sname}\\{os.path.dirname(rel)}".rstrip("\\"))

        # sound folders of the vehicles
        vdir = root / "Vehicles"
        if vdir.is_dir():
            root_hit = True
            try:
                veh_entries = list(os.scandir(vdir))
            except OSError:
                veh_entries = []
            for ve_idx, ve in enumerate(veh_entries):
                if not ve.is_dir():
                    continue
                if ve_idx % 10 == 0:
                    time.sleep(0.001)  # let the audio threads breathe
                try:
                    sub_entries = list(os.scandir(ve.path))
                except OSError:
                    continue
                for se in sub_entries:
                    if not se.is_dir():
                        continue
                    sl = se.name.lower()
                    if not (sl == "sound" or sl.startswith("sound_") or sl.startswith("sound-") or sl.startswith("sounds")):
                        continue
                    for dp, _ds, fs in os.walk(se.path):
                        for fn in fs:
                            if not fn.lower().endswith((".wav", ".ogg")):
                                continue
                            fp = Path(dp) / fn
                            rel = os.path.relpath(fp, se.path)
                            # check the name first, there are thousands of engine wavs
                            if not (_HORN_RE.search(fn) or _CITY_RE.search(fn) or _PASSENGER_RE.search(fn) or _RADIO_RE.search(fn)):
                                continue
                            dur, _sr, _ch = _probe_audio_meta(fp)
                            cat = _classify_omsi_audio(rel, fn, dur)
                            if cat:
                                add_entry(cat, fp, "omsi_vehicle", f"Vehicles\\{ve.name}\\{se.name}")

        if root_hit:
            omsi_scanned_roots.append(str(root))

    counts = {cat: len(categories[cat]) for cat in SOUND_CATEGORIES}
    counts["custom"] = custom_count
    counts["total"] = sum(len(categories[cat]) for cat in SOUND_CATEGORIES)

    index_payload = {
        "schema_version": 1,
        "scanned_ts": round(time.time(), 2),
        "scan_ms": round((time.perf_counter() - t0) * 1000.0, 1),
        "roots": omsi_scanned_roots,
        "custom_dir": str(sounds_dir),
        "counts": counts,
        "categories": categories,
    }

    try:
        cache_dir.mkdir(parents=True, exist_ok=True)
        target = cache_dir / "sound_index.json"
        tmp = cache_dir / "sound_index.json.tmp"
        tmp.write_text(json.dumps(index_payload, ensure_ascii=False, indent=2), encoding="utf-8")
        os.replace(tmp, target)
    except Exception:
        pass

    return index_payload


# ---- D) audio engine and queue ----
def control_name(lang: str) -> str:
    """what the dispatcher calls himself"""
    if lang in radio_lang.LANGS:
        return radio_lang.control(lang)
    return {"de": "Leitstelle", "en": "Control"}.get(lang, "Merkez")


class AegisAudioEngine:
    """background mixer + speech pipeline"""

    def __init__(self, base_dir: Path, on_active_change=None):
        self.base_dir = Path(base_dir)
        self.cache_dir = self.base_dir / "cache"
        self.tts_cache_dir = self.cache_dir / "tts"
        self.prefs_path = self.base_dir / "audio_prefs.json"
        self.on_active_change = on_active_change

        self.tts_cache_dir.mkdir(parents=True, exist_ok=True)

        self._lock = threading.RLock()
        self._stop_ev = threading.Event()
        self._q_cond = threading.Condition(self._lock)

        # saved settings
        self.prefs = dict(DEFAULT_PREFS)
        self._load_prefs()

        # live state
        self.game_muted = False       # End key in the game (ego.radio_muted)
        self.tts_status = "ready" if (edge_tts is not None and miniaudio is not None) else "unavailable"
        self._bad_voices: Dict[str, float] = {}  # voice -> when it hung
        self._probed_voice = None
        self.last_tts_source = None   # "cache" | "edge_tts" | "fallback"
        self.last_error = None
        self.last_spoken_text = ""
        self.last_spoken_ts = 0.0
        self.spoken_count = 0
        self.cache_hits = 0
        self.fallback_count = 0
        self._test_idx = 0
        self._shared_test_idx = 0

        # last 15 radio messages for the web page
        self.radio_feed: deque = deque(maxlen=15)
        self._feed_id = 0

        # heap: (-prio, seq, created_ts, item)
        self._heap: List[Tuple[int, int, float, Dict[str, Any]]] = []
        self._seq = 0
        self._cancel_gen = 0
        self._preempt_shared_ev = threading.Event()
        self._playing_is_shared = False

        # mixer buffers, protected by _mix_lock
        self._mix_lock = threading.Lock()
        self._radio_buf: Optional[np.ndarray] = None  # mono float32
        self._radio_pos: int = 0
        self._radio_done_ev = threading.Event()
        self._radio_done_ev.set()
        # room for more sounds later
        self._oneshots: List[Dict[str, Any]] = []
        self._beds: Dict[str, Dict[str, Any]] = {}

        # output stream
        self._stream = None
        self.device_name = None
        self.output_ok = False

        # found sounds per category
        self.sound_counts = {c: 0 for c in SOUND_CATEGORIES}
        self.sound_counts["custom"] = 0
        self.sound_counts["total"] = 0
        self.sound_scanning = False

        self._worker_thread: Optional[threading.Thread] = None
        self._last_tts_active_flag: Optional[bool] = None

    # ---- settings ----
    def _ensure_valid_lang_voice(self):
        lang = self.prefs.get("language")
        if lang not in VOICE_CATALOG:
            lang = DEFAULT_LANGUAGE
            self.prefs["language"] = lang
        valid_ids = {v["id"] for v in VOICE_CATALOG[lang]["voices"]}
        if self.prefs.get("voice") not in valid_ids:
            self.prefs["voice"] = VOICE_CATALOG[lang]["default_voice"]
        if self.prefs.get("shared_freq") not in SHARED_FREQ_MODES:
            self.prefs["shared_freq"] = "normal"
        if self.prefs.get("dispatch_tone") not in DISPATCH_TONES:
            self.prefs["dispatch_tone"] = "witty"

    # load settings
    def _load_prefs(self):
        if not self.prefs_path.is_file():
            self._ensure_valid_lang_voice()
            self._save_prefs()
            return
        changed = False
        try:
            data = json.loads(self.prefs_path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                if isinstance(data.get("enabled"), bool):
                    self.prefs["enabled"] = data["enabled"]
                if isinstance(data.get("muted"), bool):
                    self.prefs["muted"] = data["muted"]
                if isinstance(data.get("volume"), (int, float)):
                    self.prefs["volume"] = round(max(0.0, min(1.0, float(data["volume"]))), 2)
                if data.get("menu_language") in VOICE_CATALOG:
                    self.prefs["menu_language"] = data["menu_language"]
                if data.get("language") in VOICE_CATALOG:
                    self.prefs["language"] = data["language"]
                elif data.get("voice") in VOICE_TO_LANG:
                    self.prefs["language"] = VOICE_TO_LANG[data["voice"]]
                    changed = True
                if data.get("voice") in SUPPORTED_VOICES:
                    self.prefs["voice"] = data["voice"]
                if data.get("shared_freq") in SHARED_FREQ_MODES:
                    self.prefs["shared_freq"] = data["shared_freq"]
                else:
                    changed = True
                if data.get("dispatch_tone") in DISPATCH_TONES:
                    self.prefs["dispatch_tone"] = data["dispatch_tone"]
                else:
                    changed = True
                if "language" not in data:
                    changed = True
        except Exception:
            changed = True
        before = (
            self.prefs.get("language"),
            self.prefs.get("voice"),
            self.prefs.get("shared_freq"),
            self.prefs.get("dispatch_tone"),
        )
        self._ensure_valid_lang_voice()
        after = (
            self.prefs.get("language"),
            self.prefs.get("voice"),
            self.prefs.get("shared_freq"),
            self.prefs.get("dispatch_tone"),
        )
        if changed or before != after:
            self._save_prefs()

    # save settings
    def _save_prefs(self):
        try:
            tmp = self.prefs_path.with_suffix(".json.tmp")
            tmp.write_text(json.dumps(self.prefs, ensure_ascii=False, indent=2), encoding="utf-8")
            os.replace(tmp, self.prefs_path)
        except Exception:
            pass

    def is_tts_active(self) -> bool:
        """true if speech is on, not muted and the output works"""
        with self._lock:
            return bool(
                self.output_ok
                and self.prefs.get("enabled", True)
                and (not self.prefs.get("muted", False))
                and (not self.game_muted)
            )

    # tell the others when that changes
    def _notify_active_if_changed(self):
        cur = self.is_tts_active()
        if cur != self._last_tts_active_flag:
            self._last_tts_active_flag = cur
            if callable(self.on_active_change):
                try:
                    self.on_active_change(cur)
                except Exception:
                    pass

    # ---- output stream and mixer ----
    def _audio_callback(self, outdata, frames, _time_info, _status):
        outdata.fill(0.0)
        vol = float(self.prefs.get("volume", 0.85))
        if (not self.prefs.get("enabled", True)) or self.prefs.get("muted", False) or self.game_muted or vol <= 0.001:
            with self._mix_lock:
                if self._radio_buf is not None:
                    self._radio_buf = None
                    self._radio_pos = 0
                    self._radio_done_ev.set()
            return

        with self._mix_lock:
            # 1. radio, centered
            buf = self._radio_buf
            if buf is not None:
                rem = len(buf) - self._radio_pos
                if rem <= 0:
                    self._radio_buf = None
                    self._radio_pos = 0
                    self._radio_done_ev.set()
                else:
                    take = min(frames, rem)
                    seg = buf[self._radio_pos : self._radio_pos + take] * vol
                    outdata[:take, 0] += seg
                    outdata[:take, 1] += seg
                    self._radio_pos += take
                    if self._radio_pos >= len(buf):
                        self._radio_buf = None
                        self._radio_pos = 0
                        self._radio_done_ev.set()

            # 2. extra one shot sounds
            if self._oneshots:
                alive = []
                for item in self._oneshots:
                    obuf = item["buf"]
                    pos = item["pos"]
                    rem = len(obuf) - pos
                    if rem > 0:
                        take = min(frames, rem)
                        g = item.get("gain", 1.0) * vol
                        if obuf.ndim == 2:
                            outdata[:take, :2] += obuf[pos : pos + take, :2] * g
                        else:
                            seg = obuf[pos : pos + take] * g
                            outdata[:take, 0] += seg * item.get("pan_l", 1.0)
                            outdata[:take, 1] += seg * item.get("pan_r", 1.0)
                        item["pos"] = pos + take
                        if item["pos"] < len(obuf):
                            alive.append(item)
                self._oneshots = alive

        np.clip(outdata, -0.98, 0.98, out=outdata)

    # open the sound device
    def _open_stream(self) -> bool:
        if sd is None:
            self.output_ok = False
            self.last_error = "sounddevice paketi bulunamadı"
            return False
        try:
            dev = sd.query_devices(kind="output")
            self.device_name = dev.get("name") if isinstance(dev, dict) else str(dev)
            self._stream = sd.OutputStream(
                samplerate=SAMPLE_RATE,
                channels=2,
                dtype="float32",
                blocksize=BLOCK_SIZE,
                callback=self._audio_callback,
            )
            self._stream.start()
            self.output_ok = True
            self.last_error = None
            return True
        except Exception as exc:
            self.output_ok = False
            self.last_error = f"Ses çıkışı açılamadı: {exc}"
            self._stream = None
            return False

    def start(self):
        """start output, worker and sound scan"""
        self._stop_ev.clear()
        self._open_stream()
        self._worker_thread = threading.Thread(target=self._worker_loop, name="AegisAudioWorker", daemon=True)
        self._worker_thread.start()
        self.start_sound_scan_async()
        self._probe_voice()
        self._notify_active_if_changed()

    # stop everything
    def stop(self):
        self._stop_ev.set()
        self.stop_current_speech(clear_queue=True)
        with self._q_cond:
            self._q_cond.notify_all()
        if self._stream is not None:
            try:
                self._stream.stop()
                self._stream.close()
            except Exception:
                pass
            self._stream = None
        self.output_ok = False

    def _try_load_cached_sound_index(self) -> bool:
        """use the saved index if it is newer than a day and own sounds did not change"""
        sounds_dir = self.base_dir / "sounds"
        for cat in SOUND_CATEGORIES:
            (sounds_dir / cat).mkdir(parents=True, exist_ok=True)
        idx_path = self.cache_dir / "sound_index.json"
        if not idx_path.is_file():
            return False
        try:
            data = json.loads(idx_path.read_text(encoding="utf-8"))
            if not isinstance(data, dict) or data.get("schema_version") != 1:
                return False
            scanned_ts = float(data.get("scanned_ts") or 0.0)
            if (time.time() - scanned_ts) > SOUND_INDEX_MAX_AGE_S:
                return False
            # count own files
            custom_now = 0
            for cat in SOUND_CATEGORIES:
                cdir = sounds_dir / cat
                for _dp, _ds, fs in os.walk(cdir):
                    for fn in fs:
                        if fn.lower().endswith((".wav", ".ogg")):
                            custom_now += 1
            counts = data.get("counts") or {}
            if custom_now != int(counts.get("custom") or 0):
                return False  # files added or removed, scan again
            with self._lock:
                self.sound_counts = dict(counts)
            return True
        except Exception:
            return False

    # scan in the background
    def start_sound_scan_async(self, force: bool = False):
        if (not force) and self._try_load_cached_sound_index():
            return
        with self._lock:
            if self.sound_scanning:
                return
            self.sound_scanning = True

        def _scan():
            try:
                res = scan_sound_inventory(self.base_dir, self.cache_dir)
                with self._lock:
                    self.sound_counts = dict(res.get("counts") or self.sound_counts)
            except Exception:
                pass
            finally:
                with self._lock:
                    self.sound_scanning = False

        threading.Thread(target=_scan, name="OmsiSoundScanner", daemon=True).start()

    # ---- control ----
    def set_game_muted(self, muted: bool):
        muted = bool(muted)
        changed = False
        with self._lock:
            if self.game_muted != muted:
                self.game_muted = muted
                changed = True
        if changed:
            if muted:
                self.stop_current_speech(clear_queue=True)
            self._notify_active_if_changed()

    # change settings from the web page
    def update_prefs(self, patch: Dict[str, Any]) -> Dict[str, Any]:
        stop_now = False
        with self._lock:
            if isinstance(patch.get("enabled"), bool):
                self.prefs["enabled"] = patch["enabled"]
                if not self.prefs["enabled"]:
                    stop_now = True
            if isinstance(patch.get("muted"), bool):
                self.prefs["muted"] = patch["muted"]
                if self.prefs["muted"]:
                    stop_now = True
            if isinstance(patch.get("volume"), (int, float)):
                self.prefs["volume"] = round(max(0.0, min(1.0, float(patch["volume"]))), 2)

            lang_in = patch.get("language")
            voice_in = patch.get("voice")
            if isinstance(lang_in, str):
                lang_low = lang_in.strip().lower()
                if lang_low in VOICE_CATALOG:
                    self.prefs["language"] = lang_low
                    # no voice given for the new language: use its default
                    valid_ids = {v["id"] for v in VOICE_CATALOG[lang_low]["voices"]}
                    if voice_in in valid_ids:
                        self.prefs["voice"] = voice_in
                    elif self.prefs.get("voice") not in valid_ids:
                        self.prefs["voice"] = VOICE_CATALOG[lang_low]["default_voice"]
            elif voice_in in SUPPORTED_VOICES:
                self.prefs["voice"] = voice_in
                # language follows the voice
                self.prefs["language"] = VOICE_TO_LANG.get(voice_in, self.prefs.get("language", DEFAULT_LANGUAGE))

            sf_in = patch.get("shared_freq")
            if isinstance(sf_in, str) and sf_in.strip().lower() in SHARED_FREQ_MODES:
                self.prefs["shared_freq"] = sf_in.strip().lower()
                if self.prefs["shared_freq"] == "off":
                    # drop shared radio talk
                    self._heap = [it for it in self._heap if not it[3].get("is_shared")]
                    heapq.heapify(self._heap)
                    if self._playing_is_shared:
                        self._preempt_shared_ev.set()
                        with self._mix_lock:
                            self._radio_buf = None
                            self._radio_pos = 0
                            self._radio_done_ev.set()

            tone_in = patch.get("dispatch_tone")
            if isinstance(tone_in, str) and tone_in.strip().lower() in DISPATCH_TONES:
                self.prefs["dispatch_tone"] = tone_in.strip().lower()

            self._ensure_valid_lang_voice()
            self._save_prefs()
        self._probe_voice()
        if stop_now:
            self.stop_current_speech(clear_queue=True)
        self._notify_active_if_changed()
        return self.get_state()

    # the voice follows the menu when the language there changes, after that the web page can pick another one
    def follow_language(self, lang: str):
        with self._lock:
            if lang not in VOICE_CATALOG or self.prefs.get("menu_language") == lang:
                return
            self.prefs["menu_language"] = lang
        self.update_prefs({"language": lang})

    # cut the current speech
    def stop_current_speech(self, clear_queue: bool = False):
        with self._lock:
            self._cancel_gen += 1
        self._preempt_shared_ev.set()
        with self._mix_lock:
            self._radio_buf = None
            self._radio_pos = 0
            self._radio_done_ev.set()
        if clear_queue:
            with self._lock:
                self._heap.clear()

    def _preempt_if_shared_playing(self):
        """player alert comes in: stop the talk of other buses"""
        with self._lock:
            if self._playing_is_shared:
                self._preempt_shared_ev.set()
                with self._mix_lock:
                    self._radio_buf = None
                    self._radio_pos = 0
                    self._radio_done_ev.set()

    # remember a message for the web page
    def _record_radio_feed(
        self,
        channel: str,
        speaker: str,
        text: str,
        distance_m: Optional[float] = None,
        profile_id: Optional[str] = None,
        level: str = "INFO",
        clock: Optional[str] = None,
    ):
        with self._lock:
            self._feed_id += 1
            entry = {
                "id": self._feed_id,
                "ts": round(time.time(), 2),
                "clock": clock or time.strftime("%H:%M:%S"),
                "channel": channel,       # "dispatch" | "shared"
                "speaker": speaker,
                "text": text,
                "distance_m": int(round(distance_m)) if distance_m is not None else None,
                "profile_id": profile_id,
                "level": level,
            }
            self.radio_feed.appendleft(entry)

    def get_radio_feed(self) -> List[Dict[str, Any]]:
        with self._lock:
            return list(self.radio_feed)

    def is_busy_or_queued(self) -> bool:
        with self._lock:
            return (not self._radio_done_ev.is_set()) or len(self._heap) > 0

    def enqueue_radio_alert(
        self,
        alert: Dict[str, Any],
        force_test: bool = False,
        speech_meta: Optional[Dict[str, Any]] = None,
        clock: Optional[str] = None,
    ) -> bool:
        """put an alert into the queue"""
        if not self.output_ok:
            return False
        should_preempt = False
        with self._lock:
            if not force_test:
                if (not self.prefs.get("enabled", True)) or self.prefs.get("muted", False) or self.game_muted:
                    return False
            else:
                if not self.prefs.get("enabled", True):
                    return False

            level = str(alert.get("level") or "INFO").upper()
            category = str(alert.get("category") or "info")
            title = str(alert.get("title") or "")
            message = str(alert.get("message") or "")
            lang = self.prefs.get("language", DEFAULT_LANGUAGE)
            voice = self.prefs.get("voice", VOICE_CATALOG[lang]["default_voice"])
            tone = self.prefs.get("dispatch_tone", "witty")
            meta = speech_meta if isinstance(speech_meta, dict) else alert.get("speech_meta")
            speech = alert.get("speech") or build_speech_from_meta(
                meta,
                language=lang,
                fallback_category=category,
                fallback_title=title,
                fallback_message=message,
                level=level,
                tone=tone,
            )
            if not speech:
                return False

            prio = LEVEL_PRIO.get(level, 1)
            if force_test:
                prio = 4  # tests jump to the front
            if prio >= 2:
                should_preempt = True

            disp_label = control_name(lang)
            self._seq += 1
            now = time.time()
            heapq.heappush(
                self._heap,
                (
                    -prio,
                    self._seq,
                    now,
                    {
                        "level": level,
                        "category": category,
                        "title": title,
                        "message": message,
                        "speech": speech,
                        "language": lang,
                        "voice": voice,
                        "is_test": force_test,
                        "is_shared": False,
                        "clock": clock,
                        "turns": [
                            {
                                "speaker": disp_label,
                                "text": speech,
                                "voice": voice,
                                "rate": "+5%",
                                "pitch": "+0Hz",
                                "profile_id": "dispatcher_ref",
                                "mic_profile": DISPATCHER_MIC_PROFILE,
                                "distance_m": None,
                                "pause_after_s": 0.0,
                                "channel": "dispatch",
                            }
                        ],
                    },
                ),
            )
            self._q_cond.notify()

        if should_preempt:
            self._preempt_if_shared_playing()
        return True

    def enqueue_shared_dialogue(
        self,
        turns: List[Dict[str, Any]],
        clock: Optional[str] = None,
        force_test: bool = False,
        category: str = "shared",
    ) -> bool:
        """queue 1-2 turns of radio talk between other buses, never written to alerts.json
        turn: {speaker, text, bus_id, is_dispatcher, distance_m, pause_after_s}
        player alerts cancel the rest"""
        if not turns or not self.output_ok:
            return False
        with self._lock:
            if not force_test:
                if (
                    (not self.prefs.get("enabled", True))
                    or self.prefs.get("muted", False)
                    or self.game_muted
                    or self.prefs.get("shared_freq", "normal") == "off"
                ):
                    return False
                # only one talk in the queue
                if any(it[3].get("is_shared") for it in self._heap):
                    return False
            else:
                if not self.prefs.get("enabled", True):
                    return False

            lang = self.prefs.get("language", DEFAULT_LANGUAGE)
            disp_voice = self.prefs.get("voice", VOICE_CATALOG[lang]["default_voice"])
            resolved_turns = []
            for idx, t in enumerate(turns):
                txt = str(t.get("text") or "").strip()
                if not txt:
                    continue
                is_disp = bool(t.get("is_dispatcher"))
                dist_m = t.get("distance_m")
                if is_disp:
                    voice = disp_voice
                    rate = "+5%"
                    pitch = "+0Hz"
                    profile_id = "dispatcher_ref"
                    mic = DISPATCHER_MIC_PROFILE
                    eff_dist = None  # dispatcher is always clear
                else:
                    bid = t.get("bus_id") if t.get("bus_id") is not None else f"drv_{idx}"
                    prof = get_driver_profile(bid, language=lang)
                    voice = prof["voice"]
                    rate = prof["rate"]
                    pitch = prof["pitch"]
                    profile_id = prof["id"]
                    mic = prof["mic"]
                    eff_dist = float(dist_m) if dist_m is not None else None
                pause_s = float(t.get("pause_after_s", 0.82 if idx < len(turns) - 1 else 0.0))
                resolved_turns.append({
                    "speaker": str(t.get("speaker") or (control_name(lang) if is_disp else "AI bus")),
                    "text": txt,
                    "voice": voice,
                    "rate": rate,
                    "pitch": pitch,
                    "profile_id": profile_id,
                    "mic_profile": mic,
                    "distance_m": eff_dist,
                    "pause_after_s": max(0.0, min(1.5, pause_s)),
                    "channel": "shared",
                })
            if not resolved_turns:
                return False

            prio = 4 if force_test else LEVEL_PRIO["SHARED"]
            self._seq += 1
            now = time.time()
            heapq.heappush(
                self._heap,
                (
                    -prio,
                    self._seq,
                    now,
                    {
                        "level": "SHARED",
                        "category": category,
                        "title": tr("SHARED CHANNEL"),
                        "message": resolved_turns[0]["text"],
                        "speech": resolved_turns[0]["text"],
                        "language": lang,
                        "voice": resolved_turns[0]["voice"],
                        "is_test": force_test,
                        "is_shared": not force_test,
                        "clock": clock,
                        "turns": resolved_turns,
                    },
                ),
            )
            self._q_cond.notify()
            return True

    def trigger_shared_test_dialogue(self) -> Dict[str, Any]:
        """sample talk for the test button"""
        with self._lock:
            if not self.prefs.get("enabled", True):
                return {"ok": False, "error": tr("Speech is switched off")}
            if self.prefs.get("muted", False):
                return {"ok": False, "error": tr("The radio is muted")}
            if self.game_muted:
                return {"ok": False, "error": tr("Muted in the game with the mute key")}
            if not self.output_ok:
                self._open_stream()
            if not self.output_ok:
                return {"ok": False, "error": self.last_error or tr("The sound output is not ready")}
            lang = self.prefs.get("language", DEFAULT_LANGUAGE)
            idx = self._shared_test_idx
            self._shared_test_idx += 1

        if lang in radio_lang.LANGS:
            q1, a1 = radio_lang.talk(lang, "stuck", "412", "13", "Hauptbahnhof")
            q2, a2 = radio_lang.talk(lang, "quiet", "208", "5")
            samples = [[
                {"speaker": radio_lang.bus_label(lang, num), "bus_id": f"test_{num}", "distance_m": dist, "pause_after_s": 0.85, "text": q},
                {"speaker": control_name(lang), "is_dispatcher": True, "pause_after_s": 0.0, "text": a},
            ] for num, dist, q, a in (("412", 1650, q1, a1), ("208", 920, q2, a2))]
        elif lang == "de":
            samples = [
                [
                    {"speaker": "Wagen 412 (L13)", "bus_id": "test_412", "distance_m": 1650, "pause_after_s": 0.85,
                     "text": "Leitstelle von Wagen vierhundertzwölf, Linie dreizehn. Vor dem Bahnhof staut es sich, stehe seit einer Minute."},
                    {"speaker": "Leitstelle", "is_dispatcher": True, "pause_after_s": 0.0,
                     "text": "Verstanden vierhundertzwölf, ist notiert. Sobald es rollt, normal weiterfahren."},
                ],
                [
                    {"speaker": "Wagen 208 (L5)", "bus_id": "test_208", "distance_m": 25, "pause_after_s": 0.80,
                     "text": "Moin Kollege, Wagen zweihundertacht hier. Vorne am Platz ist alles frei, gute Fahrt."},
                    {"speaker": "Wagen 319 (L5)", "bus_id": "test_319", "distance_m": 920, "pause_after_s": 0.0,
                     "text": "Danke dir zweihundertacht, ruhigen Dienst noch."},
                ],
            ]
        elif lang == "en":
            samples = [
                [
                    {"speaker": "Bus 412 (R13)", "bus_id": "test_412", "distance_m": 1650, "pause_after_s": 0.85,
                     "text": "Control, bus four-twelve on route thirteen. Traffic locked solid before the station, barely moving here."},
                    {"speaker": "Control", "is_dispatcher": True, "pause_after_s": 0.0,
                     "text": "Copy four-twelve, logged on the board. Keep rolling when it clears."},
                ],
                [
                    {"speaker": "Bus 208 (R5)", "bus_id": "test_208", "distance_m": 25, "pause_after_s": 0.80,
                     "text": "Afternoon mate, bus two-oh-eight passing you. Road ahead looks clear, have a smooth run."},
                    {"speaker": "Bus 319 (R5)", "bus_id": "test_319", "distance_m": 920, "pause_after_s": 0.0,
                     "text": "Cheers two-oh-eight, stay safe out there."},
                ],
            ]
        else:
            samples = [
                [
                    {"speaker": "Araç 412 (Hat 13)", "bus_id": "test_412", "distance_m": 1650, "pause_after_s": 0.85,
                     "text": "Merkez, dört yüz on iki konuşuyor, on üç numaralı hat. İstasyon girişi tıkalı, bir dakikadır kıpırdamıyoruz."},
                    {"speaker": "Merkez", "is_dispatcher": True, "pause_after_s": 0.0,
                     "text": "Anlaşıldı dört yüz on iki, kayıt altına alındı. Açılınca normal devam et."},
                ],
                [
                    {"speaker": "Araç 208 (Hat 5)", "bus_id": "test_208", "distance_m": 25, "pause_after_s": 0.80,
                     "text": "Kolay gelsin kaptan, iki yüz sekiz geçti yanından, ilerideki kavşak açık, iyi nöbetler."},
                    {"speaker": "Araç 319 (Hat 5)", "bus_id": "test_319", "distance_m": 920, "pause_after_s": 0.0,
                     "text": "Eyvallah iki yüz sekiz, sana da kazasız sürüşler."},
                ],
            ]

        chosen = samples[idx % len(samples)]
        self.stop_current_speech(clear_queue=False)
        ok = self.enqueue_shared_dialogue(chosen, force_test=True, category="shared_test")
        preview = " → ".join(f"{t['speaker']}: {t['text']}" for t in chosen)
        return {"ok": ok, "language": lang, "turns": len(chosen), "speech": preview}

    def trigger_test_announcement(self, custom_text: Optional[str] = None) -> Dict[str, Any]:
        """test announcement in the current language and voice"""
        with self._lock:
            if not self.prefs.get("enabled", True):
                return {"ok": False, "error": tr("Speech is switched off")}
            if self.prefs.get("muted", False):
                return {"ok": False, "error": tr("The radio is muted")}
            if self.game_muted:
                return {"ok": False, "error": tr("Muted in the game with the mute key")}
            if not self.output_ok:
                self._open_stream()
            if not self.output_ok:
                return {"ok": False, "error": self.last_error or tr("The sound output is not ready")}

            lang = self.prefs.get("language", DEFAULT_LANGUAGE)
            voice = self.prefs.get("voice", VOICE_CATALOG[lang]["default_voice"])
            tone = self.prefs.get("dispatch_tone", "witty")

            if custom_text and custom_text.strip():
                speech = _generic_turkish_cleanup(custom_text.strip()) if lang == "tr" else custom_text.strip()
                alert = {"level": "INFO", "category": "test", "title": tr("RADIO TEST"), "message": custom_text.strip(), "speech": speech}
                smeta = None
            else:
                lvl, smeta = TEST_META_SAMPLES[self._test_idx % len(TEST_META_SAMPLES)]
                self._test_idx += 1
                speech = build_speech_from_meta(smeta, language=lang, level=lvl, tone=tone)
                alert = {
                    "level": lvl,
                    "category": smeta["category"],
                    "title": tr("RADIO TEST"),
                    "message": speech,
                    "speech": speech,
                }

        # cut the last test so it starts at once
        self.stop_current_speech(clear_queue=False)
        ok = self.enqueue_radio_alert(alert, force_test=True, speech_meta=smeta)
        return {"ok": ok, "speech": alert["speech"], "language": lang, "voice": voice}

    # state for the web page and the cockpit
    def get_state(self) -> Dict[str, Any]:
        with self._lock:
            q_len = len(self._heap)
            playing = not self._radio_done_ev.is_set()
            tts_files = 0
            tts_bytes = 0
            try:
                for p in self.tts_cache_dir.glob("*.mp3"):
                    tts_files += 1
                    tts_bytes += p.stat().st_size
            except OSError:
                pass
            lang = self.prefs.get("language", DEFAULT_LANGUAGE)
            lang_voices = {v["id"]: v["label"] for v in VOICE_CATALOG[lang]["voices"]}
            return {
                "enabled": self.prefs["enabled"],
                "muted": self.prefs["muted"],
                "game_muted": self.game_muted,
                "volume": self.prefs["volume"],
                "language": lang,
                "voice": self.prefs["voice"],
                "shared_freq": self.prefs.get("shared_freq", "normal"),
                "dispatch_tone": self.prefs.get("dispatch_tone", "witty"),
                "voices": lang_voices,
                "voice_catalog": VOICE_CATALOG,
                "tts_active": self.is_tts_active(),
                "output_ok": self.output_ok,
                "device": self.device_name,
                "tts_status": self.tts_status,          # "ready" | "cached" | "offline" | "unavailable"
                "last_source": self.last_tts_source,    # "cache" | "edge_tts" | "fallback"
                "last_error": self.last_error,
                "playing": playing,
                "queue_len": q_len,
                "spoken_count": self.spoken_count,
                "cache_hits": self.cache_hits,
                "fallback_count": self.fallback_count,
                "last_spoken": self.last_spoken_text,
                "last_spoken_ts": self.last_spoken_ts,
                "radio_feed": list(self.radio_feed),
                "tts_cache_files": tts_files,
                "tts_cache_mb": round(tts_bytes / (1024.0 * 1024.0), 2),
                "sound_counts": dict(self.sound_counts),
                "sound_scanning": self.sound_scanning,
            }

    # ---- speech, cache, playback ----
    def _cache_path_for(
        self,
        language: str,
        voice: str,
        text: str,
        rate: str = "+5%",
        pitch: str = "+0Hz",
        profile_id: str = "dispatcher_ref",
    ) -> Path:
        key = f"{language}|{profile_id}|{voice}|{rate}|{pitch}|{text}"
        h = hashlib.sha256(key.encode("utf-8")).hexdigest()[:24]
        return self.tts_cache_dir / f"{h}.mp3"

    # delete the oldest files over 100 MB
    def _prune_tts_cache(self):
        try:
            files = []
            total = 0
            for p in self.tts_cache_dir.glob("*.mp3"):
                st = p.stat()
                total += st.st_size
                files.append((st.st_atime, st.st_size, p))
            if total <= MAX_TTS_CACHE_BYTES:
                return
            files.sort(key=lambda x: x[0])  # oldest first
            for _at, sz, p in files:
                if total <= int(MAX_TTS_CACHE_BYTES * 0.85):
                    break
                try:
                    p.unlink()
                    total -= sz
                except OSError:
                    pass
        except Exception:
            pass

    # ask edge-tts for the mp3
    async def _edge_tts_once(self, text: str, voice: str, rate: str, pitch: str) -> bytes:
        comm = edge_tts.Communicate(text, voice=voice, rate=rate, pitch=pitch)
        chunks = []
        async for chunk in comm.stream():
            if chunk["type"] == "audio":
                chunks.append(chunk["data"])
        return b"".join(chunks)

    def _backup_voice(self, voice: str) -> str:
        return TTS_BACKUP_VOICES[0 if "♀" in SUPPORTED_VOICES.get(voice, "") else 1]

    def _voice_is_bad(self, voice: str) -> bool:
        return time.monotonic() - self._bad_voices.get(voice, -1e9) < TTS_BAD_VOICE_S

    # several requests in parallel, the first good answer wins: (mp3, voice)
    async def _edge_tts_synth_async(self, text: str, voice: str, rate: str = "+5%", pitch: str = "+0Hz") -> Tuple[bytes, str]:
        backup = self._backup_voice(voice)
        was_bad = self._voice_is_bad(voice)
        # (voice, start after s)
        plan = [(backup, 0.0), (voice, 1.5), (backup, 3.0)] if was_bad else [(voice, 0.0), (voice, 1.9), (backup, 3.0), (backup, 5.0)]
        t0 = time.monotonic()
        running, error, won = {}, None, None
        try:
            while plan or running:
                now = time.monotonic() - t0
                if plan and (not running or now >= plan[0][1]):
                    v = plan.pop(0)[0]
                    running[asyncio.ensure_future(self._edge_tts_once(text, v, rate, pitch))] = v
                    continue
                left = max(0.0, plan[0][1] - now) if plan else None
                done, _ = await asyncio.wait(running, timeout=left, return_when=asyncio.FIRST_COMPLETED)
                for t in done:
                    v = running.pop(t)
                    error = t.exception() or error
                    if t.exception() is None and len(t.result()) > 128:
                        won = v
                        return t.result(), v
            raise error or RuntimeError("no audio")
        finally:
            for t in running:
                t.cancel()
            if won == voice:
                self._bad_voices.pop(voice, None)
            else:
                self._bad_voices[voice] = time.monotonic()

    # try a new voice before the first message needs it
    def _probe_voice(self):
        voice = self.prefs.get("voice")
        if edge_tts is None or not self.prefs.get("enabled") or voice == self._probed_voice:
            return
        self._probed_voice = voice

        def run():
            try:
                ok = len(asyncio.run(asyncio.wait_for(self._edge_tts_once("1, 2, 3.", voice, "+5%", "+0Hz"), 5.0))) > 128
            except Exception:
                ok = False
            if ok:
                self._bad_voices.pop(voice, None)
            else:
                self._bad_voices[voice] = time.monotonic()

        threading.Thread(target=run, name="AegisVoiceProbe", daemon=True).start()

    def _synthesize_or_load_pcm(
        self,
        text: str,
        voice: str,
        level: str,
        timeout_s: float = TTS_TIMEOUT_S,
        language: Optional[str] = None,
        rate: str = "+5%",
        pitch: str = "+0Hz",
        profile_id: str = "dispatcher_ref",
        mic_profile: Optional[Dict[str, Any]] = None,
        distance_m: Optional[float] = None,
    ) -> Tuple[np.ndarray, str]:
        """returns (pcm, source), source is 'cache' | 'edge_tts' | 'fallback'"""
        lang = language or VOICE_TO_LANG.get(voice, self.prefs.get("language", DEFAULT_LANGUAGE))
        cpath = self._cache_path_for(lang, voice, text, rate=rate, pitch=pitch, profile_id=profile_id)

        if not cpath.is_file() and self._voice_is_bad(voice):
            bpath = self._cache_path_for(lang, self._backup_voice(voice), text, rate=rate, pitch=pitch, profile_id=profile_id)
            if bpath.is_file():
                cpath = bpath

        # 1. from the cache, works offline
        if cpath.is_file() and miniaudio is not None:
            try:
                mp3 = cpath.read_bytes()
                if len(mp3) > 128:
                    try:
                        os.utime(cpath, None)
                    except OSError:
                        pass
                    pcm = decode_mp3_to_pcm_f32(mp3, sr=SAMPLE_RATE)
                    return apply_radio_dsp(pcm, sr=SAMPLE_RATE, mic_profile=mic_profile, distance_m=distance_m), "cache"
            except Exception:
                pass

        # 2. edge-tts with a timeout
        if edge_tts is not None and miniaudio is not None:
            try:
                mp3, used = asyncio.run(
                    asyncio.wait_for(self._edge_tts_synth_async(text, voice, rate=rate, pitch=pitch), timeout=timeout_s)
                )
                if mp3 and len(mp3) > 128:
                    cpath = self._cache_path_for(lang, used, text, rate=rate, pitch=pitch, profile_id=profile_id)
                    try:
                        tmp = cpath.with_suffix(".mp3.tmp")
                        tmp.write_bytes(mp3)
                        os.replace(tmp, cpath)
                        self._prune_tts_cache()
                    except OSError:
                        pass
                    pcm = decode_mp3_to_pcm_f32(mp3, sr=SAMPLE_RATE)
                    return apply_radio_dsp(pcm, sr=SAMPLE_RATE, mic_profile=mic_profile, distance_m=distance_m), "edge_tts"
            except Exception as exc:
                with self._lock:
                    self.tts_status = "offline"
                    self.last_error = f"speech offline or too slow: {type(exc).__name__}"

        # 3. offline chime, not for shared talk
        if level == "SHARED":
            return np.zeros(0, dtype=np.float32), "fallback"
        return synth_fallback_radio_chime(sr=SAMPLE_RATE, level=level), "fallback"

    # play and wait until done
    def _play_radio_pcm_blocking(self, pcm: np.ndarray):
        if pcm.size == 0 or not self.output_ok:
            return
        with self._mix_lock:
            self._radio_buf = pcm
            self._radio_pos = 0
            self._radio_done_ev.clear()

        # wait for the end or an interruption
        max_wait = (len(pcm) / float(SAMPLE_RATE)) + 1.5
        deadline = time.time() + max_wait
        while not self._stop_ev.is_set() and not self._radio_done_ev.is_set():
            if time.time() >= deadline:
                with self._mix_lock:
                    self._radio_buf = None
                    self._radio_pos = 0
                    self._radio_done_ev.set()
                break
            self._radio_done_ev.wait(timeout=0.05)

    # is a player alert waiting
    def _has_preempting_alert(self) -> bool:
        with self._lock:
            return bool(self._heap and (-self._heap[0][0]) >= 2)

    # worker thread, plays the queue
    def _worker_loop(self):
        while not self._stop_ev.is_set():
            item = None
            with self._q_cond:
                while not self._stop_ev.is_set() and not self._heap:
                    self._q_cond.wait(timeout=0.5)
                if self._stop_ev.is_set():
                    break
                now = time.time()
                # best item that is not older than 12 s
                while self._heap:
                    _neg_p, _seq, created_ts, cand = heapq.heappop(self._heap)
                    if (now - created_ts) <= QUEUE_EXPIRE_S or cand.get("is_test"):
                        item = cand
                        break

            if item is None:
                continue

            is_shared = bool(item.get("is_shared"))
            turns = item.get("turns") or [
                {
                    "speaker": "Merkez",
                    "text": item.get("speech", ""),
                    "voice": item.get("voice", DEFAULT_VOICE),
                    "rate": "+5%",
                    "pitch": "+0Hz",
                    "profile_id": "dispatcher_ref",
                    "mic_profile": DISPATCHER_MIC_PROFILE,
                    "distance_m": None,
                    "pause_after_s": 0.0,
                    "channel": "shared" if is_shared else "dispatch",
                }
            ]

            with self._lock:
                my_gen = self._cancel_gen
                self._playing_is_shared = is_shared
                if is_shared:
                    self._preempt_shared_ev.clear()

            try:
                t_lim = TTS_TEST_TIMEOUT_S if item.get("is_test") else TTS_TIMEOUT_S
                for t_idx, turn in enumerate(turns):
                    if self._stop_ev.is_set():
                        break
                    with self._lock:
                        cancelled = (self._cancel_gen != my_gen)
                        blocked = (
                            cancelled
                            or (not self.prefs.get("enabled", True))
                            or self.prefs.get("muted", False)
                            or self.game_muted
                            or (is_shared and self.prefs.get("shared_freq", "normal") == "off")
                        )
                    if blocked:
                        break
                    if is_shared and (self._preempt_shared_ev.is_set() or self._has_preempting_alert()):
                        break

                    pcm, src = self._synthesize_or_load_pcm(
                        turn["text"],
                        turn["voice"],
                        item["level"],
                        timeout_s=t_lim,
                        language=item.get("language"),
                        rate=turn.get("rate", "+5%"),
                        pitch=turn.get("pitch", "+0Hz"),
                        profile_id=turn.get("profile_id", "dispatcher_ref"),
                        mic_profile=turn.get("mic_profile"),
                        distance_m=turn.get("distance_m"),
                    )

                    if self._stop_ev.is_set():
                        break
                    with self._lock:
                        cancelled = (self._cancel_gen != my_gen)
                        blocked = (
                            cancelled
                            or (not self.prefs.get("enabled", True))
                            or self.prefs.get("muted", False)
                            or self.game_muted
                            or (is_shared and self.prefs.get("shared_freq", "normal") == "off")
                        )
                        preempted = is_shared and (self._preempt_shared_ev.is_set() or bool(self._heap and (-self._heap[0][0]) >= 2))
                        if (not blocked) and (not preempted) and pcm.size > 0:
                            self.last_tts_source = src
                            if src == "cache":
                                self.cache_hits += 1
                                if self.tts_status != "offline":
                                    self.tts_status = "cached"
                            elif src == "edge_tts":
                                self.tts_status = "ready"
                                self.last_error = None
                            else:
                                self.fallback_count += 1
                            self.spoken_count += 1
                            self.last_spoken_text = f"{turn['speaker']}: {turn['text']}"
                            self.last_spoken_ts = round(time.time(), 2)
                    if blocked or preempted or pcm.size == 0:
                        break

                    self._record_radio_feed(
                        channel=turn.get("channel", "shared" if is_shared else "dispatch"),
                        speaker=turn["speaker"],
                        text=turn["text"],
                        distance_m=turn.get("distance_m"),
                        profile_id=turn.get("profile_id"),
                        level=item["level"],
                        clock=item.get("clock"),
                    )

                    self._play_radio_pcm_blocking(pcm)

                    # pause between turns
                    pause_s = float(turn.get("pause_after_s") or 0.0)
                    if pause_s > 0.0 and t_idx < len(turns) - 1:
                        end_p = time.time() + pause_s
                        while time.time() < end_p and not self._stop_ev.is_set():
                            if is_shared and (self._preempt_shared_ev.is_set() or self._has_preempting_alert()):
                                break
                            with self._lock:
                                if (self._cancel_gen != my_gen) or self.game_muted or self.prefs.get("muted", False) or (not self.prefs.get("enabled", True)):
                                    break
                            time.sleep(0.04)
            finally:
                with self._lock:
                    self._playing_is_shared = False

            # small pause between messages
            self._stop_ev.wait(0.26)
