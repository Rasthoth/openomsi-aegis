#include "lang.h"
#include "lang_data.h"
#include <atomic>
#include <cstring>
#include <iterator>
#include <string_view>
#include <unordered_map>

static std::atomic<int> g_lang{0};

bool setLang(const std::string& code) {
    for (int i = 0; i < (int)std::size(kLangCodes); ++i) if (code == kLangCodes[i]) { g_lang = i; return true; }
    return false;
}
const char* langCode() { return kLangCodes[g_lang]; }
bool langIs(const char* code) { return !strcmp(langCode(), code); }
char decimalSign() { return kLangDec[g_lang]; }

const char* say(const char* english) {
    static const auto map = [] {
        std::unordered_map<std::string_view, const LangRow*> m;
        for (auto& r : kLangRows) m.emplace(r.t[0], &r);
        return m;
    }();
    const auto it = map.find(english);
    return it == map.end() ? english : it->second->t[g_lang];
}
