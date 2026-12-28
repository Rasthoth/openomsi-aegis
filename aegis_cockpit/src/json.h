// small json reader (one packet <= 8 KB). bad input returns false, never throws
#pragma once
#include <cstdlib>
#include <string>
#include <utility>
#include <vector>

struct Json {
    enum Type { Null, Bool, Num, Str, Arr, Obj } type = Null;
    double      num = 0;                        // 0/1 for Bool
    std::string str;
    std::vector<Json> arr;                      // values for Obj
    std::vector<std::string> keys;              // names for Obj, same order as arr

    const Json* find(const char* k) const {
        for (size_t i = 0; i < keys.size(); ++i) if (keys[i] == k) return &arr[i];
        return nullptr;
    }
    bool has(const char* k) const { const Json* j = find(k); return j && j->type != Null; }
    double n(const char* k, double d = 0) const {
        const Json* j = find(k);
        return j && (j->type == Num || j->type == Bool) ? j->num : d;
    }
    int i(const char* k, int d = 0) const {
        double v = n(k, d);
        return v > 2e9 ? 2000000000 : v < -2e9 ? -2000000000 : (int)(v < 0 ? v - 0.5 : v + 0.5);
    }
    bool b(const char* k) const { return n(k) != 0; }
    std::string s(const char* k) const { const Json* j = find(k); return j && j->type == Str ? j->str : std::string(); }
    // empty list if missing. an empty lua table {} counts as an empty list too
    const std::vector<Json>& a(const char* k) const {
        static const std::vector<Json> none;
        const Json* j = find(k);
        return j && j->type == Arr ? j->arr : none;
    }

    // parse a whole text
    static bool parse(const std::string& t, Json& out) {
        const char* p = t.data(); const char* e = p + t.size();
        out = Json();
        if (!val(p, e, out, 0)) return false;
        ws(p, e);
        return p == e;
    }
private:
    // skip spaces
    static void ws(const char*& p, const char* e) { while (p < e && (*p == ' ' || *p == '\t' || *p == '\r' || *p == '\n')) ++p; }
    // match a fixed word
    static bool lit(const char*& p, const char* e, const char* w) {
        const char* q = p;
        for (; *w; ++w, ++q) if (q >= e || *q != *w) return false;
        p = q;
        return true;
    }
    // code point to utf-8
    static void utf8(std::string& s, unsigned c) {
        if (c < 0x80) s += (char)c;
        else if (c < 0x800)   { s += (char)(0xC0 | c >> 6); s += (char)(0x80 | (c & 63)); }
        else if (c < 0x10000) { s += (char)(0xE0 | c >> 12); s += (char)(0x80 | (c >> 6 & 63)); s += (char)(0x80 | (c & 63)); }
        else { s += (char)(0xF0 | c >> 18); s += (char)(0x80 | (c >> 12 & 63)); s += (char)(0x80 | (c >> 6 & 63)); s += (char)(0x80 | (c & 63)); }
    }
    static bool hex4(const char*& p, const char* e, unsigned& c) {
        if (e - p < 4) return false;
        c = 0;
        for (int k = 0; k < 4; ++k, ++p) {
            char h = *p;
            c = c << 4 | (h >= '0' && h <= '9' ? h - '0' : h >= 'a' && h <= 'f' ? h - 'a' + 10 : h >= 'A' && h <= 'F' ? h - 'A' + 10 : 255u);
            if (c & ~0xFFFFu) return false;
        }
        return true;
    }
    // read a string
    static bool text(const char*& p, const char* e, std::string& s) {
        for (++p; p < e; ) {
            char c = *p++;
            if (c == '"') return true;
            if (c != '\\') { s += c; continue; }
            if (p >= e) return false;
            c = *p++;
            switch (c) {
            case 'n': s += '\n'; break;
            case 't': s += '\t'; break;
            case 'r': s += '\r'; break;
            case 'b': case 'f': s += ' '; break;
            case 'u': {
                unsigned u, l;
                if (!hex4(p, e, u)) return false;
                if (u >= 0xD800 && u < 0xDC00 && e - p >= 6 && p[0] == '\\' && p[1] == 'u') {
                    p += 2;
                    if (!hex4(p, e, l)) return false;
                    u = 0x10000 + ((u - 0xD800) << 10) + ((l - 0xDC00) & 0x3FF);
                }
                utf8(s, u);
                break;
            }
            default: s += c;
            }
        }
        return false;
    }
    // read any value
    static bool val(const char*& p, const char* e, Json& o, int depth) {
        ws(p, e);
        if (p >= e || depth > 12) return false;
        if (*p == '"') { o.type = Str; return text(p, e, o.str); }
        if (*p == '{' || *p == '[') {
            const bool obj = *p == '{';
            const char close = obj ? '}' : ']';
            o.type = obj ? Obj : Arr;
            ++p; ws(p, e);
            if (p < e && *p == close) { ++p; return true; }
            for (;;) {
                if (obj) {
                    ws(p, e);
                    std::string k;
                    if (p >= e || *p != '"' || !text(p, e, k)) return false;
                    ws(p, e);
                    if (p >= e || *p++ != ':') return false;
                    o.keys.push_back(std::move(k));
                }
                o.arr.emplace_back();
                if (!val(p, e, o.arr.back(), depth + 1)) return false;
                ws(p, e);
                if (p >= e) return false;
                if (*p == ',') { ++p; continue; }
                return *p++ == close;
            }
        }
        if (lit(p, e, "true"))  { o.type = Bool; o.num = 1; return true; }
        if (lit(p, e, "false")) { o.type = Bool; return true; }
        if (lit(p, e, "null"))  return true;
        std::string t;
        while (p < e && t.size() < 40 && ((*p >= '0' && *p <= '9') || *p == '-' || *p == '+' || *p == '.' || *p == 'e' || *p == 'E')) t += *p++;
        char* end = nullptr;
        o.num = std::strtod(t.c_str(), &end);
        o.type = Num;
        return !t.empty() && *end == 0 && o.num == o.num && o.num < 1e300 && o.num > -1e300;
    }
};
