// omsi text files (read only): encoding, lines, paths, time stamps
#pragma once
#include <cstdint>
#include <string>
#include <string_view>
#include <vector>

namespace omsi {
struct Stamp { uint64_t size = 0, time = 0; bool ok() const { return time != 0; } bool operator==(const Stamp& o) const { return size == o.size && time == o.time; } };

// file is converted to utf-8 once, lines are trimmed views
class Text {
public:
    bool load(const std::wstring& path);
    void parse(std::string bytes);
    size_t size() const { return v_.size(); }
    std::string_view operator[](size_t i) const { return i < v_.size() ? v_[i] : std::string_view(); }
    bool is(size_t i, const char* tag) const;                 // ignores case
    bool num(size_t i, double& out) const;
    double n(size_t i, double d = 0) const { double v; return num(i, v) ? v : d; }
private:
    std::string buf_;
    std::vector<std::string_view> v_;
};
bool        toNum(std::string_view s, double& out);           // decimal comma is ok too
std::string lower(std::string_view s);                        // ascii only
bool        readAll(const std::wstring& path, std::string& out);
bool        writeAll(const std::wstring& path, const std::string& data);   // .tmp + move
Stamp       stamp(const std::wstring& path);
uint64_t    hash(const void* p, size_t n, uint64_t h = 1469598103934665603ull);
struct Entry { std::wstring name; Stamp st; bool dir; };
std::vector<Entry> list(const std::wstring& dir);             // sorted by name
std::wstring join(const std::wstring& a, const std::string& relUtf8);      // cleans up .. and .
std::wstring parent(const std::wstring& p);

// content roots: openOMSI first (it overrides), then OMSI 2
struct Roots {
    std::vector<std::wstring> dirs;
    std::wstring home;                                        // %USERPROFILE%/.openomsi
    static Roots find(const std::wstring& dataDir);
    std::wstring resolve(const std::string& rel) const;       // empty if missing, full paths are ok too
};
}
