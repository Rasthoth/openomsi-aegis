// number format for all styles: real minus sign, decimal sign and percent sign like the language does it
#pragma once
#include "lang.h"
#include "telemetry.h"
#include <cmath>

inline std::string num(double v) { const int n = (int)std::lround(v); return n < 0 ? sfmt("\u2212%d", -n) : sfmt("%d", n); }
inline std::string dec(double v) { std::string s = sfmt("%.1f", v); for (char& c : s) if (c == '.') c = decimalSign(); return s; }
inline std::string pct(double v) { return langIs("tr") ? "%" + num(v) : num(v) + "%"; }
inline std::string metersText(float d) { return d >= 1000 ? dec(d / 1000) : num(d > 50 ? std::lround(d / 10) * 10 : std::lround(d / 5) * 5); }
