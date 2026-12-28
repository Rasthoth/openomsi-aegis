#include "plugin_keys.h"
#include "state.h"
#include "map/omsi_files.h"
#include <cctype>
#include <cstring>
#include <set>
#include <utility>

namespace {
bool starts(const std::string& s, const char* p) { return s.compare(0, strlen(p), p) == 0; }

// "Ctrl+Shift+KeyH", "F7", "Numpad4" ... only real key names, a word like "Home" alone would be too vague
bool isHotkey(std::string s, bool& mods) {
    mods = false;
    for (bool more = true; more;) {
        more = false;
        for (const char* m : {"Ctrl+", "Shift+", "Alt+"}) if (starts(s, m)) { s.erase(0, strlen(m)); mods = more = true; }
    }
    if (s.size() == 4 && starts(s, "Key") && s[3] >= 'A' && s[3] <= 'Z') return true;
    if (s.size() == 6 && starts(s, "Digit") && isdigit((unsigned char)s[5])) return true;
    if (s.size() > 1 && s.size() < 4 && s[0] == 'F') { for (size_t i = 1; i < s.size(); ++i) if (!isdigit((unsigned char)s[i])) return false; return true; }
    if (s.size() > 6 && s.size() < 16 && starts(s, "Numpad")) return true;
    static const char* const names[] = {"Insert", "Delete", "Home", "End", "PageUp", "PageDown", "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Space", "Enter",
                                        "Tab", "Backspace", "Minus", "Equal", "Comma", "Period", "Slash", "Backslash", "Semicolon", "Quote", "Backquote", "BracketLeft",
                                        "BracketRight", "IntlBackslash", "Pause", "ScrollLock", "CapsLock", "Escape"};
    for (const char* n : names) if (s == n) return true;
    return false;
}

// texts in quotes that look like keys. comments are skipped
void scan(const std::string& t, const std::string& plugin, std::set<std::pair<std::string, std::string>>& out) {
    const bool hot = t.find("hotkey") != std::string::npos;
    if (!hot && t.find("key_down") == std::string::npos && t.find("keys_down") == std::string::npos) return;
    for (size_t i = 0; i < t.size(); ++i) {
        if (t[i] == '-' && i + 1 < t.size() && t[i + 1] == '-') {
            const bool block = t.compare(i + 2, 2, "[[") == 0;
            i = t.find(block ? "]]" : "\n", i);
            if (i == std::string::npos) return;
            continue;
        }
        if (t[i] != '"' && t[i] != '\'') continue;
        const char q = t[i];
        size_t e = i + 1;
        while (e < t.size() && t[e] != q && t[e] != '\n') e += t[e] == '\\' ? 2 : 1;
        if (e >= t.size()) return;
        bool mods = false;
        const std::string s = t.substr(i + 1, e - i - 1);
        if (s.size() < 32 && isHotkey(s, mods)) {
            // single named keys count only as a direct argument, "End" can be any word
            size_t b = i;
            while (b > 0 && (t[b - 1] == ' ' || t[b - 1] == '(' || t[b - 1] == ',')) --b;
            const bool vague = !mods && !(s.size() > 1 && (isdigit((unsigned char)s[1]) || starts(s, "Key") || starts(s, "Digit") || starts(s, "Numpad")));
            const size_t from = b > 24 ? b - 24 : 0;
            const std::string before = t.substr(from, b - from);
            if (!vague || before.find("hotkey") != std::string::npos || before.find("key_down") != std::string::npos) out.insert({s, plugin});
        }
        i = e;
    }
}

std::string escaped(const std::string& s) { std::string o; for (char c : s) { if (c == '"' || c == '\\') o += '\\'; o += c; } return o; }
bool endsLua(const std::wstring& n) { return n.size() > 4 && !_wcsicmp(n.c_str() + n.size() - 4, L".lua"); }
}

void writeOtherKeys(const std::wstring& dataDir) {
    std::set<std::pair<std::string, std::string>> keys;
    unsigned files = 0;
    auto file = [&](const std::wstring& path, const std::string& name, const omsi::Stamp& st) {
        if (starts(name, "aegis_") || name == "motor_hud" || st.size > (4u << 20)) return;   // our own ones answer by themselves
        std::string t;
        if (omsi::readAll(path, t)) { ++files; scan(t, name, keys); }
    };
    for (auto& root : omsi::Roots::find(dataDir).dirs)
        for (auto& e : omsi::list(root + L"\\plugins")) {
            const std::wstring p = root + L"\\plugins\\" + e.name;
            if (!e.dir) { if (endsLua(e.name)) file(p, toUtf8(e.name.substr(0, e.name.size() - 4)), e.st); }
            else for (auto& f : omsi::list(p)) if (!f.dir && endsLua(f.name)) file(p + L"\\" + f.name, toUtf8(e.name), f.st);
        }
    std::string o = "{\"list\":[";
    for (auto& k : keys) o += std::string(o.back() == '[' ? "" : ",") + "[\"" + k.first + "\",\"" + escaped(k.second) + "\"]";
    o += "]}";
    if (!omsi::writeAll(dataDir + L"\\other_keys.json", o)) g_log.line("cannot write other_keys.json");
    g_log.line("other plugins: %u files, %u shortcuts", files, (unsigned)keys.size());
}
