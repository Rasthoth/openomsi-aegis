#!/usr/bin/env python3
"""puts the texts of lang/strings.txt into the plugins, the cockpit source, the server and the web page,
and the shared code of tools/keys.lua (shortcuts) and tools/sounds.lua (warning sounds) into the plugins

python tools/build_lang.py          write everything
python tools/build_lang.py --check  only check, exit code 1 if something is missing or old
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PH = re.compile(r"%[+\d.]*[a-zA-Z%]|\{\w+\}")
problems = []


def read_table():
    """returns codes, settings {name: {code: value}}, texts {english: {code: text}}"""
    codes, meta, texts = [], {}, {}
    for n, line in enumerate((ROOT / "lang" / "strings.txt").read_text(encoding="utf-8").splitlines(), 1):
        if not line or line.startswith("#"):
            continue
        c = line.split("¦")
        if c[0] == "@code":
            codes = c[1:]
            continue
        if len(c) != len(codes) + 1:
            problems.append(f"strings.txt:{n}: {len(c) - 1} languages, expected {len(codes)}")
            continue
        if c[0].startswith("@"):
            key, en = c[0][1:].split("|")
            meta[key] = {"en": en, **dict(zip(codes, c[1:]))}
            continue
        if c[0] in texts:
            problems.append(f"strings.txt:{n}: twice: {c[0]}")
        for code, t in zip(codes, c[1:]):
            a, b = PH.findall(c[0]), PH.findall(t)
            if (sorted(a) != sorted(b)) if "{" in c[0] else (a != b and sorted(a) != sorted(b)):
                problems.append(f"strings.txt:{n}: {code}: placeholders differ: {t}")
        texts[c[0]] = dict(zip(codes, c[1:]))
    return ["en"] + codes, meta, texts


CODES, META, TEXTS = read_table()


def unescape(s):
    return re.sub(r"\\(u\{?([0-9a-fA-F]{4})\}?|.)", lambda m: chr(int(m[2], 16)) if m[2] else m[1], s)


def used(src, pattern, where):
    """english keys used in a source file, in order"""
    keys = []
    for m in re.finditer(pattern, src):
        k = unescape(m[1])
        if k not in TEXTS:
            problems.append(f"{where}: not in strings.txt: {k}")
        elif k not in keys:
            keys.append(k)
    return keys


def q(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


LUA = '''-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { %(list)s }, name = { %(name)s },
  dec = { %(dec)s },
  game = { %(game)s },
  t = {
%(tables)s
  } }
-- text in the current language, extra values go into it like string.format
local function T(key, ...)
  local s = I18N.t[I18N.cur]
  s = s and s[key] or key
  if select("#", ...) > 0 then return string.format(s, ...) end
  return s
end
-- decimal sign of the language
function I18N.num(s)
  local d = I18N.dec[I18N.cur]
  if d == "." then return s end
  return (string.gsub(s, "%%.", d))
end
-- change the language, true if it is a new one
function I18N.set(code)
  if type(code) ~= "string" or code == I18N.cur or I18N.name[code] == nil then return false end
  I18N.cur = code
  return true
end
-- language of the game, english if we dont have it
function I18N.of_game()
  if not omsi or type(omsi.game) ~= "table" or type(omsi.game.settings) ~= "function" then return "en" end
  local ok, s = pcall(omsi.game.settings)
  if not ok or type(s) ~= "table" then return "en" end
  for _, v in ipairs({ s.ui_language or "", s.language or "" }) do
    local c = I18N.game[string.upper(string.sub(tostring(v), 1, 3))] or string.lower(string.sub(tostring(v), 1, 2))
    if I18N.name[c] ~= nil and v ~= "" then return c end
  end
  return "en"
end
-- message from aegis_settings, true if the language changed
function I18N.hear(topic, data)
  return topic == "aegis_lang" and type(data) == "table" and I18N.set(data.lang)
end
I18N.set(I18N.of_game())
-- lang:end'''


def lua_block(keys):
    tables = []
    for c in CODES[1:]:
        rows = ", ".join(f"[{q(k)}] = {q(TEXTS[k][c])}" for k in keys if TEXTS[k][c] != k)
        tables.append(f"    {c} = {{ {rows} }},")
    return LUA % {
        "list": ", ".join(q(c) for c in CODES),
        "name": ", ".join(f"{c} = {q(META['name'][c])}" for c in CODES),
        "dec": ", ".join(f"{c} = {q(META['dec'][c])}" for c in CODES),
        "game": ", ".join(f"{g} = {q(c)}" for c in CODES for g in META["game"][c].split()),
        "tables": "\n".join(tables),
    }


def cpp_table(keys):
    out = ["// made by tools/build_lang.py, edit lang/strings.txt instead", "#pragma once",
           "static const char* const kLangCodes[] = {" + ", ".join(q(c) for c in CODES) + "};",
           "static const char  kLangDec[] = {" + ", ".join(f"'{META['dec'][c]}'" for c in CODES) + "};",
           "struct LangRow { const char* t[" + str(len(CODES)) + "]; };",
           "static const LangRow kLangRows[] = {"]
    esc = lambda s: "".join(ch if ord(ch) < 128 else f"\\u{ord(ch):04x}" for ch in q(s))
    for k in keys:
        out.append("    {{" + ", ".join([esc(k)] + [esc(TEXTS[k][c]) for c in CODES[1:]]) + "}},")
    return "\n".join(out + ["};", ""])


def put(path, text, check):
    old = path.read_text(encoding="utf-8") if path.exists() else None
    if old == text:
        return
    if check:
        problems.append(f"{path.relative_to(ROOT)}: old, run tools/build_lang.py")
    else:
        path.write_text(text, encoding="utf-8", newline="\n")
        print("written:", path.relative_to(ROOT))


def main():
    check = "--check" in sys.argv
    everything = set()
    hotkeys = (ROOT / "tools" / "keys.lua").read_text(encoding="utf-8")
    sounds = (ROOT / "tools" / "sounds.lua").read_text(encoding="utf-8")
    for f in sorted((ROOT / "Plugins").glob("*.lua")):
        # shared code for the shortcuts, right after the language block
        whole = f.read_text(encoding="utf-8")
        src = re.sub(r"-- keys:begin.*?-- keys:end\n", lambda _: hotkeys, whole, flags=re.S)
        # shared switches for the warning sounds, only in plugins that have some
        src = re.sub(r"-- sounds:begin.*?-- sounds:end\n", lambda _: sounds, src, flags=re.S)
        m = re.search(r"-- lang:begin.*?-- lang:end", src, re.S)
        if not m:
            continue
        body = src[:m.start()] + src[m.end():]
        keys = used(body, r'\bT\(\s*"((?:\\.|[^"\\])*)"', f.name)
        # words that sit in tables and go through T() later are marked with --[[T]]
        keys += [k for k in used(body, r'--\[\[T\]\]\s*"((?:\\.|[^"\\])*)"', f.name) if k not in keys]
        everything.update(keys)
        put(f, src[:m.start()] + lua_block(keys) + src[m.end():], check)

    src_dir = ROOT / "aegis_cockpit" / "src"
    keys = []
    for f in sorted(src_dir.glob("*.cpp")):
        for k in used(f.read_text(encoding="utf-8"), r'\bsay\(\s*"((?:\\.|[^"\\])*)"', f.name):
            if k not in keys:
                keys.append(k)
    everything.update(keys)
    if keys:
        put(src_dir / "lang_data.h", cpp_table(keys), check)

    # the server and the web page
    disp = ROOT / "aegis_dispatch"
    keys = used("\n".join((disp / f).read_text(encoding="utf-8") for f in ("server.py", "aegis_audio.py")), r'\btr\(\s*"((?:\\.|[^"\\])*)"', "server.py")
    everything.update(keys)
    put(disp / "lang.json", json.dumps({"codes": CODES, "names": META["name"], "texts": {k: TEXTS[k] for k in keys}},
                                       ensure_ascii=False, indent=0) + "\n", check)
    web = used((disp / "static" / "app.js").read_text(encoding="utf-8"), r'\bT\(\s*"((?:\\.|[^"\\])*)"', "app.js")
    html = (disp / "static" / "index.html").read_text(encoding="utf-8")
    for m in re.finditer(r'data-t(?:-title|-ph|-aria)?="([^"]*)"', html):
        k = m[1].replace("&amp;", "&")
        if k not in TEXTS:
            problems.append(f"index.html: not in strings.txt: {k}")
        elif k not in web:
            web.append(k)
    everything.update(web)
    put(disp / "static" / "lang.js", "// made by tools/build_lang.py, edit lang/strings.txt instead\nwindow.AEGIS_LANG = "
        + json.dumps({"names": META["name"], "texts": {k: TEXTS[k] for k in web}}, ensure_ascii=False, indent=0) + ";\n", check)

    unused = [k for k in TEXTS if k not in everything]
    if unused:
        print(f"note: {len(unused)} texts are not used:", *unused, sep="\n  ")
    for p in problems:
        print("PROBLEM", p)
    print(f"{len(TEXTS)} texts, {len(CODES)} languages, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
