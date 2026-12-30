# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Rasthoth
"""texts of the server in all languages. source: lang/strings.txt, lang.json is made by tools/build_lang.py"""

import json
from pathlib import Path

_D = json.loads((Path(__file__).resolve().parent / "lang.json").read_text(encoding="utf-8"))
CODES = _D["codes"]
_cur = "en"


def set_lang(code):
    """True if the language changed"""
    global _cur
    code = str(code or "").lower()
    if code not in CODES or code == _cur:
        return False
    _cur = code
    return True


def get_lang():
    return _cur


def num(value, digits=1):
    """number with the decimal sign of the language"""
    s = f"{value:.{digits}f}"
    return s if _cur == "en" else s.replace(".", ",")


def tr(key, **values):
    """text in the current language, {name} parts are filled in"""
    text = _D["texts"].get(key, {}).get(_cur, key)
    return text.format(**values) if values else text
