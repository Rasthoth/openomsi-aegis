"""AEGIS COCKPIT vehicle profile maker
reads .bus / model / script / const files (read only) and writes profiles.json
not needed anymore, aegis_cockpit.exe reads the bus itself (src/profile.cpp), only kept for comparing
usage: python make_profiles.py [--root "OMSI 2 folder"] [--out file]"""
import argparse, collections, json, os, re, sys
from functools import lru_cache

HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.normpath(os.path.join(HERE, "..", ".."))


@lru_cache(None)
# file as a tuple of trimmed lines
def lines(path):
    try:
        with open(path, encoding="cp1252", errors="replace") as f:
            return tuple(x.strip() for x in f)
    except OSError:
        return ()


def rel(base, name):
    return os.path.normpath(os.path.join(base, name.replace("\\", "/")))


# number or None
def num(s):
    try:
        return float(s)
    except ValueError:
        return None


def listed(L, tag, base):
    """[script], [varnamelist], [constfile]: count + file names"""
    out = []
    for i, x in enumerate(L):
        if x.lower() == tag and i + 1 < len(L) and L[i + 1].isdigit():
            out += [rel(base, s) for s in L[i + 2:i + 2 + int(L[i + 1])]]
    return out


# index of the line after a tag
def after(L, tag):
    for i, x in enumerate(L):
        if x.lower() == tag and i + 1 < len(L):
            return i + 1
    return None


@lru_cache(None)
def script_info(path):
    """PAX_ExitN -> door leaf pair, door var prefix (door_ / door), electric or not"""
    exits = collections.defaultdict(set)
    prefix = collections.Counter()
    electric = False
    for x in lines(path):
        x = x.split("'", 1)[0]
        if not x:
            continue
        if ">" in x and "_Open" in x:
            d = re.findall(r"\(L\.L\.(door_?)(\d)\)", x, re.I)
            if d:
                for e in re.findall(r"S\.L\.PAX_Exit(\d)_Open", x, re.I):
                    exits[int(e)].add(int(d[0][1]) // 2)
                    prefix[d[0][0].lower()] += 1
        if re.search(r"(^|\s)1\s+\(S\.L\.visvar_equipment_is_electric\)", x, re.I):
            electric = True
    return {k: frozenset(v) for k, v in exits.items()}, prefix, electric


@lru_cache(None)
# constants of a const file
def const(path):
    L, out = lines(path), {}
    for i, x in enumerate(L):
        if x.lower() == "[const]" and i + 2 < len(L):
            v = num(L[i + 2])
            if v is not None:
                out[L[i + 1].lower()] = v
    return out


@lru_cache(None)
def section(path):
    """one .bus part: size (from the model origin), axles, door leaves in the model, rear part"""
    L, base = lines(path), os.path.dirname(path)
    s = {"box": None, "axles": [], "leaves": frozenset(), "next": None}
    i = after(L, "[boundingbox]")
    if i:
        b = [num(y) for y in L[i:i + 6]]
        if len(b) == 6 and None not in b and 1.0 < b[1] < 25.0:
            s["box"] = b
    s["axles"] = sorted((v for j, x in enumerate(L[:-1]) if x.lower() == "achse_long"
                         for v in [num(L[j + 1])] if v is not None), reverse=True)
    i = after(L, "[model]")
    if i:
        M = lines(rel(base, L[i]))
        # "door2" under [mouseevent] is a click name, not an animation
        s["leaves"] = frozenset(m[1] for j, y in enumerate(M)
                                for m in [re.fullmatch(r"door_?(\d)(?:_position[xy]|_[xy])?", y, re.I)]
                                if m and M[j - 1].lower() != "[mouseevent]")
    i = after(L, "[couple_back]")
    if i:
        n = rel(base, L[i])
        s["next"] = n if os.path.exists(n) else None
    return s


# profile of one bus
def profile(path):
    L, base = lines(path), os.path.dirname(path)
    low = {x.lower() for x in L}
    if "[passengercabin]" not in low or "[script]" not in low:
        return None
    vars_ = {}
    for f in listed(L, "[varnamelist]", base):
        for x in lines(f):
            if x:
                vars_.setdefault(x.lower(), x)
    if "engine_n" not in vars_:
        return None

    parts, p = [], path
    while p and len(parts) < 4:
        parts.append(section(p))
        p = parts[-1]["next"]

    r = {}
    exits, prefix, electric, consts = collections.defaultdict(set), collections.Counter(), False, {}
    for f in listed(L, "[script]", base):
        e, pr, el = script_info(f)
        electric |= el
        prefix += pr
        for k, v in e.items():
            exits[k] |= v
    for f in listed(L, "[constfile]", base):
        consts.update(const(f))

    # doors: leaves that really move in the model. pairs = pair number per door (door_2/3 -> 1)
    # prefix: first the one the script uses for passengers, then the one with more leaves
    leaves = frozenset().union(*(s["leaves"] for s in parts))
    has = {pre: {int(d) // 2 for d in leaves if pre + d in vars_} for pre in ("door_", "door")}
    pre = max(has, key=lambda k: (prefix[k], len(has[k]), k == "door_"))
    pairs = sorted(has[pre])
    if pairs:
        r["door_var"], r["pairs"] = pre, pairs

    # PAX_ExitN -> door number (1 = front). an exit disabled in the script takes the door of its pair, else 0
    if exits and pairs:
        m = []
        for n in range(8):
            c = sorted({pairs.index(q) + 1 for q in exits.get(n, ()) if q in pairs})
            m.append(c[0] if len(c) == 1 else 0)
        m = [v or m[n ^ 1] for n, v in enumerate(m)]
        if any(m):
            r["exits"] = m

    # fuel and battery
    cap = consts.get("engine_tank_capacity")
    if cap and cap > 5:
        r["tank_l"] = cap
    rpm = consts.get("engine_governed_max_rpm")      # rev limiter, used for the rpm bar scale
    if rpm and 1000 <= rpm <= 6000:
        r["max_rpm"] = round(rpm)
    bus = os.path.basename(path).lower()
    folder = os.path.basename(base).lower()
    if "elfa2_battery_level" in vars_:
        r["batt"] = {"var": vars_["elfa2_battery_level"], "max": 1.0, "ev": False}
    elif electric and "battery_tank_content" in vars_:
        r["batt"] = {"var": vars_["battery_tank_content"], "max": 250.0, "ev": True}
    elif folder == "bluebus12" or (folder == "gmc lf12e" and "electric" in bus):
        # these two buses keep the charge in the tank var
        r["batt"] = {"var": vars_.get("engine_tank_content", "engine_tank_content"), "max": cap or 250.0, "ev": True}
    if "batt" in r and r["batt"]["ev"] and "e_motor_on" in vars_:
        r["batt"]["ready"] = vars_["e_motor_on"]

    # sizes, each part from its own body_frame origin
    boxes = []
    for s in parts:
        if not s["box"]:
            break
        w, ln, _, _, cy, _ = s["box"]
        boxes.append({"front": round(cy + ln / 2, 3), "rear": round(cy - ln / 2, 3)})
    if boxes:
        r["parts"] = boxes
    ax = parts[0]["axles"]
    if len(ax) >= 2 and ax[0] - ax[1] > 2.0:
        r["axle_f"], r["axle_r"] = round(ax[0], 3), round(ax[1], 3)   # front + drive axle (third axle not counted)
    return r or None


# find the OMSI 2 folder
def game_root():
    try:
        with open(os.path.expanduser(r"~\.openomsi\launcher.json"), encoding="utf-8") as f:
            return json.load(f).get("root")
    except (OSError, ValueError):
        return None


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    a = argparse.ArgumentParser()
    a.add_argument("--root", default=game_root())
    a.add_argument("--out", default=os.path.join(APP, "Plugins", "aegis_cockpit.data", "profiles.json"))
    a = a.parse_args()
    if not a.root or not os.path.isdir(os.path.join(a.root, "Vehicles")):
        sys.exit("OMSI 2 klasörü bulunamadı; --root ile verin.")
    out = {}
    for root in (a.root, APP):                       # openOMSI content overrides the same file
        for d, _, files in os.walk(os.path.join(root, "Vehicles")):
            for f in files:
                if f.lower().endswith(".bus"):
                    p = os.path.join(d, f)
                    r = profile(p)
                    if r:
                        out[os.path.relpath(p, root).replace("\\", "/").lower()] = r
    if not out:
        sys.exit("Hiç araç bulunamadı; dosya yazılmadı.")
    tmp = a.out + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump({"v": 1, "buses": out}, f, ensure_ascii=False, separators=(",", ":"))
    os.replace(tmp, a.out)
    print(f"{len(out)} buses -> {a.out} ({os.path.getsize(a.out) // 1024} KB)")


if __name__ == "__main__":
    main()
