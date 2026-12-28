#include "text.h"
#include "lang.h"
#include "state.h"
#include <algorithm>
#include <cwctype>
#include <iterator>

namespace {
constexpr wchar_t DOTLESS = 0x131, DOTTED = 0x130;
// lower case, turkish i aware
wchar_t low(wchar_t c, bool tr) {
    if (c == DOTTED) return L'i';
    if (c == L'I') return tr ? DOTLESS : L'i';
    wchar_t o = c;
    LCMapStringEx(LOCALE_NAME_INVARIANT, LCMAP_LOWERCASE, &c, 1, &o, 1, nullptr, nullptr, 0);
    return o;
}
// upper case, turkish i aware
wchar_t up(wchar_t c, bool tr) {
    if (c == DOTLESS) return L'I';
    if (c == L'i') return tr ? DOTTED : L'I';
    wchar_t o = c;
    LCMapStringEx(LOCALE_NAME_INVARIANT, LCMAP_UPPERCASE, &c, 1, &o, 1, nullptr, nullptr, 0);
    return o;
}
bool letter(wchar_t c) { return IsCharAlphaW(c); }
bool lower(wchar_t c) { return letter(c) && up(c, c == L'i') != c; }
bool digit(wchar_t c) { return c >= L'0' && c <= L'9'; }
// word limits: anything but letters and digits. "D5", "N11" are words
bool word(wchar_t c) { return letter(c) || digit(c); }

// short forms that stay upper case
bool keep(const std::wstring& w) {
    static const wchar_t* k[] = {L"IBIS", L"ASR", L"ABS", L"ESP", L"AEB", L"PIN", L"STOP", L"VDV", L"IVU", L"ZOB", L"HBF", L"LED", L"PC", L"EV", L"BG", L"NM", L"GPS", L"TTS", L"FM", L"AI", L"DB", L"BVG", L"VBB", L"VBBH", L"INVG", L"CNG", L"KM", L"II", L"III", L"IV", L"VI"};
    return std::any_of(std::begin(k), std::end(k), [&](const wchar_t* x) { return w == x; }) || std::any_of(w.begin(), w.end(), digit);
}
// german words, use normal i for them
bool german(const std::wstring& w) {
    static const wchar_t* k[] = {L"LEITSTELLE", L"LINIE", L"FAHRTZIEL", L"BETRIEBSHOF", L"DIENST", L"ZIEL"};
    return std::any_of(std::begin(k), std::end(k), [&](const wchar_t* x) { return w == x; });
}
// all caps = no small letter and at least one real word
bool shouting(const std::wstring& s) {
    size_t run = 0, best = 0;
    for (size_t i = 0; i <= s.size(); ++i) {
        if (i < s.size() && lower(s[i])) return false;
        if (i < s.size() && word(s[i])) { ++run; continue; }
        if (run > 2 && !keep(s.substr(i - run, run))) best = std::max(best, run);
        run = 0;
    }
    return best > 2;
}
// each: first letter of every word stays big (place names)
void calm(std::wstring& s, bool tr, bool each) {
    bool first = true;
    for (size_t i = 0; i < s.size();) {
        if (!word(s[i])) { ++i; continue; }
        size_t e = i;
        while (e < s.size() && word(s[e])) ++e;
        const std::wstring w = s.substr(i, e - i);
        if (!keep(w)) {
            const bool t = tr && !german(w);
            const bool suffix = i && (s[i - 1] == L'\'' || s[i - 1] == 0x2019);   // suffix after a name
            for (size_t k = i; k < e; ++k) if (k > i || suffix || !(first || each)) s[k] = low(s[k], t);
        }
        first = false;
        i = e;
    }
}
// first letter big
void capital(std::wstring& s) {
    for (size_t i = 0; i < s.size(); ++i) {
        if (digit(s[i]) || s[i] == L'~') return;
        if (letter(s[i])) { if (lower(s[i])) s[i] = up(s[i], langIs("tr")); return; }
    }
}
}  // namespace

// title text
std::string tidyTitle(const std::string& s) {
    std::wstring w = toWide(s);
    if (shouting(w)) calm(w, langIs("tr"), false);
    capital(w);
    return toUtf8(w);
}

// message text
std::string tidyMessage(const std::string& s) {
    std::wstring w = toWide(s);
    if (shouting(w)) calm(w, langIs("tr"), false);
    capital(w);
    if (decimalSign() == '.') return toUtf8(w);
    // digit.digit + space + unit: decimal comma
    static const wchar_t* unit[] = {L"bar", L"kJ", L"km", L"m", L"sn", L"dk", L"l", L"\u00b0C", L"%", L"kWh", L"ton", L"t", L"s", L"min"};
    for (size_t i = 1; i + 2 < w.size(); ++i) {
        if (w[i] != L'.' || !digit(w[i - 1]) || !digit(w[i + 1])) continue;
        size_t a = i, e = i + 1;
        while (a && digit(w[a - 1])) --a;
        while (e < w.size() && digit(w[e])) ++e;
        if ((a && w[a - 1] == L'.') || e - i > 3 || e >= w.size() || w[e] != L' ') continue;   // date, version, thousands
        for (auto* u : unit) {
            const size_t n = wcslen(u);
            if (w.compare(e + 1, n, u) == 0 && (e + 1 + n >= w.size() || !word(w[e + 1 + n]))) { w[i] = L','; break; }
        }
    }
    return toUtf8(w);
}

// does the text have turkish letters
bool looksTurkish(const std::string& s) {
    for (wchar_t c : toWide(s)) if (c == DOTTED || c == DOTLESS || c == 0x15E || c == 0x15F || c == 0x11E || c == 0x11F) return true;
    return false;
}

// place name
std::string tidyPlace(const std::string& s, bool turkish) {
    std::wstring w = toWide(s);
    if (!shouting(w)) return s;
    calm(w, turkish, true);
    return toUtf8(w);
}
