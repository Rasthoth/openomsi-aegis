# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Rasthoth
"""finds free ports and folders by itself, nothing here is tied to one pc
the lua plugin and the cockpit read the result from server.json"""

import json
import mmap
import os
import re
import socket
import time
import urllib.request
from pathlib import Path

UDP_FIRST = 19850       # the plugin starts with this one, later it reads server.json
HTTP_FIRST = 8090
TRIES = 20
BASE_DIR = Path(__file__).resolve().parent


def get_lan_ip():
    """address of this pc in the local network, sends nothing"""
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("10.255.255.255", 1))
            return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"


def exclusive(sock):
    """windows would let two programs share a port, we do not want that"""
    if hasattr(socket, "SO_EXCLUSIVEADDRUSE"):
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)


def bind_udp(host, first=UDP_FIRST):
    for port in range(first, first + TRIES):
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            exclusive(sock)
            sock.bind((host, port))
            return sock, port
        except OSError:
            sock.close()
    raise OSError(f"no free UDP port from {first} to {first + TRIES - 1}")


def bind_http(server_class, handler, host, first=HTTP_FIRST):
    for port in range(first, first + TRIES):
        try:
            return server_class((host, port), handler), port
        except OSError:
            continue
    raise OSError(f"no free web port from {first} to {first + TRIES - 1}")


def plugin_dirs():
    """Plugins folders that hold this version of the plugins"""
    found = []
    own = BASE_DIR.parent / "Plugins"
    launcher = Path.home() / ".openomsi" / "launcher.json"
    cand = [own]
    try:
        game = json.loads(launcher.read_text(encoding="utf-8", errors="ignore")).get("game")
        if game:
            cand.append(Path(game).parent / "Plugins")
    except (OSError, ValueError, AttributeError):
        pass
    for p in cand:
        try:
            if (p / "aegis_settings.lua").is_file() and p.resolve() not in found:
                found.append(p.resolve())
        except OSError:
            pass
    return found


def saved_language(default=None):
    """language picked in the settings menu of the game, default if it says "auto" """
    for p in plugin_dirs():
        try:
            code = (p / "aegis_settings.data" / "lang.txt").read_text(encoding="utf-8").strip()
            if re.fullmatch(r"[a-z]{2}", code):
                return code
        except OSError:
            pass
    return default


class LiveFile:
    """a small json file that changes all the time and is read by the game plugins
    it stays open and is changed in memory. a file that is replaced again and again makes the reader wait for the
    virus scanner, and then the whole game waits. the counters at both ends differ if somebody reads while we write"""

    def __init__(self, path, size=16384):
        self.path, self.size, self.map, self.n = Path(path), size, None, int(time.time()) % 100000000

    def _open(self, need):
        size = self.size
        while size < need:
            size *= 2
        if self.map is not None and size == self.size:
            return
        self.close()
        self.path.parent.mkdir(parents=True, exist_ok=True)
        with open(self.path, "a+b"):
            pass
        with open(self.path, "r+b") as f:
            f.truncate(size)
            self.map = mmap.mmap(f.fileno(), size)
        self.size = size

    def write(self, data):
        body = json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode("utf-8")[1:-1]
        self.n += 1
        num = b"%010d" % self.n
        head, tail = b'{"sq":"' + num + b'",', b'"sq2":"' + num + b'"}'
        self._open(len(head) + len(body) + 1 + len(tail))
        # end first, start last: a reader goes from the start to the end
        end = self.size - len(tail)
        self.map[end:self.size] = tail
        self.map[len(head):end] = (body + b",").ljust(end - len(head))
        self.map[:len(head)] = head

    def close(self):
        if self.map is not None:
            self.map.close()
            self.map = None


class ServerFile:
    """server.json: tells the plugin and the cockpit which ports we got"""

    def __init__(self):
        self.dirs = [p / "aegis_dispatch.data" for p in plugin_dirs()]
        self.info = {}
        self.files = {}

    def add_dir(self, path):
        p = Path(path)
        if p not in self.dirs and p.parent.is_dir():
            self.dirs.append(p)
            self.write(True)

    def running(self):
        """info of a server that runs already, or None"""
        for d in self.dirs:
            try:
                info = json.loads((d / "server.json").read_text(encoding="utf-8"))
                port = int(info["http"])
                if not info.get("alive"):
                    continue
                with urllib.request.urlopen(f"http://127.0.0.1:{port}/api/health", timeout=1.5) as r:
                    if json.loads(r.read().decode("utf-8")).get("app") == "aegis_dispatch":
                        return info
            except (OSError, ValueError, KeyError, TypeError, AttributeError):
                continue
        return None

    def write(self, alive):
        if not self.info:
            return
        info = {**self.info, "alive": bool(alive), "ts": round(time.time(), 1), "pid": os.getpid()}
        for d in self.dirs:
            try:
                if d not in self.files:
                    self.files[d] = LiveFile(d / "server.json", 1024)
                self.files[d].write(info)
            except (OSError, ValueError):
                pass        # next time


def steam_omsi_dirs():
    """OMSI 2 in every steam library of this pc"""
    steam = []
    try:
        import winreg
        for hive, key, name in (
            (winreg.HKEY_CURRENT_USER, r"Software\Valve\Steam", "SteamPath"),
            (winreg.HKEY_LOCAL_MACHINE, r"SOFTWARE\WOW6432Node\Valve\Steam", "InstallPath"),
            (winreg.HKEY_LOCAL_MACHINE, r"SOFTWARE\Valve\Steam", "InstallPath"),
        ):
            try:
                with winreg.OpenKey(hive, key) as k:
                    steam.append(Path(winreg.QueryValueEx(k, name)[0]))
            except OSError:
                pass
    except ImportError:
        steam += [Path.home() / ".steam/steam", Path.home() / ".local/share/Steam"]
    libs = list(steam)
    for s in steam:
        try:
            vdf = (s / "steamapps" / "libraryfolders.vdf").read_text(encoding="utf-8", errors="ignore")
            libs += [Path(m.replace("\\\\", "\\")) for m in re.findall(r'"path"\s+"([^"]+)"', vdf)]
        except OSError:
            pass
    out = []
    for lib in libs:
        p = lib / "steamapps" / "common" / "OMSI 2"
        if p.is_dir() and p not in out:
            out.append(p)
    return out
